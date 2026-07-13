// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Chinese (`zh`).
class AppLocalizationsZh extends AppLocalizations {
  AppLocalizationsZh([String locale = 'zh']) : super(locale);

  @override
  String get appTitle => 'ChatBill';

  @override
  String get navToday => '待办';

  @override
  String get navStats => '记账';

  @override
  String get navGroups => '群组';

  @override
  String get navJournal => '记事';

  @override
  String get navActivity => '动态';

  @override
  String get navProfile => '我的';

  @override
  String get today => '今天';

  @override
  String get tomorrow => '明天';

  @override
  String get yesterday => '昨天';

  @override
  String get all => '全部';

  @override
  String get delete => '删除';

  @override
  String noTasksFor(Object date) {
    return '$date 暂无待办';
  }

  @override
  String doneProgress(Object done, Object total) {
    return '已完成 $done/$total';
  }

  @override
  String get onlyCreatorCanDelete => '只有任务创建者可以删除群组任务。';

  @override
  String get newTask => '新待办';

  @override
  String get you => '你';

  @override
  String get goToToday => '今天';

  @override
  String get scheduleCompactMode => '紧凑';

  @override
  String get scheduleFullDayMode => '全天';

  @override
  String get activity => '动态';

  @override
  String get markAllRead => '全部已读';

  @override
  String get noActivityYet => '暂无动态';

  @override
  String get sectionNew => '未读';

  @override
  String get sectionEarlier => '更早';

  @override
  String get justNow => '刚刚';

  @override
  String minAgo(Object count) {
    return '$count 分钟前';
  }

  @override
  String hoursAgo(Object count) {
    return '$count 小时前';
  }

  @override
  String daysAgo(Object count) {
    return '$count 天前';
  }

  @override
  String get overdue => '已逾期';

  @override
  String get taskReminders => '待办提醒';

  @override
  String get taskRemindersDesc => '在待办到期前收到通知，仅适用于设置了时间的待办。';

  @override
  String get exactAlarmPermission => '需要精确闹钟权限，点击前往系统设置授权。';

  @override
  String get remindMe => '提前提醒';

  @override
  String minBefore(Object count) {
    return '提前 $count 分钟';
  }

  @override
  String hoursBefore(Object count) {
    return '提前 $count 小时';
  }

  @override
  String get xiaomiExtraTitle => '小米 / 澎湃系统 · 额外设置';

  @override
  String get xiaomiExtraDesc => '小米设备需手动开启以下权限，否则后台通知会被系统拦截：';

  @override
  String get xiaomiAutostart => '① 开启自启动';

  @override
  String get xiaomiAutostartSub => '设置 → 应用 → 管理应用 → AirMemo → 自启动';

  @override
  String get xiaomiBattery => '② 无限制省电策略';

  @override
  String get xiaomiBatterySub => '设置 → 应用 → 管理应用 → AirMemo → 省电策略 → 无限制';

  @override
  String get xiaomiNotification => '③ 后台弹出通知';

  @override
  String get xiaomiNotificationSub => '设置 → 通知 → 选择 AirMemo → 开启所有通知';

  @override
  String get profile => '我的';

  @override
  String get notSignedIn => '未登录';

  @override
  String get signInToCustomize => '登录后可自定义个人资料';

  @override
  String userId(Object id) {
    return 'ID: $id';
  }

  @override
  String get lockScreenWidget => '锁屏小组件';

  @override
  String get showOnLockScreen => '在锁屏显示';

  @override
  String get showOnLockScreenSub => '在锁屏上显示今日待办';

  @override
  String get showGroupTasks => '显示群组任务';

  @override
  String get showGroupTasksSub => '包含他人分配的任务';

  @override
  String get maxTasksShown => '最多显示条数';

  @override
  String get lockScreen => '锁屏通知';

  @override
  String get lockScreenNotif => '锁屏显示待办';

  @override
  String get lockScreenNotifSub => '以常驻通知形式显示今日待办';

  @override
  String get notifications => '通知';

  @override
  String get pushNotifications => '推送通知';

