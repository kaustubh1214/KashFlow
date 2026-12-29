import 'package:flutter/foundation.dart';

import 'capture/capture_source.dart';
import 'capture/parser.dart';
import 'data/dedupe.dart';
import 'data/tx.dart';
import 'data/tx_store.dart';

class AppState extends ChangeNotifier {
  AppState({
    required this.store,
    required this.source,
    required this.loadParser,
  });

  final TxStore store;
  final CaptureSource source;
  final Future<MessageParser> Function() loadParser;

  static const _onboarded = 'onboarded';

  late final MessageParser _parser;
  List<Tx> _all = [];
  CaptureStatus _status = (sms: false, notifications: false);
  bool _showOnboarding = true;
  int? _budget;
  bool _useAi = false;
  Future<void>? _syncing;
  bool _syncAgain = false;
  Future<void> _lastWrite = Future.value();

  /// Called after payments change on this phone, so they can be backed up.
  void Function()? onChanged;

  /// Newest first.
  List<Tx> get all => _all;
  CaptureStatus get status => _status;
  bool get showOnboarding => _showOnboarding;

  /// What the user wants to spend in a month at most, or null.
  int? get budgetPaise => _budget;

  /// Whether the user agreed to send figures to AI models.
  bool get useAi => _useAi;

  Iterable<Tx> get toReview => _all.where((t) => t.needsReview);

  /// Payments that count as money spent, or received, in one month.
  Iterable<Tx> inMonth(DateTime month, {bool spent = true}) => _all.where(
    (t) =>
        t.counts &&
        t.isDebit == spent &&
        t.at.year == month.year &&
        t.at.month == month.month,
  );

  int spentIn(DateTime month) => total(inMonth(month));
  int receivedIn(DateTime month) => total(inMonth(month, spent: false));

  static int total(Iterable<Tx> items) =>
      items.fold(0, (sum, t) => sum + t.amountPaise);

  Future<void> start() async {
    _parser = await loadParser();
    await store.eraseMessagesBefore(
      DateTime.now().subtract(const Duration(days: 30)),
    );
    _all = await store.load();
    _budget = int.tryParse(await store.setting('budget') ?? '');
    _useAi = await store.setting('ai') != null;
    _showOnboarding = await store.setting(_onboarded) == null;
    source.onQueued = sync;
    await refresh();
  }

  /// Rechecks permissions and saves anything caught while the app was closed.
  Future<void> refresh() async {
    _status = await source.status();
    notifyListeners();
    await sync();
  }

  /// Saves everything waiting in the queue. A call made while one is running
  /// waits for that one, which then checks the queue again.
  Future<void> sync() {
    _syncAgain = true;
    return _syncing ??= _drain().whenComplete(() => _syncing = null);
  }

  Future<void> _drain() async {
    while (_syncAgain) {
      _syncAgain = false;
      while (true) {
        final batch = await source.pending();
        if (batch.isEmpty) break;
        for (final message in batch) {
          await _keep(message);
        }
        // Erased from the queue only after saving, so nothing is lost if the
        // app is stopped halfway.
        await source.ack([for (final m in batch) m.id]);
        _changed();
      }
    }
  }

  void _changed() {
    notifyListeners();
    onChanged?.call();
  }

  /// Runs one change at a time, so two can't overwrite each other's list.
  Future<void> _write(Future<void> Function() change) {
    final result = _lastWrite.then((_) => change());
    _lastWrite = result.catchError((_) {});
    return result;
  }

