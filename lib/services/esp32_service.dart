// lib/services/esp32_service.dart
import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:web_socket_channel/io.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
import '../services/db_service.dart';

class ESP32Service with ChangeNotifier {
  // Configurable
  String wsUri = 'ws://192.168.40.36:81';
  Duration telemetryInsertDebounce;

  // Internals
  WebSocketChannel? _channel;
  StreamSubscription? _sub;
  bool _connected = false;
  Map<String, dynamic>? lastTelemetry;

  // reactive props
  bool autoReconnect = true;
  double thresholdAngle = 15.0;
  bool isVibrating = false;
  bool get isConnected => _connected;

  // session bookkeeping
  int? _sessionStartTs; // epoch ms when session started
  int? _currentSessionId; // DB session id
  int _totalSeconds = 0;
  int _goodSeconds = 0;

  // rate limiting inserts
  int _lastTelemetryInsertTs = 0; // epoch ms when we last inserted
  final int _telemetryInsertIntervalMs;

  // second counting
  int _lastSecondSeen = 0;

  // telemetry stream for UI
  final StreamController<Map<String, dynamic>> _telemetryController =
      StreamController<Map<String, dynamic>>.broadcast();
  Stream<Map<String, dynamic>> get telemetryStream => _telemetryController.stream;

  ESP32Service({
    required this.wsUri,
    this.telemetryInsertDebounce = const Duration(milliseconds: 500),
  }) : _telemetryInsertIntervalMs = telemetryInsertDebounce.inMilliseconds;

  // Connect
  Future<void> connect() async {
    await disconnect();
    try {
      debugPrint('ESP32Service: connecting to $wsUri');
      _channel = IOWebSocketChannel.connect(Uri.parse(wsUri));
      _connected = true;
      notifyListeners();

      _sub = _channel!.stream.listen((message) {
        _handleMessage(message);
      }, onDone: () {
        debugPrint('ESP32Service: websocket closed');
        _connected = false;
        notifyListeners();
        if (autoReconnect) _tryReconnect();
      }, onError: (err) {
        debugPrint('ESP32Service: websocket error: $err');
        _connected = false;
        notifyListeners();
        if (autoReconnect) _tryReconnect();
      });
      debugPrint('ESP32Service: connected');
    } catch (e) {
      debugPrint('ESP32Service: connect error: $e');
      _connected = false;
      notifyListeners();
      if (autoReconnect) _tryReconnect(delayMs: 1500);
      rethrow;
    }
  }

  Future<void> _tryReconnect({int delayMs = 1000}) async {
    await Future.delayed(Duration(milliseconds: delayMs));
    if (autoReconnect && !_connected) {
      try {
        await connect();
      } catch (_) {}
    }
  }

  // Handle incoming messages
  void _handleMessage(dynamic message) async {
    try {
      final String raw = message is String ? message : String.fromCharCodes(message as List<int>);
      debugPrint('ESP32Service: raw message -> $raw');

      final Map<String, dynamic> json = jsonDecode(raw) as Map<String, dynamic>;

      // Only handle telemetry messages containing 'angle'
      if (!json.containsKey('angle')) {
        debugPrint('ESP32Service: non-telemetry message: $json');
        return;
      }

      // Normalize good field to int 0/1
      int good = 0;
      if (json['good'] is int) good = json['good'] as int;
      else if (json['good'] is bool) good = (json['good'] as bool) ? 1 : 0;
      else if (json['good'] != null && (json['good'].toString() == '1')) good = 1;

      // Update threshold if device sends it
      if (json.containsKey('threshold')) {
        try {
          thresholdAngle = (json['threshold'] as num).toDouble();
        } catch (_) {}
      }

      // Use epoch ms (now) for DB insertion and UI timestamp.
      final int epochTs = DateTime.now().millisecondsSinceEpoch;

      // Build normalized telemetry object for UI
      final Map<String, dynamic> telemetry = {
        't': epochTs,
        'angle': (json['angle'] is num) ? (json['angle'] as num).toDouble() : null,
        'good': good,
        'raw': json,
      };

      lastTelemetry = telemetry;
      notifyListeners();

      // push to stream for realtime UI charts
      _telemetryController.add(telemetry);

      // Persist debounced
      if (epochTs - _lastTelemetryInsertTs >= _telemetryInsertIntervalMs) {
        _lastTelemetryInsertTs = epochTs;
        await _insertTelemetryPoint(json, epochTs, good);
      }

      // Update session counters
      _updateSessionCounters(epochTs, good);
    } catch (e, st) {
      debugPrint('ESP32Service: _handleMessage parse error: $e\n$st');
    }
  }