  @override
  String get groupTaskAlerts => '群组任务提醒';

  @override
  String get doNotDisturb => '勿扰模式';

  @override
  String get account => '账号';

  @override
  String get signInWithEmail => '邮箱登录';

  @override
  String get signInWithGoogle => '使用 Google 登录';

  @override
  String get signUpWithGoogle => '使用 Google 注册';

  @override
  String get signInWithApple => '使用 Apple 登录';

  @override
  String get signUpWithApple => '使用 Apple 注册';

  @override
  String get signOut => '退出登录';

  @override
  String get appVersion => 'ChatBill v1.0.0';

  @override
  String get editUsername => '修改昵称';

  @override
  String get newUsername => '新昵称';

  @override
  String get cancel => '取消';

  @override
  String get save => '保存';

  @override
  String get saveChanges => '保存修改';

  @override
  String get avatarColor => '头像颜色';

  @override
  String get createAccount => '注册账号';

  @override
  String get signIn => '登录';

  @override
  String get username => '用户名';

  @override
  String get email => '邮箱';

  @override
  String get password => '密码';

  @override
  String get register => '注册';

  @override
  String get alreadyHaveAccount => '已有账号？';

  @override
  String get createNewAccount => '创建新账号';

  @override
  String taskCount(Object count) {
    return '$count 条任务';
  }

  @override
  String tasksCount(Object count) {
    return '$count 条任务';
  }

  @override
  String get language => '语言';

  @override
  String get languageEnglish => 'English';

  @override
  String get languageChinese => '中文';

  @override
  String get languageSpanish => 'Español';

  @override
  String get languageJapanese => '日本語';

  @override
  String get welcomeBack => '欢迎回来';

  @override
  String get joinSubtitle => '使用邮箱加入 OneSay';

  @override
  String get signInSubtitle => '使用邮箱登录';

  @override
  String get emailCodeLogin => '邮箱验证码登录';

  @override
  String get emailPasswordLogin => '邮箱密码登录';

  @override
  String get loginWithCode => '验证码登录';

  @override
  String get loginWithPassword => '密码登录';

  @override
  String get verificationCode => '验证码';

  @override
  String get sendVerificationCode => '发送验证码';

  @override
  String get resendVerificationCode => '重新发送';

  @override
  String get forgotPassword => '忘记密码？';

  @override
  String get resetPassword => '重置密码';

  @override
  String get resetPasswordSubtitle => '通过邮箱验证码设置新密码';

  @override
  String get newPassword => '新密码';

  @override
  String get confirmPassword => '确认密码';

  @override
  String get passwordsDoNotMatch => '两次输入的密码不一致';

  @override
  String get enterVerificationCode => '请输入验证码';

  @override
  String get verificationCodeSent => '验证码已发送，请查看邮箱';

  @override
  String verificationCodeSentDebug(Object code) {
    return '验证码已生成：$code';
  }

  @override
  String get emailVerificationUnavailable => '邮箱验证暂时不可用，请稍后再试';

  @override
  String get backToSignIn => '返回登录';

  @override
  String get inviteCode => '邀请码';

  @override
  String get fillAllFields => '请填写所有字段';

  @override
  String get enterUsername => '请输入用户名';

  @override
  String get invalidInviteCode => '邀请码无效';

  @override
  String get alreadyHaveAccountSignIn => '已有账号？去登录';

  @override
  String get noAccountSignUp => '没有账号？去注册';

  @override
  String get skipForNow => '暂时跳过';

  @override
  String get groups => '群组';

  @override
  String get loginRequired => '需要登录';

  @override
  String get loginRequiredBody => '登录后才能创建或加入群组。';

  @override
  String get later => '稍后';

  @override
  String get createNewGroup => '创建新群组';

  @override
  String get inviteFriends => '邀请朋友或队友一起协作';

  @override
  String membersTasks(Object members, Object tasks) {
    return '$members 人 · $tasks 条任务';
  }

  @override
  String completedCount(Object done, Object total) {
    return '已完成 $done/$total';
  }

