import 'dart:convert';

class JournalAttachment {
  final String id;
  final String type;
  final String path;
  final String label;
  final int? durationMs;
  final DateTime createdAt;

  const JournalAttachment({
    required this.id,
    required this.type,
    required this.path,
    this.label = '',
    this.durationMs,
    required this.createdAt,
  });

  bool get isImage => type == 'image';
  bool get isAudio => type == 'audio';

  Map<String, dynamic> toMap() => {
    'id': id,
    'type': type,
    'path': path,
    'label': label,
    'durationMs': durationMs,
    'createdAt': createdAt.toIso8601String(),
  };

  factory JournalAttachment.fromMap(Map<String, dynamic> m) {
    return JournalAttachment(
      id: m['id'] as String? ?? '',
      type: m['type'] as String? ?? '',
      path: m['path'] as String? ?? '',
      label: m['label'] as String? ?? '',
      durationMs: m['durationMs'] as int?,
      createdAt: m['createdAt'] != null
          ? DateTime.tryParse(m['createdAt'] as String) ?? DateTime.now()
          : DateTime.now(),
    );
  }

  static List<JournalAttachment> listFromJson(String? raw) {
    if (raw == null || raw.isEmpty) return const [];
    return listFromRaw(raw);
  }

  static List<JournalAttachment> listFromRaw(dynamic raw) {
    if (raw == null) return const [];
    try {
      final decoded = raw is String ? jsonDecode(raw) : raw;
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map>()
          .map((m) => JournalAttachment.fromMap(Map<String, dynamic>.from(m)))
          .where((a) => a.id.isNotEmpty && a.type.isNotEmpty)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  static String listToJson(List<JournalAttachment> attachments) =>
      jsonEncode(attachments.map((a) => a.toMap()).toList());
}

class JournalModel {
  final String id;
  final String userId;
  final String content;
  final String? mood;
  final List<JournalAttachment> attachments;
  final DateTime journalDate;
  final DateTime createdAt;
  final DateTime? updatedAt;
  final bool synced;

  JournalModel({
    required this.id,
    this.userId = '',
    required this.content,
    this.mood,
    this.attachments = const [],
    DateTime? journalDate,
    DateTime? createdAt,
    this.updatedAt,
    this.synced = false,
  }) : journalDate = journalDate ?? DateTime.now(),
       createdAt = createdAt ?? DateTime.now();

  Map<String, dynamic> toMap() => {
    'id': id,
    'userId': userId,
    'content': content,
    'mood': mood,
    'attachments': JournalAttachment.listToJson(attachments),
    'journalDate': journalDate.toIso8601String().substring(0, 10),
    'createdAt': createdAt.toIso8601String(),
  };

  factory JournalModel.fromMap(Map<String, dynamic> m) {
    return JournalModel(
      id: m['id'] as String,
      userId: m['userId'] as String? ?? '',
      content: m['content'] as String? ?? '',
      mood: m['mood'] as String?,
      attachments: JournalAttachment.listFromRaw(
        m['attachments'] ?? m['attachments_json'],
      ),
      journalDate: m['journalDate'] != null
          ? DateTime.tryParse(m['journalDate'] as String)
          : null,
      createdAt: m['createdAt'] != null
          ? DateTime.tryParse(m['createdAt'] as String)
          : null,
      updatedAt: m['updatedAt'] != null
          ? DateTime.tryParse(m['updatedAt'] as String)
          : null,
    );
  }

  JournalModel copyWith({
    String? content,
    String? mood,
    List<JournalAttachment>? attachments,
    DateTime? journalDate,
  }) {
    return JournalModel(
      id: id,
      userId: userId,
      content: content ?? this.content,
      mood: mood ?? this.mood,
      attachments: attachments ?? this.attachments,
      journalDate: journalDate ?? this.journalDate,
      createdAt: createdAt,
      updatedAt: DateTime.now(),
      synced: synced,
    );
  }
}
