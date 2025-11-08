import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:intl/intl.dart';
import 'package:intl/date_symbol_data_local.dart';
import '../models/posture_session.dart';
import '../services/db_service.dart';

class SessionDetailPage extends StatefulWidget {
  final PostureSession session;
  const SessionDetailPage({super.key, required this.session});

  @override
  State<SessionDetailPage> createState() => _SessionDetailPageState();
}

class _SessionDetailPageState extends State<SessionDetailPage> {
  bool _loading = true;
  List<double> segmentPercent = [];
  DateTime? startTime;
  int segmentMinutes = 60;
  bool _localeReady = false;

  // bar touch state
  int? _touchedGroupIndex;

  @override
  void initState() {
    super.initState();
    _initLocale();
    _prepare();
  }

  Future<void> _initLocale() async {
    try {
      await initializeDateFormatting('es');
      if (mounted) setState(() => _localeReady = true);
    } catch (_) {
      if (mounted) setState(() => _localeReady = false);
    }
  }

  Future<void> _prepare() async {
    try {
      final id = widget.session.id;
      List<Map<String, dynamic>>? samples;
      try {
        samples = await DBService.getSessionSamples(id);
      } catch (_) {
        samples = null;
      }

      if (samples != null && samples.isNotEmpty) {
        _computeDynamicBuckets(samples);
      } else {
        _approximateBuckets(widget.session);
      }
    } catch (e) {
      _approximateBuckets(widget.session);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  // Convertir a hora colombiana (UTC-5)
  DateTime _toColombiaTime(DateTime dt) => dt.toUtc().add(const Duration(hours: -5));

  String _formatDate(DateTime dt) {
    final colombia = _toColombiaTime(dt);
    if (_localeReady) {
      return DateFormat("dd 'de' MMMM 'de' yyyy, HH:mm", 'es').format(colombia);
    } else {
      return DateFormat('dd/MM/yyyy HH:mm').format(colombia);
    }
  }

  void _computeDynamicBuckets(List<Map<String, dynamic>> samples) {
    samples.sort((a, b) => (a['t'] as num).compareTo(b['t'] as num));
    final first = DateTime.fromMillisecondsSinceEpoch((samples.first['t'] as num).toInt());
    startTime = first;
    final last = DateTime.fromMillisecondsSinceEpoch((samples.last['t'] as num).toInt());
    final totalSeconds = last.difference(first).inSeconds;

    if (totalSeconds < 120) {
      segmentMinutes = 0; // buckets per second
    } else if (totalSeconds < 600) {
      segmentMinutes = 1; // each minute
    } else if (totalSeconds < 3600) {
      segmentMinutes = 5; // every 5 minutes
    } else {
      segmentMinutes = 60; // per hour
    }

    int bucketSeconds = (segmentMinutes == 0) ? 1 : segmentMinutes * 60;
    final buckets = (totalSeconds / bucketSeconds).ceil().clamp(1, 200);

    List<int> goodCounts = List.filled(buckets, 0);
    List<int> totalCounts = List.filled(buckets, 0);

    for (var s in samples) {
      final t = DateTime.fromMillisecondsSinceEpoch((s['t'] as num).toInt());
      final idx = t.difference(first).inSeconds ~/ bucketSeconds;
      final i = idx.clamp(0, buckets - 1);
      totalCounts[i] += 1;
      if (s['good'] == 1 || s['good'] == true) goodCounts[i] += 1;
    }

    segmentPercent = List.generate(buckets, (i) {
      if (totalCounts[i] == 0) return 0.0;
      return (goodCounts[i] / totalCounts[i]) * 100.0;
    });
  }

  void _approximateBuckets(PostureSession s) {
    DateTime start;
    try {
      start = DateTime.parse(s.date).toLocal();
    } catch (_) {
      start = DateTime.now().subtract(Duration(seconds: s.totalSeconds));
    }
    startTime = start;

    final totalSec = s.totalSeconds > 0 ? s.totalSeconds : 1;
    segmentMinutes = (totalSec < 3600) ? 5 : 60;
    final buckets = (totalSec / (segmentMinutes * 60)).ceil().clamp(1, 24);
    final perBucketTotal = List.filled(buckets, 0.0);
    final perBucketGood = List.filled(buckets, 0.0);

    for (int i = 0; i < buckets; i++) {
      perBucketTotal[i] = (totalSec ~/ buckets).toDouble();
      perBucketGood[i] = ((perBucketTotal[i] / totalSec) * s.goodSeconds).toDouble();
    }

    segmentPercent = List.generate(buckets, (i) {
      if (perBucketTotal[i] == 0) return 0.0;
      return (perBucketGood[i] / perBucketTotal[i]) * 100.0;
    });
  }

  // Build BarChartGroupData for each segment
  List<BarChartGroupData> _makeGroups() {
    return segmentPercent.asMap().entries.map((e) {
      final idx = e.key;
      final val = e.value;
      final isTouched = idx == _touchedGroupIndex;
      final color = isTouched ? Colors.blueAccent.shade700 : Colors.blueAccent;
      return BarChartGroupData(
        x: idx,
        barsSpace: 4,
        barRods: [
          BarChartRodData(
            toY: val,
            width: 14,
            borderRadius: BorderRadius.circular(4),
            rodStackItems: [],
            color: color,
            backDrawRodData: BackgroundBarChartRodData(
              show: true,
              toY: 100,
              color: Colors.grey.shade200,
            ),
          ),
        ],
      );
    }).toList();
  }

  // x axis label (time for index)
  String _labelForIndex(int idx) {
    if (startTime == null) return 'S${idx + 1}';
    final secondsOffset = (segmentMinutes == 0) ? idx : idx * segmentMinutes * 60;
    final dt = startTime!.add(Duration(seconds: secondsOffset));
    final col = _toColombiaTime(dt);
    // show only hour:minute, if many segments we show a reduced set
    return DateFormat.Hm().format(col);
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.session;
    final dateParsed = DateTime.tryParse(s.date);
    final formattedDate = dateParsed != null ? _formatDate(dateParsed) : s.date;
    final pct = s.totalSeconds > 0
        ? (s.goodSeconds / s.totalSeconds * 100).toStringAsFixed(1)
        : '0.0';
    final durationStr = _formatDuration(s.totalSeconds);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Detalle de sesión'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Card(
                    color: Colors.blue[50],
                    elevation: 2,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    child: ListTile(
                      leading: const Icon(Icons.access_time, color: Colors.blue),
                      title: Text(formattedDate, style: const TextStyle(fontWeight: FontWeight.w600)),
                      subtitle: Text('Duración: $durationStr\nBuena postura: $pct%',
                          style: const TextStyle(fontSize: 14)),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text('Evolución de la postura (por segmentos)',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                  const SizedBox(height: 8),
                  Expanded(
                    child: segmentPercent.isEmpty
                        ? const Center(child: Text('No hay datos para mostrar'))
                        : Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4.0),
                            child: BarChart(
                              BarChartData(
                                maxY: 100,
                                alignment: BarChartAlignment.spaceBetween,
                                barTouchData: BarTouchData(
                                  enabled: true,
                                  touchTooltipData: BarTouchTooltipData(
                                    tooltipPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                                    getTooltipItem: (group, groupIndex, rod, rodIndex) {
                                      final value = segmentPercent[group.x.toInt()];
                                      final label = _labelForIndex(group.x.toInt());
                                      return BarTooltipItem(
                                        '$label\n${value.toStringAsFixed(1)} %',
                                        const TextStyle(color: Colors.white),
                                      );
                                    },
                                  ),
                                  touchCallback: (event, response) {
                                    if (response == null || response.spot == null) {
                                      setState(() => _touchedGroupIndex = null);
                                      return;
                                    }
                                    setState(() => _touchedGroupIndex = response.spot!.touchedBarGroupIndex);
                                  },
                                ),
                                titlesData: FlTitlesData(
                                  leftTitles: AxisTitles(
                                    sideTitles: SideTitles(
                                      showTitles: true,
                                      reservedSize: 40,
                                      getTitlesWidget: (value, meta) {
                                        return Text('${value.toInt()}%', style: const TextStyle(fontSize: 12));
                                      },
                                      interval: 20,
                                    ),
                                  ),
                                  bottomTitles: AxisTitles(
                                    sideTitles: SideTitles(
                                      showTitles: true,
                                      getTitlesWidget: (value, meta) {
                                        final idx = value.toInt();
                                        // show labels sparsely if many
                                        if (segmentPercent.length > 12) {
                                          final step = (segmentPercent.length / 8).ceil();
                                          if (idx % step != 0) return const SizedBox.shrink();
                                        }
                                        final lbl = _labelForIndex(idx);
                                        return Padding(
                                          padding: const EdgeInsets.only(top: 6),
                                          child: Text(lbl, style: const TextStyle(fontSize: 10)),
                                        );
                                      },
                                    ),
                                  ),
                                ),
                                gridData: FlGridData(show: true, horizontalInterval: 20),
                                borderData: FlBorderData(show: false),
                                barGroups: _makeGroups(),
                                groupsSpace: 8,
                                extraLinesData: ExtraLinesData(),
                              ),
                            ),
                          ),
                  ),
                ],
              ),
            ),
    );
  }

  // Helper: format seconds as Xm Ys
  String _formatDuration(int seconds) {
    if (seconds < 60) return '${seconds}s';
    final m = seconds ~/ 60;
    final s = seconds % 60;
    if (m < 60) return '${m}m ${s}s';
    final h = m ~/ 60;
    final rm = m % 60;
    return '${h}h ${rm}m';
  }
}