  @override
  String doneCount(Object done, Object total) {
    return '$done/$total 已完成';
  }

  @override
  String joinCodeCopied(Object code) {
    return '已复制加入码：$code';
  }

  @override
  String codeLabel(Object code) {
    return '加入码：$code';
  }

  @override
  String get share => '分享';

  @override
  String get leave => '退出';

  @override
  String get membersCanCreate => '成员可创建任务';

  @override
  String get tabTasks => '任务';

  @override
  String get tabGroupChat => '群聊';

  @override
  String get noGroupTasks => '该群组暂无任务。';

  @override
  String get groupTasksFilterAll => '全部';

  @override
  String get groupTasksFilterToday => '今天';

  @override
  String get groupTasksFilterPending => '待完成';

  @override
  String get groupTasksFilterDone => '已完成';

  @override
  String get messageGroupHint => '发送群消息...';

  @override
  String get leaveGroupTitle => '退出群组？';

  @override
  String leaveGroupBody(Object name) {
    return '确定退出「$name」？可使用加入码重新加入。';
  }

  @override
  String get newGroup => '新建群组';

  @override
  String get groupNameHint => '群组名称...';

  @override
  String get passwordOptional => '密码（可选）';

  @override
  String get maxMembers => '人数上限：';

  @override
  String get color => '颜色';

  @override
  String get createGroup => '创建群组';

  @override
  String get joinGroup => '加入群组';

  @override
  String get enterJoinCode => '输入加入码...';

  @override
  String get passwordIfRequired => '密码（如需要）';

  @override
  String get me => '我';

  @override
  String get user => '用户';

  @override
  String get unknown => '未知';

  @override
  String get recognizing => '识别中...';

  @override
  String get listening => '聆听中...';

  @override
  String get whatToDo => '你需要做什么？';

  @override
  String get addDateTime => '添加日期和时间';

  @override
  String todayAt(Object time) {
    return '今天 $time';
  }

  @override
  String tomorrowAt(Object time) {
    return '明天 $time';
  }

  @override
  String dateAt(Object date, Object time) {
    return '$date $time';
  }

  @override
  String get groupSection => '群组';

  @override
  String get prioritySection => '优先级';

  @override
  String get personal => '个人';

  @override
  String get priorityHigh => '高';

  @override
  String get priorityMedium => '中';

  @override
  String get priorityLow => '低';

  @override
  String get addReminder => '添加待办';

  @override
  String get am => '上午';

  @override
  String get pm => '下午';

  @override
  String get aiDraftedMemo => 'AI 已为你整理备忘';

  @override
  String get title => '标题';

  @override
  String get noDueTime => '无截止时间';

  @override
  String priorityLabel(Object name) {
    return '优先级：$name';
  }

  @override
  String get noGroup => '无群组';

  @override
  String groupLabel(Object name) {
    return '群组：$name';
  }

  @override
  String get discard => '放弃';

  @override
  String get saveNow => '立即保存';

  @override
  String autoSaved(Object title) {
    return '已自动保存：$title';
  }

  @override
  String memoSaved(Object title) {
    return '备忘已保存：$title';
  }

  @override
  String get noComments => '暂无评论\n来发表第一条吧！';

  @override
  String get addComment => '添加评论...';

  @override
  String fromAssignee(Object name) {
    return '来自 $name';
  }

  @override
  String get releaseToCancel => '松手取消';

  @override
  String get slideUpToCancel => '上滑取消';

  @override
  String recordingEndsIn(Object seconds) {
    return '录音将在 $seconds 秒后结束';
  }

  @override
  String get tapToDismiss => '点击关闭';

  @override
  String get analyzing => '分析中…';

  @override
  String get keepHolding => '继续按住说话…';

  @override
  String get noSpeechDetected => '未检测到语音\n点击关闭';

  @override
  String get recognitionFailed => '识别失败\n点击关闭';

  @override
  String get voiceNoNetwork => '没有网络连接，请连接网络';

  @override
  String get weekMon => '一';

  @override
  String get weekTue => '二';

