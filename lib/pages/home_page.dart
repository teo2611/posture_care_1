import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:fl_chart/fl_chart.dart';
import '../services/esp32_service.dart';
import '../services/db_service.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  List<Map<String, dynamic>> _telemetry = [];
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _loadTelemetry();
    _timer = Timer.periodic(const Duration(seconds: 5), (_) => _loadTelemetry());
  }

  Future<void> _loadTelemetry() async {
    final data = await DBService.getTelemetryForSession(-1, limit: 200);
    if (mounted) {
      setState(() {
        _telemetry = data;
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  List<FlSpot> _getGoodPostureSpots() {
    if (_telemetry.isEmpty) return [const FlSpot(0, 0)];
    List<FlSpot> spots = [];
    for (int i = 0; i < _telemetry.length; i++) {
      final t = (i + 1).toDouble();
      final good = (_telemetry[i]['good'] == 1) ? 1.0 : 0.0;
      spots.add(FlSpot(t, good));
    }
    return spots;
  }

  @override
  Widget build(BuildContext context) {
    final esp = context.watch<ESP32Service>();
    final last = esp.lastTelemetry;
    final String angleStr = (last != null && last['angle'] != null)
        ? ((last['angle'] as num).toStringAsFixed(2) + '°')
        : '—';
    final bool posturaBuena = last?['good'] == 1 || last?['good'] == true;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF1B292C),
        iconTheme: const IconThemeData(color: Colors.white),
        title: Image.asset(
          'assets/images/logo.png',
          height: 70, // puedes ajustar si lo quieres un poco más grande
        ),
        centerTitle: true,
        elevation: 4,
        toolbarHeight: 80, // 👈 aumenta la altura del AppBar
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12.0),
          child: Column(
            children: [
              // === Estado de conexión ===
              Card(
                elevation: 2,
                child: ListTile(
                  title: const Text('Estado del dispositivo'),
                  subtitle: Text(esp.isConnected ? 'Conectado' : 'Desconectado'),
                  trailing: ElevatedButton(
                    onPressed: () async {
                      try {
                        if (!esp.isConnected) {
                          // === CONECTAR ===
                          await esp.connect();
                          try {
                            await esp.startSession();
                          } catch (e) {
                            debugPrint('startSession error: $e');
                          }
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                  content:
                                      Text('Conectado al ESP32 y sesión iniciada')),
                            );
                          }
                        } else {
                          // === DESCONECTAR ===
                          try {
                            await esp.stopSession();
                            await _loadTelemetry();
                            if (mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                    content:
                                        Text('Sesión guardada y dispositivo desconectado')),
                              );
                            }
                          } catch (e) {
                            debugPrint('stopSession error: $e');
                          }
                          await esp.disconnect();
                        }
                      } catch (e) {
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('Error conexión: $e')),
                          );
                        }
                      }
                    },
                    child: Text(esp.isConnected ? 'Desconectar' : 'Conectar'),
                  ),
                ),
              ),

              const SizedBox(height: 12),

              // === Mostrar solo si está conectado ===
              if (esp.isConnected) ...[
                Expanded(
                  child: SingleChildScrollView(
                    child: Column(
                      children: [
                        if (last != null) ...[
                          Text('Último ángulo: $angleStr',
                              style: const TextStyle(fontSize: 18)),
                          const SizedBox(height: 8),
                          Text(
                            "Postura: ${posturaBuena ? 'Buena' : 'Mala'}",
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: posturaBuena ? Colors.green : Colors.red,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Image.asset(
                            posturaBuena
                                ? 'assets/images/postura_buena.png'
                                : 'assets/images/postura_mala.png',
                            height: 500,
                          ),
                        ],
                        const SizedBox(height: 12),
                        // Card(
                        //   margin: const EdgeInsets.only(top: 12),
                        //   child: Padding(
                        //     padding: const EdgeInsets.all(8.0),
                        //     child: Text(
                        //       last?.toString() ?? 'Esperando datos...',
                        //       style: const TextStyle(fontSize: 12),
                        //     ),
                        //   ),
                        // ),
                      ],
                    ),
                  ),
                ),
              ] else ...[
                const Padding(
                  padding: EdgeInsets.all(20.0),
                  child: Text(
                    'Conecta tu dispositivo para comenzar una sesión y ver tus datos de postura.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 16, color: Colors.grey),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
