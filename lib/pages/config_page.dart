import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../services/esp32_service.dart';
import '../services/db_service.dart';

class ConfigPage extends StatefulWidget {
  const ConfigPage({super.key});

  @override
  State<ConfigPage> createState() => _ConfigPageState();
}

class _ConfigPageState extends State<ConfigPage> {
  bool _isRebooting = false;
  bool _isDeleting = false;

  Future<void> _confirmAndReboot(BuildContext context, ESP32Service esp,
      {String reason = 'recalibrar'}) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reiniciar ESP32'),
        content: Text(
            '¿Estás seguro que quieres reiniciar el dispositivo para $reason? El ESP32 se reiniciará y realizará la calibración de inicio.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancelar')),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Reiniciar'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      try {
        setState(() => _isRebooting = true);
        esp.rebootDevice();

        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Comando de reinicio enviado. El dispositivo se recalibrará.'),
            backgroundColor: Colors.orange,
            duration: Duration(seconds: 3),
          ),
        );

        await Future.delayed(const Duration(seconds: 6));
        setState(() => _isRebooting = false);

        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Recalibración completada ✅'),
            backgroundColor: Colors.green,
            duration: Duration(seconds: 2),
          ),
        );
      } catch (e) {
        setState(() => _isRebooting = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error al enviar reinicio: $e')),
        );
      }
    }
  }

  Future<void> _confirmAndClearHistory(BuildContext context) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Borrar historial'),
        content: const Text(
            '¿Estás seguro de que deseas eliminar **todo el historial de sesiones y datos de postura**? Esta acción no se puede deshacer.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Borrar todo'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      setState(() => _isDeleting = true);
      final db = await DBService.initDB();
      await db.delete('sessions');
      await db.delete('telemetry_points');
      await Future.delayed(const Duration(seconds: 2));
      setState(() => _isDeleting = false);

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Historial eliminado correctamente 🗑️'),
          backgroundColor: Colors.redAccent,
          duration: Duration(seconds: 3),
        ),
      );
    }
  }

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
              subtitle: Text(
                  'Presiona "Calibrar (reiniciar)" para reiniciar el ESP32 y que realice la calibración de inicio.'),
            ),
            const SizedBox(height: 10),

            Center(
              child: Column(
                children: [
                  ElevatedButton.icon(
                    onPressed: _isRebooting
                        ? null
                        : () => _confirmAndReboot(context, esp, reason: 'recalibrar'),
                    icon: _isRebooting
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.restart_alt),
                    label: Text(_isRebooting
                        ? 'Recalibrando...'
                        : 'Calibrar (reiniciar)'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF81A7AC),
                      foregroundColor: Colors.white,
                      padding:
                          const EdgeInsets.symmetric(horizontal: 32, vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                  if (_isRebooting) ...[
                    const SizedBox(height: 16),
                    const Text(
                      'El dispositivo se está recalibrando...\nPor favor espera unos segundos.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.teal, fontSize: 14),
                    ),
                  ],
                ],
              ),
            ),

            const SizedBox(height: 20),
            const Divider(),

            ListTile(
              leading: Icon(
                esp.isConnected ? Icons.wifi : Icons.wifi_off,
                color: esp.isConnected ? Colors.green : Colors.red,
              ),
              title: Text(esp.isConnected
                  ? 'Dispositivo conectado'
                  : 'Dispositivo desconectado'),
              subtitle: Text(esp.isConnected
                  ? 'Conectado por WebSocket'
                  : 'Conecta al ESP32 para controlar'),
            ),

            const SizedBox(height: 40),
            const Divider(thickness: 1.5),

            // 🔽 Nueva sección de limpieza de historial
            const Text(
              'Historial de datos',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 10),
            const Text(
              'Puedes borrar todo el historial de sesiones guardadas y telemetría registrada.',
              style: TextStyle(color: Colors.black54),
            ),
            const SizedBox(height: 16),

            Center(
              child: ElevatedButton.icon(
                onPressed: _isDeleting
                    ? null
                    : () => _confirmAndClearHistory(context),
                icon: _isDeleting
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.delete_forever),
                label: Text(_isDeleting
                    ? 'Eliminando...'
                    : 'Borrar todo el historial'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.redAccent,
                  foregroundColor: Colors.white,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 28, vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 40),
          ],
        ),
      ),
    );
  }
}