  // Insert into DB (uses epochTs and session id)
  Future<void> _insertTelemetryPoint(Map<String, dynamic> jsonRaw, int epochTs, int good) async {
    try {
      final sensors = jsonRaw['sensors'] ?? {};
      final row = <String, dynamic>{
        'ts': epochTs,
        'angle': (jsonRaw['angle'] is num) ? (jsonRaw['angle'] as num).toDouble() : null,
        'offset': (jsonRaw['offset'] is num) ? (jsonRaw['offset'] as num).toDouble() : null,
        'threshold': (jsonRaw['threshold'] is num) ? (jsonRaw['threshold'] as num).toDouble() : thresholdAngle,
        'good': good,
        'gx': (sensors['gx'] is num) ? (sensors['gx'] as num).toDouble() : null,
        'gy': (sensors['gy'] is num) ? (sensors['gy'] as num).toDouble() : null,
        'gz': (sensors['gz'] is num) ? (sensors['gz'] as num).toDouble() : null,
        'ax': (sensors['ax'] is num) ? (sensors['ax'] as num).toDouble() : null,
        'ay': (sensors['ay'] is num) ? (sensors['ay'] as num).toDouble() : null,
        'az': (sensors['az'] is num) ? (sensors['az'] as num).toDouble() : null,
        'session_id': _currentSessionId,
      };

      final id = await DBService.insertTelemetryPoint(row);
      debugPrint('ESP32Service: inserted telemetry id=$id session_id=${_currentSessionId}');
    } catch (e, st) {
      debugPrint('ESP32Service: insertTelemetryPoint error: $e\n$st');
    }
  }

  // Start a session and create DB row, keep current id
  Future<void> startSession() async {
    _sessionStartTs = DateTime.now().millisecondsSinceEpoch;
    _totalSeconds = 0;
    _goodSeconds = 0;
    _lastSecondSeen = (_sessionStartTs! ~/ 1000);

    final s = {
      'start_ts': _sessionStartTs,
      'end_ts': null,
      'total_seconds': 0,
      'good_seconds': 0,
      'bad_seconds': 0,
    };
    try {
      final id = await DBService.insertSession(s);
      _currentSessionId = id;
      debugPrint('ESP32Service: startSession created id=$_currentSessionId');
    } catch (e) {
      debugPrint('ESP32Service: startSession insert error: $e');
      _currentSessionId = null;
    }
    notifyListeners();
  }

  // Stop session and update DB row
  Future<void> stopSession() async {
    if (_currentSessionId == null) {
      debugPrint('ESP32Service: stopSession called but no _currentSessionId');
      // clear local counters anyway
      _sessionStartTs = null;
      _totalSeconds = 0;
      _goodSeconds = 0;
      _lastSecondSeen = 0;
      notifyListeners();
      return;
    }

    final now = DateTime.now().millisecondsSinceEpoch;
    final total = _totalSeconds;
    final good = _goodSeconds;
    final bad = (total - good).clamp(0, total);

    final update = {
      'start_ts': _sessionStartTs,
      'end_ts': now,
      'total_seconds': total,
      'good_seconds': good,
      'bad_seconds': bad,
    };

    try {
      final db = await DBService.initDB();
      await db.update('sessions', update, where: 'id = ?', whereArgs: [_currentSessionId]);
      // Attach any orphan telemetry in the time range
      await db.update('telemetry_points', {'session_id': _currentSessionId},
          where: 'session_id IS NULL AND ts >= ? AND ts <= ?', whereArgs: [_sessionStartTs, now]);

      debugPrint('ESP32Service: stopSession updated id=$_currentSessionId totals: total=$total good=$good');
    } catch (e) {
      debugPrint('ESP32Service: stopSession error: $e');
    }

    // reset
    _currentSessionId = null;
    _sessionStartTs = null;
    _totalSeconds = 0;
    _goodSeconds = 0;
    _lastSecondSeen = 0;
    notifyListeners();
  }

