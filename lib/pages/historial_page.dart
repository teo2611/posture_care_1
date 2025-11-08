import 'dart:io';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:intl/date_symbol_data_local.dart';
import '../services/db_service.dart';
import '../models/posture_session.dart';
import 'package:path_provider/path_provider.dart';
import 'session_detail_page.dart';

class HistorialPage extends StatefulWidget {
  const HistorialPage({super.key});

  @override
  State<HistorialPage> createState() => _HistorialPageState();
}

class _HistorialPageState extends State<HistorialPage> {
  List<PostureSession> _sessions = [];
  DateTime? from;
  DateTime? to;
  bool _localeReady = false;

  @override
  void initState() {
    super.initState();
    _initLocale();
    _load();
  }

  Future<void> _initLocale() async {
    try {
      await initializeDateFormatting('es');
      if (mounted) setState(() => _localeReady = true);
    } catch (_) {
      if (mounted) setState(() => _localeReady = false);
    }
  }

  Future<void> _load() async {
    final s = await DBService.getSessions();
    if (mounted) setState(() => _sessions = s.map((e) => PostureSession.fromMap(e)).toList());
  }

  Future<void> _deleteSession(PostureSession session) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Eliminar sesión'),
        content: Text('¿Seguro que deseas eliminar la sesión del ${_displayDate(session)}?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancelar')),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await DBService.deleteSession(session.id);
      await _load();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Sesión eliminada correctamente')),
        );
      }
    }
  }

  List<PostureSession> get _filtered {
    var list = _sessions;
    if (from != null) {
      list = list.where((s) {
        final d = DateTime.tryParse(s.date);
        return d != null && (d.isAfter(from!) || d.isAtSameMomentAs(from!));
      }).toList();
    }
    if (to != null) {
      list = list.where((s) {
        final d = DateTime.tryParse(s.date);
        return d != null && (d.isBefore(to!) || d.isAtSameMomentAs(to!));
      }).toList();
    }
    return list;
  }

  Future<void> _exportCsv() async {
    try {
      final rows = ['id,date,totalSeconds,goodSeconds'];
      for (var s in _filtered) {
        rows.add('${s.id},${s.date},${s.totalSeconds},${s.goodSeconds}');
      }
      final csv = rows.join('\n');

      final dir = await getApplicationDocumentsDirectory();
      final timestamp = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
      final file = File('${dir.path}/posture_export_$timestamp.csv');

      await file.writeAsString(csv);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Exportado correctamente: ${file.path}')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error al exportar: $e')),
        );
      }
    }
  }

  /// Convierte la fecha a la hora de Colombia (UTC-5)
  DateTime _toColombiaTime(DateTime dt) {
    return dt.toUtc().add(const Duration(hours: -5));
  }

  /// Devuelve string formateado con locale 'es' y hora colombiana
  String _formatDateTime(DateTime dt) {
    final colombiaTime = _toColombiaTime(dt);
    if (_localeReady) {
      return DateFormat("dd 'de' MMMM 'de' yyyy – HH:mm", 'es').format(colombiaTime);
    } else {
      return DateFormat('dd/MM/yyyy – HH:mm').format(colombiaTime);
    }
  }

  /// Devuelve una representación legible de la fecha desde PostureSession
  String _displayDate(PostureSession s) {
    final parsed = DateTime.tryParse(s.date);
    if (parsed != null) return _formatDateTime(parsed);

    final ms = int.tryParse(s.date);
    if (ms != null) {
      return _formatDateTime(DateTime.fromMillisecondsSinceEpoch(ms));
    }

    return s.date;
  }

  @override
  Widget build(BuildContext context) {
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
      body: Column(
        children: [
          // FILTROS
          Padding(
            padding: const EdgeInsets.all(8.0),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: from ?? DateTime.now(),
                        firstDate: DateTime(2023),
                        lastDate: DateTime.now(),
                      );
                      if (picked != null) setState(() => from = picked);
                    },
                    child: Text(from == null
                        ? 'Desde'
                        : DateFormat('dd/MM/yyyy').format(from!)),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton(
                    onPressed: () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: to ?? DateTime.now(),
                        firstDate: DateTime(2023),
                        lastDate: DateTime.now(),
                      );
                      if (picked != null) setState(() => to = picked);
                    },
                    child: Text(to == null
                        ? 'Hasta'
                        : DateFormat('dd/MM/yyyy').format(to!)),
                  ),
                ),
              ],
            ),
          ),

          // LISTA DE SESIONES
          Expanded(
            child: _filtered.isEmpty
                ? const Center(child: Text('No hay sesiones registradas'))
                : ListView.builder(
                    itemCount: _filtered.length,
                    itemBuilder: (context, index) {
                      final s = _filtered[index];
                      final pct = s.totalSeconds > 0
                          ? (s.goodSeconds / s.totalSeconds * 100).toStringAsFixed(1)
                          : '0.0';

                      final parsedDate = DateTime.tryParse(s.date);
                      final formattedDate = parsedDate != null
                          ? _formatDateTime(parsedDate)
                          : s.date;

                      return Card(
                        margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        elevation: 2,
                        child: ListTile(
                          leading: const Icon(Icons.access_time, color: Colors.blue),
                          title: Text(formattedDate,
                              style: const TextStyle(fontWeight: FontWeight.w600)),
                          subtitle: Text(
                            'Duración: ${s.totalSeconds}s • Buena postura: $pct%',
                            style: const TextStyle(fontSize: 13),
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                icon: const Icon(Icons.delete_outline,
                                    color: Colors.redAccent),
                                onPressed: () => _deleteSession(s),
                              ),
                              IconButton(
                                icon: const Icon(Icons.chevron_right),
                                onPressed: () {
                                  Navigator.of(context).push(
                                    MaterialPageRoute(
                                      builder: (_) => SessionDetailPage(session: s),
                                    ),
                                  );
                                },
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
