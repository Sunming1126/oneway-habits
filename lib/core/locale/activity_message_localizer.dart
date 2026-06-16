import '../../l10n/app_localizations.dart';

/// Localizes activity rows by [type] and quoted payload in [message].
class ActivityMessageLocalizer {
  static String format(AppLocalizations l10n, Map<String, dynamic> row) {
    final type = row['type'] as String? ?? '';
    final actor = _localActor(l10n, row['actor_name'] as String? ?? '');
    final message = row['message'] as String? ?? '';
    final quoted = _extractQuoted(message);

    switch (type) {
      case 'create':
        if (quoted != null) return l10n.activityCreated(actor, quoted);
        break;
      case 'complete':
        if (quoted != null) return l10n.activityCompleted(actor, quoted);
        break;
      case 'reopen':
        if (quoted != null) return l10n.activityReopened(actor, quoted);
        break;
      case 'join':
        if (quoted != null) {
          if (message.contains('created group')) {
            return l10n.activityCreatedGroup(actor, quoted);
          }
          return l10n.activityJoinedGroup(actor, quoted);
        }
        break;
      case 'leave':
        if (quoted != null) return l10n.activityLeftGroup(actor, quoted);
        break;
      case 'voice':
        if (quoted != null) {
          if (message.toLowerCase().contains('auto-saved') ||
              message.contains('自动保存')) {
            return l10n.activityVoiceAuto(actor, quoted);
          }
          return l10n.activityVoiceSaved(actor, quoted);
        }
        break;
    }

    // Fallback: replace "You" with localized pronoun in legacy messages
    if (actor == l10n.you && message.startsWith('You ')) {
      return message.replaceFirst('You ', '${l10n.you} ');
    }
    return message;
  }

  static String _localActor(AppLocalizations l10n, String name) {
    if (name == 'You' || name == '你') return l10n.you;
    return name;
  }

  static String? _extractQuoted(String message) {
    final start = message.indexOf('"');
    if (start < 0) return null;
    final end = message.indexOf('"', start + 1);
    if (end < 0) return null;
    return message.substring(start + 1, end);
  }
}
