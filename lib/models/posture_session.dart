// lib/models/posture_session.dart
class PostureSession {
  final int id;
  final String date; // ISO8601 string para mostrar
  final int totalSeconds;
  final int goodSeconds;

  PostureSession({
    required this.id,
    required this.date,
    required this.totalSeconds,
    required this.goodSeconds,
  });

  factory PostureSession.fromMap(Map<String, Object?> m) {
    final int id = (m['id'] as int?) ?? 0;
    final int? startTs = (m['start_ts'] as int?);
    final int total = (m['total_seconds'] ?? m['totalSeconds'] ?? 0) as int;
    final int good = (m['good_seconds'] ?? m['goodSeconds'] ?? 0) as int;

    String dateStr;
    if (startTs != null && startTs > 0) {
      dateStr = DateTime.fromMillisecondsSinceEpoch(startTs).toIso8601String();
    } else if (m['date'] != null) {
      dateStr = m['date'] as String;
    } else {
      dateStr = DateTime.now().toIso8601String();
    }

    return PostureSession(
      id: id,
      date: dateStr,
      totalSeconds: total,
      goodSeconds: good,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'date': date,
      'total_seconds': totalSeconds,
      'good_seconds': goodSeconds,
    };
  }
}
