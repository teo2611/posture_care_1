import 'package:flutter/material.dart';
import '../services/ai_service.dart';

class RecomendacionesPage extends StatefulWidget {
  const RecomendacionesPage({super.key});

  @override
  State<RecomendacionesPage> createState() => _RecomendacionesPageState();
}

class _RecomendacionesPageState extends State<RecomendacionesPage> {
  String _resultado = '';
  bool _loading = false;

  Future<void> _pedirRecomendaciones() async {
    setState(() => _loading = true);
    final resp = await AIService.solicitarRecomendaciones(
        'El usuario lleva 2 horas con mala postura');
    setState(() {
      _resultado = resp;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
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
                'Recomendaciones IA',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              ElevatedButton(
                onPressed: _loading ? null : _pedirRecomendaciones,
                child: const Text('Pedir recomendaciones'),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : SingleChildScrollView(
                        child: Text(
                          _resultado.isEmpty
                              ? 'Aquí aparecerán las recomendaciones'
                              : _resultado,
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
