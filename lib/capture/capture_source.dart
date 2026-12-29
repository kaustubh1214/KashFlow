import 'package:flutter/services.dart';

typedef CaptureStatus = ({bool sms, bool notifications});

/// A message waiting in the phone's private queue.
class CapturedMessage {
  const CapturedMessage({
    required this.id,
    required this.uid,
    required this.isSms,
    required this.sender,
    required this.title,
    required this.body,
    required this.at,
  });

  final int id;
  final String uid;
  final bool isSms;
  final String sender;
  final String title;
  final String body;
  final DateTime at;
}

/// The Android side of capture. Tests replace it with a fake.
abstract interface class CaptureSource {
  /// Called when a new message arrives while the app is open.
  set onQueued(void Function()? callback);

  Future<CaptureStatus> status();
  Future<bool> requestSms();
  Future<void> openNotificationAccess();
  Future<void> openAppSettings();
  Future<int> importSms(int days);
  Future<List<CapturedMessage>> pending();
  Future<void> ack(List<int> ids);
  Future<void> clear();
}

class AndroidCaptureSource implements CaptureSource {
  AndroidCaptureSource() {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'queued') _onQueued?.call();
    });
  }

  static const _channel = MethodChannel('kashflow/capture');
  void Function()? _onQueued;

  @override
  set onQueued(void Function()? callback) => _onQueued = callback;

  @override
  Future<CaptureStatus> status() async {
    final map = await _channel.invokeMapMethod<String, bool>('status');
    return (
      sms: map?['sms'] ?? false,
      notifications: map?['notifications'] ?? false,
    );
  }

  @override
  Future<bool> requestSms() async =>
      await _channel.invokeMethod<bool>('requestSms') ?? false;

  @override
  Future<void> openNotificationAccess() =>
      _channel.invokeMethod<void>('openNotificationAccess');

  @override
  Future<void> openAppSettings() =>
      _channel.invokeMethod<void>('openAppSettings');

  @override
  Future<int> importSms(int days) async =>
      await _channel.invokeMethod<int>('importSms', {'days': days}) ?? 0;

  @override
  Future<List<CapturedMessage>> pending() async {
    final rows =
        await _channel.invokeListMethod<Map<Object?, Object?>>('pending', {
          'limit': 200,
        }) ??
        const [];
    return [
      for (final r in rows)
        CapturedMessage(
          id: r['id']! as int,
          uid: r['uid']! as String,
          isSms: r['source'] == 'sms',
          sender: r['sender']! as String,
          title: r['title']! as String,
          body: r['body']! as String,
          at: DateTime.fromMillisecondsSinceEpoch(r['at']! as int),
        ),
    ];
  }

  @override
  Future<void> ack(List<int> ids) =>
      _channel.invokeMethod<void>('ack', {'ids': ids});

  @override
  Future<void> clear() => _channel.invokeMethod<void>('clear');
}