  Future<void> _keep(CapturedMessage message) => _write(() async {
    if (_all.any((t) => t.id == message.uid)) return;
    if (await store.wasRemoved(message.uid)) return;
    final ParseResult result;
    try {
      result = message.isSms
          ? _parser.parseSms(message.sender, message.body)
          : _parser.parseNotification(message.title, message.body);
    } on FormatException {
      // A number too long to be money. Skip it, or it would block the queue.
      return;
    }
    if (result.status == ParseStatus.ignored) return;

    var tx = Tx(
      id: message.uid,
      amountPaise: result.amountPaise ?? 0,
      isDebit: result.isDebit,
      at: message.at,
      source: message.isSms ? 'sms' : 'notification',
      payee: result.payee,
      account: result.account,
      bank: result.bank,
      ref: result.ref,
      balancePaise: result.balancePaise,
      channel: result.channel,
      category: result.category == 'Other'
          ? _usualCategory(result.payee) ?? 'Other'
          : result.category,
      transfer: result.transfer,
      reviewReason: result.status == ParseStatus.review ? result.reason : null,
      raw: message.isSms
          ? message.body
          : '${message.title}\n${message.body}'.trim(),
    );

    final duplicate = findDuplicate(_all, tx);
    if (duplicate != null) {
      await _put(combine(duplicate, tx));
      return;
    }
    final otherHalf = findOwnTransfer(_all, tx);
    if (otherHalf != null) {
      await _put(otherHalf.asTransfer());
      tx = tx.asTransfer();
    }
    await _put(tx);
  });

  /// What the last payment to the same name was put under, so a shop only has
  /// to be sorted once.
  String? _usualCategory(String? payee) => payee == null
      ? null
      : _all
            .where((t) => t.payee == payee && t.category != 'Other')
            .firstOrNull
            ?.category;

  Future<void> _put(Tx tx, {bool byUser = false}) async {
    await store.save(tx, byUser: byUser);
    _all = [..._all.where((t) => t.id != tx.id), tx]
      ..sort((a, b) => b.at.compareTo(a.at));
  }

  Future<bool> requestSms() async {
    final granted = await source.requestSms();
    _status = await source.status();
    notifyListeners();
    return granted;
  }

  /// Reads older bank SMS and returns how many payments were added.
  Future<int> importSms({int days = 90}) async {
    final before = _all.length;
    await source.importSms(days);
    await sync();
    return _all.length - before;
  }

  Future<void> finishOnboarding() async {
    await store.saveSetting(_onboarded, 'yes');
    _showOnboarding = false;
    notifyListeners();
  }

  Future<void> setBudget(int? paise) async {
    await store.saveSetting('budget', paise?.toString());
    _budget = paise;
    notifyListeners();
  }

  Future<void> setUseAi(bool on) async {
    await store.saveSetting('ai', on ? 'yes' : null);
    _useAi = on;
    notifyListeners();
  }

  /// Payments that count as spending but have no real category yet.
  Iterable<Tx> get unsorted =>
      _all.where((t) => t.counts && t.isDebit && t.category == 'Other');

  /// Moves unsorted payments to a category by the name on them.
  Future<void> sortByName(Map<String, String> categoryOf) async {
    await _write(() async {
      for (final t in unsorted.toList()) {
        final category = categoryOf[t.title];
        if (category == null) continue;
        await _put(
          t.confirmed(
            amountPaise: t.amountPaise,
            isDebit: t.isDebit,
            payee: t.payee,
            category: category,
            transfer: false,
          ),
          byUser: true,
        );
      }
    });
    _changed();
  }

  /// Saves a payment the user edited or typed in.
  Future<void> update(Tx tx) async {
    await _write(() => _put(tx, byUser: true));
    _changed();
  }

  Future<void> remove(Tx tx) async {
    await _write(() async {
      await store.remove(tx.id);
      _all = _all.where((t) => t.id != tx.id).toList();
    });
    _changed();
  }

  Future<void> deleteEverything({required bool alsoFromBackup}) async {
    await _write(() async {
      await store.clear(alsoFromBackup: alsoFromBackup);
      await source.clear();
      _all = [];
    });
    _changed();
  }

  /// Shows what the backup just saved.
  Future<void> reload() async {
    await _write(() async => _all = await store.load());
    notifyListeners();
  }
}
