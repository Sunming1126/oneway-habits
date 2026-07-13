import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart' show debugPrint, compute;
import 'package:http/http.dart' as http;
import '../../core/locale/locale_service.dart';
import '../models/task_model.dart';
import 'llm_service.dart';
import 'memo_time_parser.dart';

// ─────────────────────────────────────────────────────────────────────────────
// 配置
// ─────────────────────────────────────────────────────────────────────────────

class DashScopeConfig {
  static const apiKey = 'sk-7bec309f11f74febb153b1b0be4680bd';
  static const baseUrl = 'https://dashscope.aliyuncs.com';
  static const compatBase = 'https://dashscope.aliyuncs.com/compatible-mode/v1';
  static const asrModel = 'fun-asr';
  static const llmModel = 'qwen3.5-flash';
}

// ─────────────────────────────────────────────────────────────────────────────
// fun-asr REST 实现（data URL 绕过文件托管问题）
// ─────────────────────────────────────────────────────────────────────────────

/// Encode audio bytes to base64 in an isolate to avoid blocking the main thread.
/// This is especially important for long voice recordings (60s WAV = ~10MB).
Future<String> _encodeBase64Isolate(List<int> bytes) async {
  return compute(_encodeBase64Sync, bytes);
}

String _encodeBase64Sync(List<int> bytes) => base64.encode(bytes);

class DashScopeAsrService {
  DashScopeAsrService._();
  static final DashScopeAsrService instance = DashScopeAsrService._();

  static const _headers = {
    'Authorization': 'Bearer ${DashScopeConfig.apiKey}',
    'Content-Type': 'application/json',
  };

  Future<String> _submitTask(String dataUrl, String lang) async {
    final uri = Uri.parse(
      '${DashScopeConfig.baseUrl}/api/v1/services/audio/asr/transcription',
    );
    final asyncHeaders = Map<String, String>.from(_headers)
      ..['X-DashScope-Async'] = 'enable';
    final resp = await http.post(
      uri,
      headers: asyncHeaders,
      body: jsonEncode({
        'model': DashScopeConfig.asrModel,
        'input': {
          'file_urls': [dataUrl],
        },
        'parameters': {
          'language_hints': [lang],
        },
      }),
    );
    if (resp.statusCode != 200) {
      throw Exception('ASR submit failed ${resp.statusCode}: ${resp.body}');
    }
    final data = jsonDecode(resp.body) as Map<String, dynamic>;
    return (data['output'] as Map<String, dynamic>)['task_id'] as String;
  }

  Future<String> _pollTask(String taskId) async {
    for (var i = 0; i < 60; i++) {
      await Future.delayed(const Duration(seconds: 3));
      final resp = await http.get(
        Uri.parse('${DashScopeConfig.baseUrl}/api/v1/tasks/$taskId'),
        headers: _headers,
      );
      if (resp.statusCode != 200) continue;
      final data = jsonDecode(resp.body) as Map<String, dynamic>;
      final output = data['output'] as Map<String, dynamic>;
      final status = output['task_status'] as String;
      if (status == 'SUCCEEDED') {
        final results = output['results'] as List<dynamic>;
        if (results.isNotEmpty) {
          return (results.first as Map<String, dynamic>)['transcription_url']
              as String;
        }
        throw Exception('ASR succeeded but results empty');
      }
      if (status == 'FAILED') {
        throw Exception('ASR task FAILED: ${resp.body}');
      }
    }
    throw Exception('ASR polling timeout');
  }

  Future<String> _fetchTranscript(String transcriptionUrl) async {
    final resp = await http.get(Uri.parse(transcriptionUrl));
    if (resp.statusCode != 200) {
      throw Exception('Fetch transcript failed: ${resp.statusCode}');
    }
    final data = jsonDecode(resp.body) as Map<String, dynamic>;
    final transcripts = data['transcripts'] as List<dynamic>?;
    if (transcripts == null || transcripts.isEmpty) return '';
    return (transcripts.first as Map<String, dynamic>)['text'] as String? ?? '';
  }