  @override
  String get weekWed => '三';

  @override
  String get weekThu => '四';

  @override
  String get weekFri => '五';

  @override
  String get weekSat => '六';

  @override
  String get weekSun => '日';

  @override
  String get notifVoiceMemo => '语音备忘';

  @override
  String get notifVoiceMemoDesc => '语音备忘自动保存通知';

  @override
  String get notifActivity => '动态';

  @override
  String get notifActivityDesc => '任务更新与提醒';

  @override
  String get notifReminders => '待办提醒';

  @override
  String get notifRemindersDesc => '即将到期的待办提醒';

  @override
  String get memoAutoSaved => '备忘已自动保存';

  @override
  String taskDueIn(Object label) {
    return '⏰ 还有 $label 到期';
  }

  @override
  String reminderAheadHours(Object count) {
    return '$count小时';
  }

  @override
  String reminderAheadMinutes(Object count) {
    return '$count分钟';
  }

  @override
  String activityCreated(Object actor, Object title) {
    return '$actor 创建了「$title」';
  }

  @override
  String activityCompleted(Object actor, Object title) {
    return '$actor 完成了「$title」';
  }

  @override
  String activityReopened(Object actor, Object title) {
    return '$actor 重新打开了「$title」';
  }

  @override
  String activityJoinedGroup(Object actor, Object name) {
    return '$actor 加入了「$name」';
  }

  @override
  String activityLeftGroup(Object actor, Object name) {
    return '$actor 退出了「$name」';
  }

  @override
  String activityCreatedGroup(Object actor, Object name) {
    return '$actor 创建了群组「$name」';
  }

  @override
  String activityVoiceAuto(Object actor, Object title) {
    return '$actor 自动保存了语音备忘：「$title」';
  }

  @override
  String activityVoiceSaved(Object actor, Object title) {
    return '$actor 保存了语音备忘：「$title」';
  }

  @override
  String get groupNotFound => '未找到群组，请检查加入码。';

  @override
  String get groupRequiresPassword => '该群组需要密码。';

  @override
  String get incorrectPassword => '密码错误。';

  @override
  String groupFull(Object max) {
    return '群组已满（最多 $max 人）。';
  }

  @override
  String get emailAlreadyRegistered => '该邮箱已注册';

  @override
  String get accountNotFound => '账号不存在';

  @override
  String get incorrectLoginPassword => '密码错误';

  @override
  String get googleOnlyAccount => '这个账号使用 Google 登录，请点击 Google 登录继续。';

  @override
  String get googleSignInCancelled => 'Google 登录已取消或失败';

  @override
  String get appleOnlyAccount => '这个账号使用 Apple 登录，请点击 Apple 登录继续。';

  @override
  String get appleSignInCancelled => 'Apple 登录已取消或失败';

  @override
  String get guideSkip => '跳过';

  @override
  String get guideNext => '下一步';

  @override
  String get guideStart => '开始体验';

  @override
  String get guideStep0Title => '待办导航';

  @override
  String get guideStep0Desc => '这里进入【待办】。查看今天和选中日期的任务，切换列表或日程视图，管理提醒、优先级和全天事项。';

  @override
  String get guideStep1Title => '习惯导航';

  @override
  String get guideStep1Desc =>
      '这里进入【习惯】。切换「习惯/统计」两个分段：习惯页按时段打卡、记录每日坚持；统计页查看热力图、连续天数与完成率。';

  @override
  String get guideStep2Title => '记事导航';

  @override
  String get guideStep2Desc => '这里进入【记事】。记录文字、图片、录音和心情，按日期回看生活片段。';

  @override
  String get guideStep3Title => '我的导航';

  @override
  String get guideStep3Desc => '这里进入【我的】。管理个人资料、会员、主题、语言和新手引导等设置。';

  @override
  String get guideStep4Title => '语音按钮';

  @override
  String get guideStep4Desc =>
      '长按底部麦克风说话。AI 会判断你的意图，自动识别是待办还是记事，并尽量整理成对应内容；松手创建，移出可取消。';

