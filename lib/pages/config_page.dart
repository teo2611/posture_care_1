import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../services/esp32_service.dart';

class ConfigPage extends StatelessWidget {
  const ConfigPage({super.key});

  @override
  Widget build(BuildContext context) {
    final esp = Provider.of<ESP32Service>(context);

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
        child: ListView(
          padding: const EdgeInsets.all(12),
          children: [
            const Text(
              'Configuración',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            ListTile(
              title: const Text('Forzar desconexión'),
              trailing: ElevatedButton(
                onPressed: () => esp.disconnect(),
                child: const Text('Desconectar'),
              ),
            ),
            const Divider(),
            const ListTile(
              title: Text('Umbrales y calibración'),
              subtitle:
                  Text('Aquí podrías añadir sliders para ajustar sensibilidad'),
            ),
          ],
        ),
      ),
    );
  }
}