  // Counters updated each incoming message (counts seconds based on epoch)
  void _updateSessionCounters(int epochTs, int good) {
    if (_sessionStartTs == null || _currentSessionId == null) return;

    final sec = (epochTs ~/ 1000);
    if (_lastSecondSeen == 0) {
      _lastSecondSeen = sec;
      _totalSeconds = 0;
      _goodSeconds = 0;
      return;
    }

    if (sec > _lastSecondSeen) {
      final diff = sec - _lastSecondSeen;
      _totalSeconds += diff;
      if (good == 1) _goodSeconds += diff;
      _lastSecondSeen = sec;
      notifyListeners();
    }
  }

  // Send command JSON to ESP
  void sendCommand(Map<String, dynamic> cmd) {
    if (_channel != null) {
      final s = jsonEncode(cmd);
      try {
        _channel!.sink.add(s);
        debugPrint('ESP32Service: sent cmd $s');
      } catch (e) {
        debugPrint('ESP32Service: send error $e');
      }
    } else {
      debugPrint('ESP32Service: channel not connected');
    }
  }

  Future<void> disconnect() async {
    autoReconnect = false;
    _connected = false;
    notifyListeners();
    await _sub?.cancel();
    try {
      await _channel?.sink.close();
    } catch (_) {}
    _channel = null;
  }

  // Debug helper: prints session & telemetry counts to console
  Future<void> printDbStatus() async {
    try {
      final sessions = await DBService.getSessions();
      debugPrint('DB STATUS: sessions count=${sessions.length}');
      for (var s in sessions) {
        debugPrint(' session: $s');
        final samples = await DBService.getSessionSamples(s['id'] as int);
        debugPrint('  samples for session ${s['id']}: ${samples.length}');
        if (samples.isNotEmpty) {
          debugPrint('   first sample ts=${samples.first['t']} good=${samples.first['good']}');
        }
      }

      // Also print last 20 telemetry points overall
      final all = await DBService.getTelemetryForSession(-1, limit: 50);
      debugPrint('DB STATUS: last telemetry count=${all.length}');
      for (var t in all.take(10)) {
        debugPrint(' point: ts=${t['ts']} good=${t['good']} session_id=${t['session_id']}');
      }
    } catch (e) {
      debugPrint('ESP32Service: printDbStatus error: $e');
    }
  }

  // Debug helper: seed fake session + telemetry (useful to confirm UI)
  Future<void> seedFakeSession() async {
    try {
      final start = DateTime.now().subtract(const Duration(minutes: 10)).millisecondsSinceEpoch;
      final end = DateTime.now().millisecondsSinceEpoch;
      final total = ((end - start) / 1000).toInt();
      final good = (total * 0.6).toInt();
      final sessionId = await DBService.insertSession({
        'start_ts': start,
        'end_ts': end,
        'total_seconds': total,
        'good_seconds': good,
        'bad_seconds': total - good,
      });

      // insertar muestras cada 5s
      for (int i = 0; i < (total / 5).ceil(); i++) {
        final ts = start + i * 5000;
        await DBService.insertTelemetryPoint({
          'ts': ts,
          'angle': 10.0 + (i % 5),
          'good': (i % 3 == 0) ? 0 : 1,
          'session_id': sessionId,
        });
      }

      debugPrint('ESP32Service: seeded fake session id=$sessionId');
    } catch (e) {
      debugPrint('ESP32Service: seedFakeSession error: $e');
    }
  }

  // cleanup
  void dispose() {
    _telemetryController.close();
    super.dispose();
  }

    /// Envía texto plano por el websocket (útil para debug o comandos simples)
  /// Envía texto plano por el websocket (útil para debug o comandos simples)
  void sendMessage(String s) {
    if (_channel != null) {
      try {
        _channel!.sink.add(s);
        debugPrint('ESP32Service: sent raw message -> $s');
      } catch (e) {
        debugPrint('ESP32Service: sendMessage error: $e');
      }
    } else {
      debugPrint('ESP32Service: cannot sendMessage, channel null');
    }
  }

  /// Reinicia (reboot) el dispositivo remoto vía comando JSON { "cmd": "restart" }
  void rebootDevice() {
    sendCommand({'cmd': 'restart'});
  }

  /// Método para solicitar recalibración sin reinicio (opcional)
  void requestRecalibrate({int samples = 200, int delayMs = 10}) {
    sendCommand({'cmd': 'recalibrate', 'samples': samples, 'delayMs': delayMs});
  }


}