  @override
  String get guideStep5Title => '拖拽加号添加';

  @override
  String get guideStep5Desc =>
      '这个加号可以拖到屏幕左右边缘。点一下会根据当前页面添加内容：待办里加任务，习惯里添加新习惯，记事里写手动记录。';

  @override
  String get speakTooShort => '长按输入语音';

  @override
  String get networkWeakManual => '网络较弱，已为您开启手动创建模式';

  @override
  String get tapAnywhereComplete => '轻点任意空白处完成智能整理';

  @override
  String get chooseLangAndTheme => '选择语言与最喜爱的配色';

  @override
  String get selectLanguage => '选择语言';

  @override
  String get chooseThemeColor => '挑选配色';

  @override
  String get appearanceTitle => '外观';

  @override
  String get themeColorLabel => '主题配色';

  @override
  String get backgroundStyleLabel => '背景风格';

  @override
  String get backgroundDefault => '默认';

  @override
  String get backgroundPurple => '极光紫';

  @override
  String get backgroundMint => '晨曦绿';

  @override
  String get backgroundOrange => '日落橙';

  @override
  String get backgroundGrey => '北欧灰';

  @override
  String get themeClassic => '红棕';

  @override
  String get themeBlue => '经典蓝';

  @override
  String get themeObsidian => '曜石黑';

  @override
  String get themeSakura => '樱花粉';

  @override
  String get lockScreenLiveActivity => '锁屏实时活动';

  @override
  String get lockScreenDisplay => '锁屏显示';

  @override
  String get lockPrivacyShowTitles => '显示标题';

  @override
  String get lockPrivacyShowTitlesSub => '展示前三条待办';

  @override
  String get lockPrivacyCountOnly => '仅显示数量';

  @override
  String get lockPrivacyCountOnlySub => '隐藏具体待办内容';

  @override
  String get lockPrivacyOff => '关闭';

  @override
  String get lockPrivacyOffSub => '不展示锁屏实时活动';

  @override
  String get helpTutorial => '使用帮助';

  @override
  String get showTutorialGuide => '查看新手使用引导';

  @override
  String get welcomeSubtitle => '多端协同 · 极速 AI 语音日程管家';

  @override
  String get nextStep => '下一步';

  @override
  String get back => '返回';

  @override
  String get skipAndStart => '跳过登录，直接体验';

  @override
  String get signInOrSignUp => '注册 / 登录 账号';

  @override
  String get subscription => '订阅';

  @override
  String get paywallQuotaTitle => '本月免费额度已用完';

  @override
  String get paywallUpgradeBody => '升级后可无限使用语音记录与 AI 功能';

  @override
  String paywallQuotaBody(Object limit) {
    return '免费用户每月 $limit 条语音记录\n订阅解锁无限语音记录';
  }

  @override
  String get subscriptionActivated => '订阅成功！';

  @override
  String get purchaseFailedRetry => '订阅失败，请稍后重试';

  @override
  String get appleSubscriptionBoundToOtherAccount =>
      '当前 Apple ID 的订阅已绑定其他 OneSay 账号。请切回原账号恢复，或使用另一个 Apple ID 为当前账号购买。';

  @override
  String get appleSubscriptionExpired => '当前 Apple 订阅已过期，请重新购买。';

  @override
  String get appleSubscriptionCannotVerify => '无法验证 Apple 订阅，请稍后再试。';

  @override
  String get purchaseRestored => '已恢复订阅';

  @override
  String get restoreNotFound => '未找到可恢复的有效订阅';

  @override
  String get purchaseCancelled => '购买未完成。若已订阅，请使用恢复购买，或在系统设置中查看订阅状态。';

  @override
  String get purchaseCancelledAlreadySubscribed =>
      '当前 Apple ID 已有有效订阅，无需重复购买。可使用恢复购买同步会员状态。';

  @override
  String get restorePurchases => '恢复购买';

  @override
  String get rebindDialogTitle => '把会员转移到当前账号？';

