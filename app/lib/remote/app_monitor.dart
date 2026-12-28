import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../diagnostics/app_error_log.dart';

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

  static final List<String> _trace = <String>[];
  static List<String> get traceLog => List<String>.unmodifiable(_trace);
  static List<String> traceTail([int n = 80]) => _trace.length <= n ? List<String>.of(_trace) : _trace.sublist(_trace.length - n);

  static void trace(String tag, String message) {
    try {
      final t = DateTime.now().toUtc().toIso8601String();
      _trace.add('$t [$tag] $message');
      if (_trace.length > 150) _trace.removeRange(0, _trace.length - 150);
    } catch (_) {}
  }

  static bool _loaded = false;

  static Future<void> _ensureLoaded() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final f = await _queueFile();
      if (!await f.exists()) return;
      final raw = await f.readAsString();
      final list = (jsonDecode(raw) as List).cast<String>();
      if (list.isNotEmpty) {
        final merged = <String>[...list, ..._queue];
        _queue
          ..clear()
          ..addAll(merged.length > 60 ? merged.sublist(merged.length - 60) : merged);
      }
    } catch (_) {}
  }

  static Future<File> _queueFile() async {
    final dir = await getApplicationSupportDirectory();
    return File('${dir.path}/app_monitor_queue.json');
  }

  static Future<void> _persist() async {
    try {
      final f = await _queueFile();
      await f.writeAsString(jsonEncode(_queue), flush: false);
    } catch (_) {}
  }

  static List<Map<String, Object?>> _recentErrors() {
    try {
      final list = appErrorLog.snapshot();
      final tail = list.length > 5 ? list.sublist(list.length - 5) : list;
      return tail
          .map((e) => <String, Object?>{
                'at': e.at.toUtc().toIso8601String(),
                'source': e.source.name,
                'message': e.message.length > 600 ? e.message.substring(0, 600) : e.message,
                'stack': e.stack.length > 800 ? e.stack.substring(0, 800) : e.stack,
              })
          .toList();
    } catch (_) {
      return const <Map<String, Object?>>[];
    }
  }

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
        'trace': traceTail(60),
        'appErrors': _recentErrors(),
        ...data,
      };
      final stored = <String, Object?>{'event': event, 'at': entry['at'], ...data}..remove('recent')..remove('trace')..remove('appErrors');
      _recent.add(stored);
      if (_recent.length > 40) _recent.removeRange(0, _recent.length - 40);
      _queue.add(jsonEncode(entry));
      if (_queue.length > 60) _queue.removeRange(0, _queue.length - 60);
      unawaited(_persist());
      unawaited(_flush());
    } catch (_) {}
  }

  static Future<void> _flush() async {
    if (_sending) return;
    await _ensureLoaded();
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
    } catch (e) {
      trace('monitor', 'flush FAIL ${e.runtimeType} $e queue=${_queue.length}');
      // offline or server unreachable: keep the queue and retry later
    } finally {
      _sending = false;
      client.close(force: true);
      unawaited(_persist());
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

// ci retrigger after macOS runner-capacity cancellation (2026-12-27)

// ci retrigger 2026-12-27T17:11:17Z

// ci retrigger 2026-12-27T17:27:23Z

// ci retrigger 2026-12-27T17:49:36Z

// ci retrigger 2026-12-27T18:11:43Z

// ci retrigger 2026-12-27T18:33:08Z

// ci retrigger 2026-12-27T18:49:08Z

// ci retrigger 2026-12-27T19:07:38Z

// ci retrigger 2026-12-27T19:23:36Z

// ci retrigger 2026-12-27T19:39:42Z

// ci retrigger 2026-12-28T08:35Z

// trigger retry 2026-12-28T08:44Z

// trigger retry 2026-12-28T08:49Z

// trigger retry 2026-12-28T08:54Z
