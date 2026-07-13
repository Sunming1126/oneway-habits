import '../models/task_model.dart';
import 'memo_time_parser.dart';

enum IntentType { memo, expense, journal }

enum VoiceParseTarget { auto, memo, expense, journal }

/// 记事正文美化的力度档次。
enum PolishLevel { light, deep }

/// 用户小组引用，供语音解析匹配群组名。
class UserGroupRef {
  final String id;
  final String name;
  final int colorValue;
  final String initial;

  const UserGroupRef({
    required this.id,
    required this.name,
    required this.colorValue,
    required this.initial,
  });
}

/// LLM 解析出来的备忘录草稿。
class ParsedMemo {
  final String title;
  final DateTime? dueDate;
  final TaskPriority priority;
  final String? groupId;
  final String? groupName;
  final String? notes;

  ParsedMemo({
    required this.title,
    this.dueDate,
    this.priority = TaskPriority.medium,
    this.groupId,
    this.groupName,
    this.notes,
  });

  ParsedMemo copyWith({
    String? title,
    DateTime? dueDate,
    TaskPriority? priority,
    String? groupId,
    String? groupName,
    String? notes,
    bool clearDueDate = false,
    bool clearGroup = false,
  }) {
    return ParsedMemo(
      title: title ?? this.title,
      dueDate: clearDueDate ? null : (dueDate ?? this.dueDate),
      priority: priority ?? this.priority,
      groupId: clearGroup ? null : (groupId ?? this.groupId),
      groupName: clearGroup ? null : (groupName ?? this.groupName),
      notes: notes ?? this.notes,
    );
  }
}

/// LLM 解析出来的账单/记账草稿。
class ParsedExpense {
  final double amount;
  final String? currency;
  final String category;
  final String? description;
  final DateTime? expenseDate;
  final bool isAsset;
  final String? assetName;
  final double? assetValue;
  final String notes;

  ParsedExpense({
    required this.amount,
    this.currency,
    this.category = 'other',
    this.description,
    this.expenseDate,
    this.isAsset = false,
    this.assetName,
    this.assetValue,
    this.notes = '',
  });

  ParsedExpense copyWith({
    double? amount,
    String? currency,
    String? category,
    String? description,
    DateTime? expenseDate,
    bool? isAsset,
    String? assetName,
    double? assetValue,
    String? notes,
    bool clearAsset = false,
  }) {
    return ParsedExpense(
      amount: amount ?? this.amount,
      currency: currency ?? this.currency,
      category: category ?? this.category,
      description: description ?? this.description,
      expenseDate: expenseDate ?? this.expenseDate,
      isAsset: clearAsset ? false : (isAsset ?? this.isAsset),
      assetName: clearAsset ? null : (assetName ?? this.assetName),
      assetValue: clearAsset ? null : (assetValue ?? this.assetValue),
      notes: notes ?? this.notes,
    );
  }
}

/// LLM 解析出来的日记草稿。
class ParsedJournal {
  final String content;
  final DateTime? journalDate;

  ParsedJournal({required this.content, this.journalDate});
}

/// 语音输入的 LLM 分类结果：包含意图类型和对应的结构化数据。
class VoiceIntentResult {
  final IntentType intent;
  final ParsedMemo memo;
  final ParsedExpense expense;
  final ParsedJournal journal;

  VoiceIntentResult({
    required this.intent,
    ParsedMemo? memo,
    ParsedExpense? expense,
    ParsedJournal? journal,
  }) : memo = memo ?? ParsedMemo(title: ''),
       expense = expense ?? ParsedExpense(amount: 0),
       journal = journal ?? ParsedJournal(content: '');

  factory VoiceIntentResult.memo(ParsedMemo m) =>
      VoiceIntentResult(intent: IntentType.memo, memo: m);

  factory VoiceIntentResult.expense(ParsedExpense e) =>
      VoiceIntentResult(intent: IntentType.expense, expense: e);

  factory VoiceIntentResult.journal(ParsedJournal j) =>
      VoiceIntentResult(intent: IntentType.journal, journal: j);
}

abstract class LlmService {
  /// 把一段自然语言转成结构化的备忘录草稿。
  Future<ParsedMemo> parseMemo(
    String transcript, {
    List<UserGroupRef> groups = const [],
  });

