import 'llm_service.dart';

/// Resolves [ParsedMemo.groupName] / [ParsedMemo.groupId] from LLM output and transcript.
class MemoGroupResolver {
  MemoGroupResolver._();

  static ParsedMemo apply(
    ParsedMemo memo,
    String transcript,
    List<UserGroupRef> groups,
  ) {
    if (groups.isEmpty) return memo;

    UserGroupRef? matched;

    if (memo.groupName != null && memo.groupName!.trim().isNotEmpty) {
      matched = _matchByName(memo.groupName!.trim(), groups);
    }

    matched ??= _matchFromTranscript(transcript, groups);

    if (matched == null) return memo;

    return memo.copyWith(
      groupId: matched.id,
      groupName: matched.name,
    );
  }

  static UserGroupRef? _matchByName(String name, List<UserGroupRef> groups) {
    final n = name.trim();
    final lower = n.toLowerCase();
    // Strip common group suffix words from LLM output (e.g. "家庭群" → "家庭")
    final stripped = n.replaceAll(RegExp(r'(小组|群组|群|组)$'), '').trim();

    // 1. Exact match (handles short/numeric names like "12", "123")
    for (final g in groups) {
      if (g.name == n || g.name.toLowerCase() == lower) return g;
    }
    // 2. Suffix-stripped match
    if (stripped.isNotEmpty && stripped != n) {
      for (final g in groups) {
        if (g.name == stripped ||
            g.name.toLowerCase() == stripped.toLowerCase()) {
          return g;
        }
      }
    }
    // 3. Partial containment (group name contained in LLM output token)
    for (final g in groups) {
      if (lower.contains(g.name.toLowerCase()) ||
          g.name.toLowerCase().contains(lower)) {
        return g;
      }
    }
    return null;
  }

  /// Longest group name first to avoid partial matches.
  static UserGroupRef? _matchFromTranscript(
    String transcript,
    List<UserGroupRef> groups,
  ) {
    final sorted = List<UserGroupRef>.from(groups)
      ..sort((a, b) => b.name.length.compareTo(a.name.length));

    for (final g in sorted) {
      if (_mentionsGroup(transcript, g.name)) return g;
    }
    return null;
  }

  static bool _mentionsGroup(String transcript, String groupName) {
    if (groupName.isEmpty || !transcript.contains(groupName)) return false;

    final escaped = RegExp.escape(groupName);

    final contextPatterns = [
      RegExp('$escaped\\s*(小组|群组|群|组)'),
      RegExp('在\\s*$escaped\\s*(小组|群组|群|组)?'),
      RegExp('给\\s*$escaped\\s*(小组|群组|群|组)?'),
      RegExp('$escaped\\s*(小组|群组|群|组)?\\s*的'),
      RegExp('$escaped\\s*(小组|群组|群|组)?\\s*里'),
      RegExp('$escaped\\s*(小组|群组|群|组)?\\s*设置'),
      RegExp('$escaped\\s*(小组|群组|群|组)?\\s*任务'),
    ];

    for (final p in contextPatterns) {
      if (p.hasMatch(transcript)) return true;
    }

    // Short / numeric names need explicit group context words to avoid
    // false positives (e.g. "提醒我明天下午三点买123个苹果" should NOT match group "123")
    if (groupName.length <= 4 || RegExp(r'^\d+$').hasMatch(groupName)) {
      return false;
    }

    return transcript.contains(groupName);
  }
}