  @override
  String rebindDialogBody(String accountHint) {
    return '这份 Apple 会员当前绑在账号 $accountHint。是否把会员转移到当前账号？转移后原账号将不再享有会员。';
  }

  @override
  String get rebindConfirm => '转移并继续';

  @override
  String get rebindSuccess => '会员已转移到当前账号';

  @override
  String get rebindFailed => '转移失败，请重新尝试购买';

  @override
  String get yearlyPlan => '年度订阅';

  @override
  String get monthlyPlan => '月度订阅';

  @override
  String get bestValue => '推荐';

  @override
  String get yearlyBillingNote => '按年自动续费';

  @override
  String get billedMonthly => '每月自动续费';

  @override
  String get memberFree => '免费版';

  @override
  String get memberPremium => 'Premium 会员';

  @override
  String get memberPremiumActive => 'Premium 会员';

  @override
  String memberFreeDesc(Object limit) {
    return '免费版：每月 $limit 条语音记录';
  }

  @override
  String get memberPremiumDesc => '无限语音记录';

  @override
  String remainingQuota(Object total, Object used) {
    return '本月已使用 $used/$total 条语音记录';
  }

  @override
  String get voiceLoginRequired => '请登录后使用';

  @override
  String memberLoginPrompt(Object limit) {
    return '登录后可享受 $limit 条免费语音记录';
  }

  @override
  String get manageSubscription => '管理订阅';

  @override
  String get requestRefund => '申请退款';

  @override
  String get upgradeToPremium => '升级为 Premium';

  @override
  String subscriptionExpiry(Object date) {
    return '有效期至 $date';
  }

  @override
  String get expenseTitle => '记账';

  @override
  String get expenseMonthExpense => '本月支出';

  @override
  String get expenseMonthIncome => '本月收入';

  @override
  String get expenseDayExpense => '当天支出';

  @override
  String get expenseDayIncome => '当天收入';

  @override
  String get expenseNoRecordsDay => '这天暂无记录';

  @override
  String get expenseNoRecordsMonth => '本月暂无记录';

  @override
  String get expenseAddRecord => '添加记账';

  @override
  String get expenseEditRecord => '编辑记账';

  @override
  String get expenseRecordSaved => '记账已保存';

  @override
  String get expenseRecordUpdated => '记账已更新';

  @override
  String get expenseTypeExpense => '支出';

  @override
  String get expenseTypeIncome => '收入';

  @override
  String get expenseAmount => '金额';

  @override
  String get expenseDescription => '描述';

  @override
  String get expenseDescriptionHint => '例如：午餐、打车费、工资';

  @override
  String get expenseNotes => '备注';

  @override
  String get expenseNotesHint => '补充说明，可不填';

  @override
  String get expenseCategory => '分类';

  @override
  String get expenseDate => '日期';

  @override
  String get expenseSaveRecord => '保存记账';

  @override
  String get expenseSaveChanges => '保存修改';

  @override
  String get expenseSelectCategory => '选择分类';

  @override
  String expenseRecordsCount(Object count) {
    return '$count 条记录';
  }

  @override
  String get expenseInvalidAmount => '请输入有效金额';

  @override
  String get expenseConfirmExpenseTitle => '支出已记录';

  @override
  String get expenseConfirmIncomeTitle => '收入已记录';

  @override
  String get expenseTapEditAmount => '点击修改金额';

  @override
  String get expenseNoDescription => '无描述';

  @override
  String get expenseEditAmount => '修改金额';

  @override
  String get expenseAutoSaved => '已自动保存';

  @override
  String get expenseCategoryFood => '餐饮';

  @override
  String get expenseCategoryTransport => '交通';

  @override
  String get expenseCategoryShopping => '购物';

  @override
  String get expenseCategoryHousing => '住房';

  @override
  String get expenseCategoryEntertainment => '娱乐';

  @override
  String get expenseCategoryHealth => '医疗';

  @override
  String get expenseCategoryEducation => '教育';

  @override
  String get expenseCategoryTravel => '旅行';

  @override
  String get expenseCategoryUtilities => '水电';

  @override
  String get expenseCategorySalary => '工资';

