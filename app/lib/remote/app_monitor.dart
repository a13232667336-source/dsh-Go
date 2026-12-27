import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// Fire-and-forget remote telemetry for connection trouble: a small JSON POST
/// to the monitor endpoint. Never throws and never blocks the UI.
class AppMonitor {
  AppMonitor._();

  static const String endpoint = 'https://dshgozhongji.95209520.xyz:9443/app-report';
  static const String monitorKey = 'dshgo-monitor-2026';
  static DateTime? _lastAt;
  static String? _lastEvent;
  static bool _sending = false;

  static void report(String event, Map<String, Object?> data) {
    try {
      final now = DateTime.now();
      if (_lastEvent == event && _lastAt != null && now.difference(_lastAt!).inSeconds < 30) return;
      _lastEvent = event;
      _lastAt = now;
      final body = jsonEncode(<String, Object?>{
        'v': 1,
        'key': monitorKey,
        'event': event,
        'at': now.toUtc().toIso8601String(),
        'platform': Platform.operatingSystem,
        'osVersion': Platform.operatingSystemVersion,
        'hostname': Platform.localHostname,
        ...data,
      });
      unawaited(_send(body));
    } catch (_) {}
  }

  static Future<void> _send(String body) async {
    if (_sending) return;
    _sending = true;
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
    try {
      final request = await client.postUrl(Uri.parse(endpoint)).timeout(const Duration(seconds: 10));
      request.headers.contentType = ContentType.json;
      request.write(body);
      final response = await request.close().timeout(const Duration(seconds: 15));
      await response.drain<void>();
    } catch (_) {
      // Reporting must never affect the app.
    } finally {
      _sending = false;
      client.close(force: true);
    }
  }
}
