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
  Future<void>? _syncing;
  bool _syncAgain = false;

  /// Newest first.
  List<Tx> get all => _all;
  CaptureStatus get status => _status;
  bool get showOnboarding => _showOnboarding;

  Iterable<Tx> get toReview => _all.where((t) => t.needsReview);

  int spentIn(DateTime month) => _sum(month, debit: true);
  int receivedIn(DateTime month) => _sum(month, debit: false);

  int _sum(DateTime month, {required bool debit}) => _all
      .where(
        (t) =>
            t.counts &&
            t.isDebit == debit &&
            t.at.year == month.year &&
            t.at.month == month.month,
      )
      .fold(0, (sum, t) => sum + t.amountPaise);

  Future<void> start() async {
    _parser = await loadParser();
    await store.eraseMessagesBefore(
      DateTime.now().subtract(const Duration(days: 30)),
    );
    _all = await store.load();
    _showOnboarding = !await store.flag(_onboarded);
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
        notifyListeners();
      }
    }
  }

  Future<void> _keep(CapturedMessage message) async {
    if (_all.any((t) => t.id == message.uid)) return;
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
      category: result.category,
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
  }

  Future<void> _put(Tx tx) async {
    await store.save(tx);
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
    await store.setFlag(_onboarded);
    _showOnboarding = false;
    notifyListeners();
  }

  Future<void> update(Tx tx) async {
    await _put(tx);
    notifyListeners();
  }

  Future<void> remove(Tx tx) async {
    await store.delete(tx.id);
    _all = _all.where((t) => t.id != tx.id).toList();
    notifyListeners();
  }

  Future<void> deleteEverything() async {
    await store.clear();
    await source.clear();
    _all = [];
    notifyListeners();
  }
}
