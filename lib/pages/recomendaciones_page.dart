import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../services/ai_service.dart';
import '../services/esp32_service.dart';

class RecomendacionesPage extends StatefulWidget {
  const RecomendacionesPage({super.key});

  @override
  State<RecomendacionesPage> createState() => _RecomendacionesPageState();
}

class _RecomendacionesPageState extends State<RecomendacionesPage> {
  String _resultado = '';
  bool _loading = false;
  Timer? _timer;
  int _minutosMalaPostura = 0;
  bool _malaPosturaDetectada = false;

  @override
  void initState() {
    super.initState();
    _iniciarMonitoreoPostura();
  }

  /// Escucha el telemetryStream del ESP32 y detecta cuando hay mala postura
  void _iniciarMonitoreoPostura() {
    final espService = Provider.of<ESP32Service>(context, listen: false);

    espService.telemetryStream.listen((data) {
      final double? angle = data['angle']?.toDouble();
      final double threshold = espService.thresholdAngle;

      // Consideramos mala postura si el ángulo supera el umbral
      bool malaPostura = (angle != null && angle.abs() > threshold);

      if (malaPostura) {
        if (!_malaPosturaDetectada) {
          _malaPosturaDetectada = true;
          _iniciarTemporizadorMalaPostura();
        }
      } else {
        _malaPosturaDetectada = false;
        _minutosMalaPostura = 0;
        _timer?.cancel();
      }
    });
  }

  /// Cada minuto verifica si sigue con mala postura
  void _iniciarTemporizadorMalaPostura() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(minutes: 1), (timer) {
      if (_malaPosturaDetectada) {
        _minutosMalaPostura++;
        debugPrint("⏱️ Minutos con mala postura: $_minutosMalaPostura");

        if (_minutosMalaPostura >= 5) {
          _pedirRecomendaciones(
              'El usuario ha mantenido una mala postura durante 5 minutos continuos');
          _minutosMalaPostura = 0;
        }
      } else {
        timer.cancel();
      }
    });
  }

  /// Llama al backend IA para pedir recomendaciones
  Future<void> _pedirRecomendaciones(String contexto) async {
    setState(() => _loading = true);
    final resp = await AIService.solicitarRecomendaciones(contexto);
    setState(() {
      _resultado = resp;
      _loading = false;
    });

    // Mostrar notificación cuando la recomendación llegue automáticamente
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('💡 Nueva recomendación recibida'),
          duration: const Duration(seconds: 3),
          backgroundColor: Colors.green.shade700,
        ),
      );
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final espService = Provider.of<ESP32Service>(context);
    final conectado = espService.isConnected;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF1B292C),
        iconTheme: const IconThemeData(color: Colors.white),
        title: Image.asset(
          'assets/images/logo.png',
          height: 70,
        ),
        centerTitle: true,
        elevation: 4,
        toolbarHeight: 80,
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12.0),
          child: Column(
            children: [
              const Text(
                'Recomendaciones Inteligentes',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    conectado ? Icons.check_circle : Icons.cancel,
                    color: conectado ? Colors.green : Colors.red,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    conectado ? 'Dispositivo conectado' : 'Sin conexión con ESP32',
                    style: TextStyle(
                      color: conectado ? Colors.green : Colors.red,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              ElevatedButton.icon(
                onPressed: _loading
                    ? null
                    : () => _pedirRecomendaciones(
                        'El usuario solicita recomendaciones manualmente'),
                icon: const Icon(Icons.psychology_alt),
                label: const Text('Pedir recomendaciones'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF1B292C),
                  foregroundColor: Colors.white,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10)),
                ),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : SingleChildScrollView(
                        child: AnimatedOpacity(
                          opacity: _resultado.isEmpty ? 0.5 : 1,
                          duration: const Duration(milliseconds: 300),
                          child: Text(
                            _resultado.isEmpty
                                ? 'Aquí aparecerán las recomendaciones automáticas o las que pidas manualmente.'
                                : _resultado,
                            style: const TextStyle(fontSize: 16),
                          ),
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
