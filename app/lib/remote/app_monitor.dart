import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// Fire-and-forget remote telemetry for connection trouble: small JSON POSTs
/// to the monitor endpoint. Never throws. Reports are queued in memory and
/// retried until they go through, so they still arrive after the network
/// comes back; `recent` keeps the last events for manual diagnostics.
class AppMonitor {
  AppMonitor._();

  static const String endpoint = 'https://dshgozhongji.95209520.xyz:9443/app-report';
  static const String monitorKey = 'dshgo-monitor-2026';

  static final List<String> _queue = <String>[];
  static final List<Map<String, Object?>> _recent = <Map<String, Object?>>[];
  static bool _sending = false;
  static Timer? _retry;
  static DateTime? _lastAt;
  static String? _lastEvent;

  static List<Map<String, Object?>> get recent => List<Map<String, Object?>>.unmodifiable(_recent);
  static int get pending => _queue.length;

  static void report(String event, Map<String, Object?> data, {bool throttle = true}) {
    try {
      final now = DateTime.now();
      if (throttle && _lastEvent == event && _lastAt != null && now.difference(_lastAt!).inSeconds < 30) return;
      _lastEvent = event;
      _lastAt = now;
      final entry = <String, Object?>{
        'v': 1,
        'key': monitorKey,
        'event': event,
        'at': now.toUtc().toIso8601String(),
        'platform': Platform.operatingSystem,
        'osVersion': Platform.operatingSystemVersion,
        'hostname': Platform.localHostname,
        ...data,
      };
      final stored = <String, Object?>{'event': event, 'at': entry['at'], ...data}..remove('recent');
      _recent.add(stored);
      if (_recent.length > 40) _recent.removeRange(0, _recent.length - 40);
      _queue.add(jsonEncode(entry));
      if (_queue.length > 60) _queue.removeRange(0, _queue.length - 60);
      unawaited(_flush());
    } catch (_) {}
  }

  static Future<void> _flush() async {
    if (_sending) return;
    _sending = true;
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      while (_queue.isNotEmpty) {
        final body = _queue.first;
        final request = await client.postUrl(Uri.parse(endpoint)).timeout(const Duration(seconds: 8));
        request.headers.contentType = ContentType.json;
        request.write(body);
        final response = await request.close().timeout(const Duration(seconds: 12));
        await response.drain<void>();
        if (response.statusCode != 200) break;
        _queue.removeAt(0);
      }
    } catch (_) {
      // offline or server unreachable: keep the queue and retry later
    } finally {
      _sending = false;
      client.close(force: true);
      if (_queue.isNotEmpty) _scheduleRetry();
    }
  }

  static void _scheduleRetry() {
    if (_retry != null) return;
    _retry = Timer(const Duration(seconds: 15), () {
      _retry = null;
      if (_queue.isNotEmpty) unawaited(_flush());
    });
  }
}