  /// 把一段自然语言转成结构化的账单草稿。
  Future<ParsedExpense> parseExpense(String transcript, {String locale = 'zh'});

  /// 识别语音输入的意图（备忘 or 记账），返回对应草稿。
  Future<VoiceIntentResult> classifyAndParse(
    String transcript, {
    List<UserGroupRef> groups = const [],
    String locale = 'zh',
    VoiceParseTarget target = VoiceParseTarget.auto,
  });

  /// 美化记事正文（轻度整理 / 深度改写）。返回润色后的纯文本；
  /// 失败/空结果返回 null（调用方应保留原文，避免正文被清空）。
  Future<String?> polishContent(
    String content,
    PolishLevel level, {
    String locale = 'zh',
  });
}

/// 本地关键字兜底实现（离线时可用）。
class DefaultLlmService implements LlmService {
  DefaultLlmService._();
  static final DefaultLlmService instance = DefaultLlmService._();

  @override
  Future<ParsedMemo> parseMemo(
    String transcript, {
    List<UserGroupRef> groups = const [],
  }) async {
    await Future.delayed(const Duration(milliseconds: 600));
    return ParsedMemo(
      title: transcript.trim(),
      dueDate: MemoTimeParser.parseDueDate(transcript),
      notes: transcript,
    );
  }

  @override
  Future<ParsedExpense> parseExpense(
    String transcript, {
    String locale = 'zh',
  }) async {
    await Future.delayed(const Duration(milliseconds: 600));
    return ParsedExpense(amount: 0, notes: transcript, description: transcript);
  }

  @override
  Future<VoiceIntentResult> classifyAndParse(
    String transcript, {
    List<UserGroupRef> groups = const [],
    String locale = 'zh',
    VoiceParseTarget target = VoiceParseTarget.auto,
  }) async {
    await Future.delayed(const Duration(milliseconds: 600));
    if (target == VoiceParseTarget.memo) {
      final memo = await parseMemo(transcript, groups: groups);
      return VoiceIntentResult.memo(memo);
    }
    if (target == VoiceParseTarget.expense) {
      final expense = await parseExpense(transcript, locale: locale);
      return VoiceIntentResult.expense(expense);
    }
    if (target == VoiceParseTarget.journal) {
      return VoiceIntentResult.journal(
        ParsedJournal(content: transcript.trim(), journalDate: DateTime.now()),
      );
    }
    final lower = transcript.toLowerCase();
    final expenseKeywords = [
      '花了',
      '消费',
      '支出',
      '买了',
      '花费',
      '付了',
      '转账',
      '充值',
      'cost',
      'spent',
      'paid',
      'bought',
      'buy',
      'expense',
      '花费',
      '收入',
      '工资',
      '赚了',
      '入账',
      'income',
      'salary',
      'earned',
      '记账',
      '记一下账',
      '这笔',
      '消费了',
      '支出是',
    ];
    final reminderKeywords = [
      '提醒',
      '记得',
      '待办',
      '叫我',
      '通知我',
      '闹钟',
      'remind',
      'reminder',
    ];
    final hasExpenseKeyword = expenseKeywords.any((kw) => lower.contains(kw));
    final hasReminderKeyword = reminderKeywords.any((kw) => lower.contains(kw));
    final hasRelativeDue = MemoTimeParser.parseDueDate(transcript) != null;
    final hasAmount = RegExp(r'\d+').hasMatch(transcript);

    if ((hasReminderKeyword && hasRelativeDue) ||
        (hasRelativeDue && !hasExpenseKeyword)) {
      final memo = await parseMemo(transcript, groups: groups);
      return VoiceIntentResult.memo(memo);
    }
    if (hasExpenseKeyword || hasAmount) {
      final expense = await parseExpense(transcript, locale: locale);
      return VoiceIntentResult.expense(expense);
    }
    final memo = await parseMemo(transcript, groups: groups);
    return VoiceIntentResult.memo(memo);
  }

  @override
  Future<String?> polishContent(
    String content,
    PolishLevel level, {
    String locale = 'zh',
  }) async {
    // 离线兜底：直接返回原文（不美化），由调用方决定是否提示。
    return content.trim().isEmpty ? null : content.trim();
  }
}