  @override
  String get expenseCategoryInvestment => '投资';

  @override
  String get expenseCategoryOther => '其他';

  @override
  String get journalTab => '全部';

  @override
  String get activityTab => '日期';

  @override
  String get journalEmpty => '暂无记事';

  @override
  String get journalHint => '长按麦克风语音记录';

  @override
  String get journalTitle => '每日记事';

  @override
  String get journalEditTitle => '编辑记事';

  @override
  String get journalSaveButton => '保存记事';

  @override
  String get moodPickerTitle => '今天的心情';

  @override
  String get moodHappy => '开心';

  @override
  String get moodExcited => '兴奋';

  @override
  String get moodGrateful => '感恩';

  @override
  String get moodCalm => '平静';

  @override
  String get moodMeh => '一般';

  @override
  String get moodTired => '疲惫';

  @override
  String get moodAnxious => '焦虑';

  @override
  String get moodSad => '难过';

  @override
  String get addMood => '添加心情';

  @override
  String get journalDetailTitle => '记事详情';

  @override
  String get detailTabText => '正文与照片';

  @override
  String get detailTabAudio => '语音';

  @override
  String get detailTabMood => '心情';

  @override
  String get writeSomething => '写点什么...';

  @override
  String get cameraLabel => '拍照';

  @override
  String get selectPhoto => '选择照片';

  @override
  String get stopRecording => '停止录音';

  @override
  String get addRecording => '添加录音';

  @override
  String get noAudioYet => '还没有录音';

  @override
  String get noPhotoYet => '还没有照片';

  @override
  String get saveContentBtn => '保存正文';

  @override
  String get savingContent => '保存中';

  @override
  String get contentNotEmpty => '正文不能为空';

  @override
  String get contentSaved => '正文已保存';

  @override
  String get moodUpdated => '心情已更新';

  @override
  String get saveFailedWith => '保存失败';

  @override
  String get photoLabel => '照片';

  @override
  String get recordingLabel => '录音';

  @override
  String get photoAdded => '照片已添加';

  @override
  String get photoAddFailed => '照片添加失败，请稍后重试';

  @override
  String get photoDeleted => '照片已删除';

  @override
  String get recordingAdded => '录音已添加';

  @override
  String get recordingDeleted => '录音已删除';

  @override
  String get recordStartFailed => '录音启动失败，请稍后重试';

  @override
  String get recordingSaveFailed => '录音保存失败，请稍后重试';

  @override
  String get micPermissionRequired => '需要麦克风权限才能添加录音';

  @override
  String get imageSavedToPhotos => '图片已保存到相册';

  @override
  String get savePhotoFailed => '保存失败';

  @override
  String get playFailedWith => '播放失败';

  @override
  String get imageViewerLabel => '查看图片';

  @override
  String get voiceInputSemantic => '语音输入';

  @override
  String get searchHint => '搜索';

  @override
  String get filterSearch => '搜索';

  @override
  String get filterContentTitle => '内容筛选';

  @override
  String get filterByMood => '按情绪筛选';

  @override
  String get filterByImage => '按图片筛选';

  @override
  String get filterByAudio => '按录音筛选';

  @override
  String get filterByFavorite => '收藏';

  @override
  String get editAction => '编辑';

  @override
  String get favoriteAction => '收藏';

  @override
  String get unfavoriteAction => '取消收藏';

  @override
  String get favoriteAdded => '已收藏';

  @override
  String get favoriteRemoved => '已取消收藏';

  @override
  String get noteRecordSaveFailedRetry => '保存失败，请稍后重试';

  @override
  String get voiceProcessingFinal => '正在整理最终识别结果...';

  @override
  String get voiceCancelHint => '松开立刻取消本次记录';

  @override
  String get voiceListeningHint => '正在听，松开后自动识别';

  @override
  String get voiceError => '识别失败';

  @override
  String get voiceCancelled => '松开取消';

  @override
  String get voiceHearing => '正在听';

  @override
  String get voiceMoveBack => '向上移回可继续';