  Future<String> transcribe(File audioFile, String lang) async {
    final bytes = audioFile.readAsBytesSync();
    // Encode on a separate isolate so the main thread stays responsive.
    final b64 = await _encodeBase64Isolate(bytes);
    final dataUrl = 'data:audio/wav;base64,$b64';
    debugPrint('[ASR] data URL length: ${dataUrl.length}');
    final taskId = await _submitTask(dataUrl, lang);
    debugPrint('[ASR] Task submitted: $taskId');
    final resultUrl = await _pollTask(taskId);
    debugPrint('[ASR] Task completed, fetching result');
    return _fetchTranscript(resultUrl);
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// qwen LLM — 意图识别 + 备忘录/账单解析
// ─────────────────────────────────────────────────────────────────────────────

class DashScopeLlmService implements LlmService {
  DashScopeLlmService._();
  static final DashScopeLlmService instance = DashScopeLlmService._();

  String _currentTimeContext() {
    final now = DateTime.now();
    final offset = now.timeZoneOffset;
    final totalMinutes = offset.inMinutes.abs();
    final sign = offset.isNegative ? '-' : '+';
    final hours = (totalMinutes ~/ 60).toString().padLeft(2, '0');
    final minutes = (totalMinutes % 60).toString().padLeft(2, '0');
    return '${now.toIso8601String()} UTC$sign$hours:$minutes (${now.timeZoneName})';
  }

  String _buildMemoPrompt(
    List<UserGroupRef> groups,
    String locale, {
    bool forceTaskContext = false,
  }) {
    final today = DateTime.now().toIso8601String().substring(0, 10);
    final nowContext = _currentTimeContext();
    final groupList = groups.isEmpty
        ? (locale == 'zh' ? '（暂无群组）' : '(No groups)')
        : groups.map((g) => '"${g.name}"').join(', ');
    final forceTaskRules = forceTaskContext
        ? '''
页面上下文：用户当前在「待办」页面。无论句子听起来像日记、经历还是感想，都必须抽取成待办任务，不要返回日记内容。
- 标题只保留可以作为待办事项的动作或事情，例如「我今天去看电影了」应输出 title「去看电影」。
- 如果只提到日期但没有具体几点，due 填当天 00:00:00，代表全天。
- 如果完全没有提到日期或时间，due 填今天 00:00:00，代表今天全天。
- 严禁把「去了、看了、吃了」这类过去式口语作为日记处理；在待办页一律转成待办标题。
'''
        : '';

    if (locale == 'zh') {
      return '''
你是一个智能备忘录助手。用户会用中文口语描述一件事，你需要从中提取结构化信息并以 JSON 格式返回。
返回格式（严格 JSON，不含 markdown 代码块）：
{
  "title": "任务标题（简洁清晰，不要包含群组名称）",
  "due": "ISO8601 日期时间或 null，如 2025-06-01T15:00:00",
  "priority": "high|medium|low",
  "group": "群组名称或 null",
  "notes": "原始文本"
}
今天是 $today。
当前本地时间是 $nowContext。
用户的群组列表：$groupList
$forceTaskRules
规则：
- 解析「半小时后」「30分钟后」「2小时后」「今晚」「明早」等相对时间时，必须以“当前本地时间”为基准计算 due。
- 用户说「提醒我……」时，due 字段填写用户希望被提醒的准确时间，而不是随意推测的下午或晚上时间。
- title 只保留用户要做的事，不要包含日期、时间、“提醒我”“记得”等触发词；例如「下午6:10提醒我去打球」的 title 应为「去打球」。
- 若用户说「在XX群」「XX组里」「给XX群」「XX小组」「XX组」等，group 字段填对应群组名，名称必须与列表中完全一致（包括纯数字名如 "12"、"123"）。
- 未明确提及任何群组名则 group 填 null。
- 优先使用精确匹配，群组名可能是纯数字或极短字符，不要随意忽略。
- ASR 语音识别抗噪与纠错：用户的输入属于语音直接转录，偶发出现同音字、拼写或近音错字，请根据日常语境逻辑予以智能识别并合理修正。
- 在生成简洁的 "title" 任务标题时，应当自动净化口语中的无意义语气助词（例如："那个"、"呃"、"啊"、"哈"等）。
''';
    } else if (locale == 'ja') {
      return '''
あなたはインテリジェントなメモアシスタントです。ユーザーが日本語の話し言葉で予定を説明しますので、構造化された情報を抽出し、JSONフォーマットで返してください。
返す形式（厳密なJSON、markdownコードブロックは含まないこと）：
{
  "title": "タスクタイトル（簡潔で明確に。グループ名は含めないでください。言語は日本語にしてください）",
  "due": "ISO8601日付形式またはnull、例：2025-06-01T15:00:00",
  "priority": "high|medium|low",
  "group": "グループ名またはnull",
  "notes": "元のテキスト"
}
本日は $today です。
現在のローカル時刻は $nowContext です。
ユーザーのグループリスト：$groupList
''';
    } else if (locale == 'es') {
      return '''
Eres un asistente de notas inteligente. El usuario describira un evento de forma oral en espanol, extrae la informacion estructurada y devuelvela en JSON.
Formato (JSON estricto):
{
  "title": "Titulo de la tarea (conciso y claro)",
  "due": "ISO8601 datetime o null",
  "priority": "high|medium|low",
  "group": "Nombre del grupo o null",
  "notes": "Texto original"
}
Fecha actual: $today.
Hora local actual: $nowContext.
''';
    }
    return '''
You are an intelligent memo assistant. Extract structured info and return JSON.
Return format (strict JSON, no markdown):
{
  "title": "Task title (concise, clear)",
  "due": "ISO8601 datetime or null",
  "priority": "high|medium|low",
  "group": "Group name or null",
  "notes": "Original text"
}
Today is $today.
Current local time is $nowContext.
For relative reminders like "in 30 minutes" or "in 2 hours", compute due from the current local time.
${forceTaskContext ? 'Page context: the user is on the Tasks page. Always extract a task, even if the sentence sounds like a journal entry. If no specific time is mentioned, set due to today at 00:00:00 as all-day.' : ''}
''';
  }

  String _buildExpensePrompt(String locale) {
    final today = DateTime.now().toIso8601String().substring(0, 10);
    if (locale == 'zh') {
      return '''
你是一个智能记账助手。用户会用中文口语描述一笔消费或收入，你需要从中提取结构化信息并以 JSON 格式返回。
返回格式（严格 JSON，不含 markdown 代码块）：
{
  "amount": "数字金额（支出为负数，收入为正数，如 -38.5、+8000）",
  "currency": "CNY",
  "category": "food|transport|shopping|housing|entertain|health|education|travel|utilities|salary|investment|other",
  "description": "简洁的账单描述（10个字以内，如"午餐"、"打车费"、"工资"）",
  "isAsset": false,
  "assetName": null,
  "assetValue": null,
  "expenseDate": "ISO8601 日期，如 2025-06-01（用户提到具体日期则用指定日期，未提则用今天）",
  "notes": "原始语音文本"
}
规则：
- 金额识别：支持中文数字（如"三十八块五"=38.5，"八千"=8000，"三十二"=32）。支出用负数，收入用正数。
- 类别识别：餐饮→food，交通→transport，购物→shopping，住房→housing，娱乐→entertain，健康→health，教育→education，旅行→travel，水电煤→utilities，工资/收入→salary，投资理财→investment，其余→other。
- isAsset：只有当用户说"记为资产""这是我的资产""固定资产""买了房子"等明确表示资产时才为 true，否则 false。
- ASR 纠错：对同音字、数字近音字进行智能纠错。
今天是 $today。
''';
    } else if (locale == 'ja') {
      return '''
あなたはインテリジェントな経費管理アシスタントです。支出や収入をJSONで返してください。
{
  "amount": "金額（支出は負数、収入は正数）",
  "currency": "JPY",
  "category": "food|transport|shopping|housing|entertain|health|education|travel|utilities|salary|investment|other",
  "description": "簡潔な説明（10文字以内）",
  "isAsset": false,
  "expenseDate": "ISO8601日付",
  "notes": "元のテキスト"
}
今日は $today です。
''';
    }
    return '''
You are an intelligent expense tracker. Extract expense info and return JSON.
{
  "amount": "number (negative for expense, positive for income)",
  "currency": "USD",
  "category": "food|transport|shopping|housing|entertain|health|education|travel|utilities|salary|investment|other",
  "description": "brief description",
  "isAsset": false,
  "expenseDate": "ISO8601 date",
  "notes": "original text"
}
''';
  }

  String _buildIntentPrompt(String locale) {
    if (locale == 'zh') {
      return '''
用户说了一句话，判断意图是「备忘」「记账」还是「日记」，返回 JSON。
返回格式（严格 JSON）：
{
  "intent": "memo|expense|journal",
  "reason": "判断理由（1句话）"
}
判断标准：
- 记账意图：明确提到金额或收支语境（如"30元"、"20块"、"花了"、"买了"、"支出"、"消费"、"工资"、"收入"、"赚了"等）→ expense
- 只有时间数字不是记账，例如「30分钟后提醒我」「2小时后开会」「明天3点收衣服」都属于 memo。
- 日记意图：分享已经发生的经历、回忆、感悟、记录心情、记录灵感、写日记、写日志、记录想法、随笔等，不涉及金额和待办事项 → journal
- 备忘意图：安排事项、提醒、计划、约会、会议、任务等，不涉及金额 → memo
- 模糊时：同时涉及金额和待办，以金额为主（expense）；涉及日记/感悟/灵感时优先 journal
''';
    }
    return '''
Classify intent as "memo", "expense", or "journal". Return JSON: {"intent": "memo|expense|journal", "reason": "..."}
Expense if amount/money is clearly mentioned. Time numbers like "in 30 minutes" are not money. Journal if sharing thoughts/feelings/inspiration/diary. Memo if tasks/reminders without money.
''';
  }

  bool _shouldForceMemoIntent(String transcript) {
    final hasRelativeDue = MemoTimeParser.parseDueDate(transcript) != null;
    if (!hasRelativeDue) return false;
    final lower = transcript.toLowerCase();
    final hasReminderSignal = [
      '提醒',
      '记得',
      '待办',
      '叫我',
      '通知我',
      '闹钟',
      'remind',
      'reminder',
    ].any(lower.contains);
    if (hasReminderSignal) return true;

    final hasExpenseSignal = [
      '元',
      '块',
      '花了',
      '消费',
      '支出',
      '花费',
      '付了',
      '转账',
      '充值',
      '工资',
      '收入',
      '赚了',
      '入账',
      'cost',
      'spent',
      'paid',
      'expense',
      'income',
      'salary',
      'earned',
    ].any(lower.contains);
    return !hasExpenseSignal;
  }

  String _buildJournalPrompt(String locale) {
    final today = DateTime.now().toIso8601String().substring(0, 10);
    if (locale == 'zh') {
      return '''
你是一个日记助手。用户会用口语描述一段经历、心情或想法，请提取日记内容和发生日期，并返回严格 JSON。
返回格式：
{
  "content": "只删除日期提示词后的原始正文，不要扩写、不要润色、不要补充情绪或原因",
  "journalDate": "ISO8601 日期，如 2026-06-17"
}
今天是 $today。
日期规则：
- 用户说今天/刚刚/现在，journalDate 用今天。
- 用户说昨天，journalDate 用今天减 1 天。
- 用户说前天，journalDate 用今天减 2 天。
- 用户说大前天，journalDate 用今天减 3 天。
- 用户说上周、上个月、具体日期时，按真实语义解析。
- 用户没有提到日期时，journalDate 用今天。
- content 必须忠实保留用户原话含义，只允许删除“前天/昨天/今天”等日期词以及“我去/我去了”等口语前缀。
- 严禁添加用户没说过的内容，例如“感觉很开心”“很有意义”“心情很好”等。
只返回 JSON，不要 markdown。
''';
    }
    return '''
You are a journal assistant. Extract journal content and the date the event happened. Return strict JSON:
{
  "content": "original content after removing date words only; do not expand, polish, infer emotions, or add details",
  "journalDate": "ISO8601 date, e.g. 2026-06-17"
}
Today is $today.
Rules: today/now means today; yesterday means today minus 1 day; the day before yesterday means today minus 2 days; if no date is mentioned, use today. Content must only remove date words. Never add details or emotions the user did not say.
Return JSON only, no markdown.
''';
  }

  Map<String, dynamic>? _parseJson(String content) {
    try {
      var clean = content
          .replaceAll(RegExp(r'^```json\s*', multiLine: true), '')
          .replaceAll(RegExp(r'^```\s*', multiLine: true), '')
          .trim();
      return jsonDecode(clean) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, dynamic>?> _callLlm(
    String systemPrompt,
    String userContent,
  ) async {
    final uri = Uri.parse('${DashScopeConfig.compatBase}/chat/completions');
    final resp = await http.post(
      uri,
      headers: {
        'Authorization': 'Bearer ${DashScopeConfig.apiKey}',
        'Content-Type': 'application/json',
      },
      body: jsonEncode({
        'model': DashScopeConfig.llmModel,
        'messages': [
          {'role': 'system', 'content': systemPrompt},
          {'role': 'user', 'content': userContent},
        ],
        'temperature': 0.2,
        'enable_thinking': false,
      }),
    );
    if (resp.statusCode != 200) return null;
    try {
      final body = jsonDecode(resp.body) as Map<String, dynamic>;
      final content =
          ((body['choices'] as List).first['message']
                  as Map<String, dynamic>)['content']
              as String;
      return _parseJson(content);
    } catch (_) {
      return null;
    }
  }

  /// 与 [_callLlm] 相同的 HTTP 结构，但返回纯文本而非 JSON。
  /// 供美化等「输出就是正文」的场景使用。
  Future<String?> _callLlmText(
    String systemPrompt,
    String userContent, {
    double temperature = 0.2,
    Duration timeout = const Duration(seconds: 15),
  }) async {
    final uri = Uri.parse('${DashScopeConfig.compatBase}/chat/completions');
    final http.Response resp;
    try {
      resp = await http
          .post(
            uri,
            headers: {
              'Authorization': 'Bearer ${DashScopeConfig.apiKey}',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({
              'model': DashScopeConfig.llmModel,
              'messages': [
                {'role': 'system', 'content': systemPrompt},
                {'role': 'user', 'content': userContent},
              ],
              'temperature': temperature,
              'enable_thinking': false,
            }),
          )
          .timeout(timeout);
    } catch (_) {
      return null;
    }
    if (resp.statusCode != 200) return null;
    try {
      final body = jsonDecode(resp.body) as Map<String, dynamic>;
      final content =
          ((body['choices'] as List).first['message']
                  as Map<String, dynamic>)['content']
              as String;
      final trimmed = content.trim();
      return trimmed.isEmpty ? null : trimmed;
    } catch (_) {
      return null;
    }
  }

  String _polishSystemPrompt(PolishLevel level, String locale) {
    // 两档的核心差异：
    //   light -- 只做「清洁」：删语气词/错字/重复、补标点，但保留用户原话的口语句式和措辞。
    //   deep  -- 在清洁基础上做「书面化重写」：把碎片化的口语重组成通顺的记事正文，
    //            允许调整语序、合并句子、补主语，但仍严禁添加用户未表达的事实或情绪。
    // 关键：deep 不再像 light 那样禁止「改写句式」，这正是两档效果差异的来源。
    final lightRulesZh = '''
你的任务仅是「清洁」，保留用户原话的口语句式与措辞，不做改写：
- 删除语气助词与无意义重复（如「嗯」「呃」「那个」「就是」「然后」「啊」）以及口吃式重复（如「我我我」）。
- 修正 ASR 语音识别产生的近音/同音错字，按日常语境合理还原正确用字。
- 按语义补全逗号、句号、问号等标点，使断句清晰。
- 保留用户的原话措辞、人称与全部事实信息；不要合并句子、不要调整语序、不要补主语、不要改写句式。
- 输出仍是第一人称口语体。
示例（light）：
输入：「嗯那个今天我跟那个小李，呃，去吃了火锅，那个，味道还行」
输出：「今天我跟小李去吃了火锅，味道还行」
''';
    final deepRulesZh = '''
你的任务是「书面化重写」：在完成轻度清洁后，把碎片化的口语重组成通顺、连贯的记事正文：
- 先完成轻度清洁的全部清理（语气词、错字、标点、重复）。
- 重排句子逻辑顺序，合并口语中重复或断裂的碎片句为完整、通顺的句子。
- 补全省略的主语与必要连接词，修正明显的语病，使表达像一篇简短的日记。
- 可以调整措辞使行文更书面，但必须忠实于原意，不得添加用户未表达的事实、原因、细节或情绪，不得杜撰。
示例（deep）：
输入：「嗯那个今天我跟那个小李，呃，去吃了火锅，那个，味道还行」
输出：「今天我和小李一起去吃了火锅。火锅的味道还不错。」
''';
    final lightRulesEn = '''
Your task is only "tidying"; keep the user's spoken phrasing and sentence structure, do not rewrite:
- Remove filler words and meaningless repetition (um, uh, like, you know, so) and stuttering duplicates.
- Fix ASR near-homophone / spelling errors based on context.
- Add punctuation (commas, periods) for clear sentence breaks.
- Preserve the user's wording, person, and all facts. Do not merge sentences, reorder, supply subjects, or rewrite sentence structure.
- Output stays in first-person spoken style.
Example (light):
Input: "um so today I like went with, uh, Tom to get ramen, it was, you know, pretty good"
Output: "Today I went with Tom to get ramen. It was pretty good."
''';
    final deepRulesEn = '''
Your task is "written rewrite": after light tidying, reorganize the fragmented spoken input into smooth, coherent journal prose:
- First apply all light-tidy cleaning (fillers, errors, punctuation, repetition).
- Reorder sentence logic, merge fragmented spoken sentences into complete, smooth ones.
- Supply omitted subjects and necessary connectors; fix obvious grammar, so it reads like a short journal entry.
- You may adjust wording for a more written style, but stay faithful to the meaning. Do not add facts, reasons, details, or emotions the user did not express; do not invent.
Example (deep):
Input: "um so today I like went with, uh, Tom to get ramen, it was, you know, pretty good"
Output: "Today I went to get ramen with Tom. The ramen tasted pretty good."
''';

    final isZh = locale == 'zh' || locale == 'ja'; // ja 复用 zh 规则集（均为 CJK 整理）
    final rules = level == PolishLevel.light
        ? (isZh ? lightRulesZh : lightRulesEn)
        : (isZh ? deepRulesZh : deepRulesEn);

    if (isZh) {
      return '''
你是一个口语记事整理助手。下面是一段语音转写后的记事正文，其中可能含有语气助词、重复、近音错字和混乱语序。请按规则整理后输出纯净正文。
$rules
直接输出整理后的正文，不要解释，不要 markdown，不要前后缀。
''';
    }
    return '''
You are a spoken-note tidying assistant. Below is a journal entry transcribed from speech, which may contain filler words, repetition, near-homophone errors, and tangled word order. Tidy it per the rules and output the clean text.
$rules
Output only the tidied text, no explanation, no markdown, no prefix or suffix.
''';
  }

  /// 美化记事正文。返回润色后的纯文本；调用失败/超时/空结果时返回 null，
  /// 由调用方决定是否保留原文（建议保留，避免正文被清空）。
  @override
  Future<String?> polishContent(
    String content,
    PolishLevel level, {
    String locale = 'zh',
  }) async {
    final trimmed = content.trim();
    if (trimmed.isEmpty) return null;
    final prompt = _polishSystemPrompt(level, locale);
    return _callLlmText(
      prompt,
      trimmed,
      temperature: level == PolishLevel.deep ? 0.5 : 0.2,
    );
  }

  @override
  Future<ParsedMemo> parseMemo(
    String transcript, {
    List<UserGroupRef> groups = const [],
  }) async {
    return _parseMemoInternal(transcript, groups: groups);
  }

  Future<ParsedMemo> _parseMemoForTaskContext(
    String transcript, {
    List<UserGroupRef> groups = const [],
  }) {
    return _parseMemoInternal(
      transcript,
      groups: groups,
      forceTaskContext: true,
    );
  }

  Future<ParsedMemo> _parseMemoInternal(
    String transcript, {
    List<UserGroupRef> groups = const [],
    bool forceTaskContext = false,
  }) async {
    final prompt = _buildMemoPrompt(
      groups,
      LocaleService.instance.localeCode,
      forceTaskContext: forceTaskContext,
    );
    final result = await _callLlm(prompt, transcript);
    if (result == null) {
      final fallback = await DefaultLlmService.instance.parseMemo(
        transcript,
        groups: groups,
      );
      if (!forceTaskContext) return fallback;
      final due = fallback.dueDate ?? _parseAllDayDueFallback(transcript);
      return fallback.copyWith(
        title: _cleanMemoTitle(
          transcript: transcript,
          rawTitle: fallback.title,
          dueDate: due,
          forceTaskContext: true,
        ),
        dueDate: due,
      );
    }

    DateTime? due;
    if (result['due'] != null && result['due'] != 'null') {
      due = DateTime.tryParse(result['due'] as String);
    }
    final localRelativeDue = MemoTimeParser.parseDueDate(transcript);

    final priorityStr = (result['priority'] as String?) ?? 'medium';
    final priority = TaskPriority.values.firstWhere(
      (p) => p.name == priorityStr,
      orElse: () => TaskPriority.medium,
    );

    String? groupName;
    final rawGroup = result['group'];
    if (rawGroup != null &&
        rawGroup != 'null' &&
        rawGroup.toString().trim().isNotEmpty) {
      groupName = rawGroup.toString().trim();
    }

    var parsedDue =
        localRelativeDue ??
        due ??
        (forceTaskContext ? _parseAllDayDueFallback(transcript) : null);
    if (forceTaskContext &&
        parsedDue != null &&
        localRelativeDue == null &&
        !_hasSpecificTimeSignal(transcript)) {
      parsedDue = DateTime(parsedDue.year, parsedDue.month, parsedDue.day);
    }
    return ParsedMemo(
      title: _cleanMemoTitle(
        transcript: transcript,
        rawTitle: result['title'] as String?,
        dueDate: parsedDue,
        forceTaskContext: forceTaskContext,
      ),
      dueDate: parsedDue,
      priority: priority,
      groupName: groupName,
      notes: transcript,
    );
  }

  String _cleanMemoTitle({
    required String transcript,
    required String? rawTitle,
    required DateTime? dueDate,
    bool forceTaskContext = false,
  }) {
    final source = rawTitle?.trim().isNotEmpty == true
        ? rawTitle!.trim()
        : transcript.trim();
    final fallback = _stripMemoTriggerWords(source);
    var title = fallback;
    if (dueDate != null) {
      title = _stripMemoTimePhrases(title);
    }
    title = _stripMemoTriggerWords(title);
    if (forceTaskContext) {
      title = _stripTaskContextSpeechShell(title);
    }
    return title.isEmpty ? fallback : title;
  }

  String _stripMemoTriggerWords(String value) {
    var text = value
        .replaceAll(RegExp(r'[，,。；;！!？?]+'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    text = text.replaceFirst(RegExp(r'^(那个|呃|嗯|啊|哈|请|麻烦|帮我|给我)\s*'), '');
    text = text.replaceAll(
      RegExp(r'(提醒一下我|提醒我|帮我提醒|叫我|通知我|记得|待办|安排一下)\s*'),
      '',
    );
    return text.replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  String _stripTaskContextSpeechShell(String value) {
    var text = value
        .replaceAll(RegExp(r'[，,。；;！!？?]+'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    text = text.replaceFirst(RegExp(r'^(今天我|明天我|后天我|我们|俺|我)\s*'), '');
    text = text.replaceFirstMapped(RegExp(r'^(去过|去了|看了|吃了|买了|做了|到了)(?=\S)'), (
      m,
    ) {
      final matched = m.group(0) ?? '';
      if (matched == '去了') return '去';
      if (matched == '看了') return '看';
      if (matched == '吃了') return '吃';
      if (matched == '买了') return '买';
      if (matched == '做了') return '做';
      if (matched == '到了') return '到';
      return matched;
    });
    text = text.replaceFirst(RegExp(r'(了|啦|啊|呀|哈)$'), '');
    return text.replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  DateTime _parseAllDayDueFallback(String transcript) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final text = transcript.toLowerCase();
    if (transcript.contains('大后天')) {
      return today.add(const Duration(days: 3));
    }
    if (transcript.contains('后天')) {
      return today.add(const Duration(days: 2));
    }
    if (transcript.contains('明天') || transcript.contains('明日')) {
      return today.add(const Duration(days: 1));
    }
    if (transcript.contains('前天')) {
      return today.subtract(const Duration(days: 2));
    }
    if (transcript.contains('昨天') || transcript.contains('昨日')) {
      return today.subtract(const Duration(days: 1));
    }
    if (text.contains('day after tomorrow')) {
      return today.add(const Duration(days: 2));
    }
    if (text.contains('tomorrow')) return today.add(const Duration(days: 1));
    if (text.contains('day before yesterday')) {
      return today.subtract(const Duration(days: 2));
    }
    if (text.contains('yesterday')) {
      return today.subtract(const Duration(days: 1));
    }
    return today;
  }

  bool _hasSpecificTimeSignal(String transcript) {
    if (MemoTimeParser.parseDueDate(transcript) != null) return true;
    final text = transcript.toLowerCase();
    if (RegExp(r'\b\d{1,2}:\d{2}\b').hasMatch(text)) return true;
    if (RegExp(r'\b\d{1,2}\s*(am|pm)\b').hasMatch(text)) return true;
    return RegExp(
      r'([0-2]?\d|[一二两三四五六七八九十十一十二]+)\s*(点|:|：)',
    ).hasMatch(transcript);
  }

  String _stripMemoTimePhrases(String value) {
    var text = value;
    text = text.replaceAll(
      RegExp(
        r'(今天|明天|后天|大后天|今晚|明早|今天早上|今天上午|今天下午|今天晚上|明天早上|明天上午|明天下午|明天晚上)\s*',
      ),
      ' ',
    );
    text = text.replaceAll(
      RegExp(
        r'(凌晨|早上|上午|中午|下午|晚上)?\s*([0-2]?\d|[一二两三四五六七八九十十一十二]+)\s*(点|:|：)\s*([0-5]?\d|[一二三四五六七八九十]+)?\s*(分|分钟)?',
      ),
      ' ',
    );
    text = text.replaceAll(
      RegExp(r'(凌晨|早上|上午|中午|下午|晚上)\s*([0-2]?\d|[一二两三四五六七八九十十一十二]+)\s*'),
      ' ',
    );
    text = text.replaceAll(
      RegExp(
        r'(过|再过)?\s*(半|半个|[0-9一二两三四五六七八九十百]+个?)\s*(小时|钟头|分钟|分)\s*(后|以后|之后)?',
      ),
      ' ',
    );
    text = text.replaceAll(RegExp(r'一刻钟\s*(后|以后|之后)?'), ' ');
    return text
        .replaceAll(RegExp(r'[，,。；;！!？?]+'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  @override
  Future<ParsedExpense> parseExpense(
    String transcript, {
    String locale = 'zh',
  }) async {
    final prompt = _buildExpensePrompt(locale);
    final result = await _callLlm(prompt, transcript);
    if (result == null) {
      return DefaultLlmService.instance.parseExpense(
        transcript,
        locale: locale,
      );
    }

    double amount = 0;
    final amountRaw = result['amount'];
    if (amountRaw is num) {
      amount = amountRaw.toDouble();
    } else if (amountRaw is String) {
      amount = double.tryParse(amountRaw.replaceAll(',', '.')) ?? 0;
    }

    final currency =
        (result['currency'] as String?) ?? (locale == 'zh' ? 'CNY' : 'USD');
    final category = (result['category'] as String?) ?? 'other';

    DateTime? expenseDate;
    if (result['expenseDate'] != null) {
      expenseDate = DateTime.tryParse(result['expenseDate'] as String);
    }

    final isAsset = result['isAsset'] == true;

    return ParsedExpense(
      amount: amount,
      currency: currency,
      category: category,
      description: (result['description'] as String?) ?? '',
      expenseDate: expenseDate,
      isAsset: isAsset,
      assetName: result['assetName'] as String?,
      assetValue: result['assetValue'] != null
          ? (result['assetValue'] as num).toDouble()
          : null,
      notes: (result['notes'] as String?) ?? transcript,
    );
  }

  @override
  Future<VoiceIntentResult> classifyAndParse(
    String transcript, {
    List<UserGroupRef> groups = const [],
    String locale = 'zh',
    VoiceParseTarget target = VoiceParseTarget.auto,
  }) async {
    switch (target) {
      case VoiceParseTarget.memo:
        final memo = await _parseMemoForTaskContext(transcript, groups: groups);
        return VoiceIntentResult.memo(memo);
      case VoiceParseTarget.expense:
        final expense = await parseExpense(transcript, locale: locale);
        return VoiceIntentResult.expense(expense);
      case VoiceParseTarget.journal:
        final journal = await _parseJournal(transcript, locale: locale);
        return VoiceIntentResult.journal(journal);
      case VoiceParseTarget.auto:
        break;
    }

    if (_shouldForceMemoIntent(transcript)) {
      final memo = await parseMemo(transcript, groups: groups);
      return VoiceIntentResult.memo(memo);
    }

    // Step 1: Ask LLM to classify intent
    final intentPrompt = _buildIntentPrompt(locale);
    final intentResult = await _callLlm(intentPrompt, transcript);

    IntentType intent;
    if (intentResult != null) {
      final intentStr =
          (intentResult['intent'] as String?)?.toLowerCase() ?? '';
      if (intentStr == 'expense') {
        intent = IntentType.expense;
      } else if (intentStr == 'journal') {
        intent = IntentType.journal;
      } else {
        intent = IntentType.memo;
      }
    } else {
      // Fallback: keyword-based classification
      final lower = transcript.toLowerCase();
      final journalKeywords = [
        '日记',
        '日志',
        '感悟',
        '心情',
        '灵感',
        '随笔',
        '随想',
        '今天感觉',
        '记录一下',
        '写下来',
        '感想',
        '思考',
        '我去了',
        '我去',
        '去了',
        '看电影',
        '看了电影',
        'journal',
        'diary',
        'feel',
        'inspire',
        'thought',
      ];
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
      if (journalKeywords.any((kw) => lower.contains(kw))) {
        intent = IntentType.journal;
      } else if (expenseKeywords.any((kw) => lower.contains(kw))) {
        intent = IntentType.expense;
      } else {
        intent = IntentType.memo;
      }
    }

    // Step 2: Parse based on intent
    if (intent == IntentType.expense) {
      final expense = await parseExpense(transcript, locale: locale);
      return VoiceIntentResult.expense(expense);
    } else if (intent == IntentType.journal) {
      final parsed = await _parseJournal(transcript, locale: locale);
      return VoiceIntentResult.journal(parsed);
    } else {
      final memo = await parseMemo(transcript, groups: groups);
      return VoiceIntentResult.memo(memo);
    }
  }

  Future<ParsedJournal> _parseJournal(
    String transcript, {
    String locale = 'zh',
  }) async {
    final result = await _callLlm(_buildJournalPrompt(locale), transcript);
    if (result != null) {
      final content = (result['content'] as String?)?.trim();
      final rawDate = result['journalDate'];
      final parsedDate = rawDate is String ? DateTime.tryParse(rawDate) : null;
      if (parsedDate != null) {
        final fallbackContent = _cleanJournalContent(
          transcript,
          locale: locale,
        );
        final cleanContent = _chooseJournalContent(
          transcript: transcript,
          parsedContent: content,
          fallbackContent: fallbackContent,
        );
        return ParsedJournal(
          content: cleanContent,
          journalDate: DateTime(
            parsedDate.year,
            parsedDate.month,
            parsedDate.day,
          ),
        );
      }
    }

    return ParsedJournal(
      content: _cleanJournalContent(transcript, locale: locale),
      journalDate: _parseJournalDateFallback(transcript, locale: locale),
    );
  }

  String _cleanJournalContent(String transcript, {String locale = 'zh'}) {
    var text = transcript.trim();
    if (locale == 'zh' || RegExp(r'[\u4e00-\u9fff]').hasMatch(text)) {
      text = text.replaceFirst(
        RegExp(r'^(大前天|前天|昨天|昨日|今天|刚刚|现在)[，,。.\s]*'),
        '',
      );
      text = text.replaceFirst(RegExp(r'^(我)(去|去了|看了|做了|吃了|买了|到了|在)'), r'$2');
      text = text.replaceFirst(RegExp(r'^(去了|去)(?=\S)'), '');
      text = text.trim();
      return text.isEmpty ? transcript.trim() : text;
    }

    text = text.replaceFirst(
      RegExp(
        r'^(the day before yesterday|yesterday|today|now|anteayer|ayer|hoy)[,.\s]+',
        caseSensitive: false,
      ),
      '',
    );
    return text.trim().isEmpty ? transcript.trim() : text.trim();
  }

  String _chooseJournalContent({
    required String transcript,
    required String? parsedContent,
    required String fallbackContent,
  }) {
    final parsed = parsedContent?.trim();
    if (parsed == null || parsed.isEmpty) return fallbackContent;
    final original = transcript.trim();

    if (parsed.length > original.length + 2) return fallbackContent;

    final suspiciousAdditions = [
      '感觉',
      '心情',
      '开心',
      '很有意义',
      '难忘',
      '不错',
      '挺好',
      'happy',
      'felt',
      'meaningful',
    ];
    final lowerParsed = parsed.toLowerCase();
    final lowerOriginal = original.toLowerCase();
    final addedSuspicious = suspiciousAdditions.any(
      (word) =>
          lowerParsed.contains(word.toLowerCase()) &&
          !lowerOriginal.contains(word.toLowerCase()),
    );
    if (addedSuspicious) return fallbackContent;

    return parsed;
  }

  DateTime _parseJournalDateFallback(
    String transcript, {
    String locale = 'zh',
  }) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final text = transcript.toLowerCase();

    if (locale == 'zh' || RegExp(r'[\u4e00-\u9fff]').hasMatch(transcript)) {
      if (transcript.contains('大前天')) {
        return today.subtract(const Duration(days: 3));
      }
      if (transcript.contains('前天')) {
        return today.subtract(const Duration(days: 2));
      }
      if (transcript.contains('昨天') || transcript.contains('昨日')) {
        return today.subtract(const Duration(days: 1));
      }
      return today;
    }

    if (text.contains('day before yesterday')) {
      return today.subtract(const Duration(days: 2));
    }
    if (text.contains('yesterday')) {
      return today.subtract(const Duration(days: 1));
    }
    if (text.contains('anteayer')) {
      return today.subtract(const Duration(days: 2));
    }
    if (text.contains('ayer')) {
      return today.subtract(const Duration(days: 1));
    }
    if (transcript.contains('一昨日')) {
      return today.subtract(const Duration(days: 2));
    }
    if (transcript.contains('昨日')) {
      return today.subtract(const Duration(days: 1));
    }
    return today;
  }
}