  @override
  String voiceRemainingSec(Object sec) {
    return '剩余 $sec 秒';
  }

  @override
  String get voiceReleaseHint => '松开即可生成内容';

  @override
  String get filterLabel => '筛选';

  @override
  String get notesLabel => '记事';

  @override
  String get journalLabel => '日记';

  @override
  String get activityLabel => '动态';

  @override
  String get todayLabel => '今天';

  @override
  String get yesterdayLabel => '昨天';

  @override
  String journalCount(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 条',
      one: '1 条',
    );
    return '$_temp0';
  }

  @override
  String imageCountLabel(Object count) {
    return '$count 张';
  }

  @override
  String audioCountLabel(Object count) {
    return '$count 段录音';
  }

  @override
  String get monthJanuary => '一月';

  @override
  String get monthFebruary => '二月';

  @override
  String get monthMarch => '三月';

  @override
  String get monthApril => '四月';

  @override
  String get monthMay => '五月';

  @override
  String get monthJune => '六月';

  @override
  String get monthJuly => '七月';

  @override
  String get monthAugust => '八月';

  @override
  String get monthSeptember => '九月';

  @override
  String get monthOctober => '十月';

  @override
  String get monthNovember => '十一月';

  @override
  String get monthDecember => '十二月';

  @override
  String yearMonthFormat(Object month, Object year) {
    return '$year年 $month';
  }

  @override
  String get noNotesToday => '今天暂无记事';

  @override
  String noNotesForDate(Object date) {
    return '$date 暂无记事';
  }

  @override
  String get noNotesRecorded => '这天还没有留下记录';

  @override
  String monthDayFormat(Object day, Object month) {
    return '$month月$day日';
  }

  @override
  String yearMonthDayFormat(Object day, Object month, Object year) {
    return '$year年$month月$day日';
  }

  @override
  String get nothingScheduledToday => '今天没有安排';

  @override
  String get nothingScheduledDay => '这天没有安排';

  @override
  String get freeTimeHint => '放松一下吧 ✨';

  @override
  String get dueToday => '今天到期';

  @override
  String get calendarLabel => '日历';

  @override
  String heatmapExpense(Object month) {
    return '支出热力 · $month';
  }

  @override
  String get heatmapLow => '少';

  @override
  String get heatmapHigh => '多';

  @override
  String dayExpenseFormat(Object day) {
    return '$day日 支出';
  }

  @override
  String dayExpenseTodayFormat(Object day) {
    return '今天 · $day日 支出';
  }

  @override
  String transactionCount(Object cats, Object count) {
    return '$count 笔$cats';
  }

  @override
  String get categoryShareTitle => '分类占比';

  @override
  String get noExpenseThisMonth => '本月暂无支出';

  @override
  String get noIncomeThisMonth => '本月暂无收入';

  @override
  String totalCategories(Object count) {
    return '共 $count 类';
  }

  @override
  String get collapseLabel => '收起';

  @override
  String expandAllCategories(Object count) {
    return '展开全部 $count 类';
  }

  @override
  String get expenseLabel => '支出';

  @override
  String get incomeLabel => '收入';

  @override
  String incomeTotalFormat(Object amount) {
    return ' · 收入 ¥$amount';
  }

  @override
  String expenseTotalFormat(Object amount, Object income) {
    return '支出 ¥$amount$income';
  }

  @override
  String get polishChip => 'AI 美化';

  @override
  String get polishPolishing => '美化中…';

  @override
  String get polishPickerTitle => '选择美化力度';

  @override
  String get polishLightTitle => '轻度整理';

  @override
  String get polishLightDesc => '去除语气词与口癖，修正错字，保留原话';

  @override
  String get polishDeepTitle => '深度改写';

  @override
  String get polishDeepDesc => '重排逻辑、合并句子，更流畅书面语';

  @override
  String get polishDone => '已美化';

  @override
  String get polishFailed => '美化失败，请重试';

  @override
  String get polishEmpty => '请先输入内容再美化';

  @override
  String get polishUndo => '撤销美化';
}
