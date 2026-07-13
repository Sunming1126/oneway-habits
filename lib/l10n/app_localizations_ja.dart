// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Japanese (`ja`).
class AppLocalizationsJa extends AppLocalizations {
  AppLocalizationsJa([String locale = 'ja']) : super(locale);

  @override
  String get appTitle => 'ChatBill';

  @override
  String get navToday => 'タスク';

  @override
  String get navStats => '記帳';

  @override
  String get navGroups => 'グループ';

  @override
  String get navJournal => 'ノート';

  @override
  String get navActivity => 'アクティビティ';

  @override
  String get navProfile => 'マイページ';

  @override
  String get today => '今日';

  @override
  String get tomorrow => '明日';

  @override
  String get yesterday => '昨日';

  @override
  String get all => 'すべて';

  @override
  String get delete => '削除';

  @override
  String noTasksFor(Object date) {
    return '$date のタスクはありません';
  }

  @override
  String doneProgress(Object done, Object total) {
    return '$done/$total 完了';
  }

  @override
  String get onlyCreatorCanDelete => 'タスクの作成者のみがグループタスクを削除できます。';

  @override
  String get newTask => '新しいタスク';

  @override
  String get you => 'あなた';

  @override
  String get goToToday => '今日へ';

  @override
  String get scheduleCompactMode => 'コンパクト';

  @override
  String get scheduleFullDayMode => '終日';

  @override
  String get activity => 'アクティビティ';

  @override
  String get markAllRead => 'すべて既読にする';

  @override
  String get noActivityYet => 'アクティビティはありません';

  @override
  String get sectionNew => '新規';

  @override
  String get sectionEarlier => '過去';

  @override
  String get justNow => 'たった今';

  @override
  String minAgo(Object count) {
    return '$count分前';
  }

  @override
  String hoursAgo(Object count) {
    return '$count時間前';
  }

  @override
  String daysAgo(Object count) {
    return '$count日前';
  }

  @override
  String get overdue => '期限切れ';

  @override
  String get taskReminders => 'タスクリマインダー';

  @override
  String get taskRemindersDesc => 'タスクの期限前に通知を受け取ります。設定時間があるタスクのみ有効。';

  @override
  String get exactAlarmPermission => '正確なアラーム権限が必要です。設定で許可してください。';

  @override
  String get remindMe => '通知設定';

  @override
  String minBefore(Object count) {
    return '$count分前';
  }

  @override
  String hoursBefore(Object count) {
    return '$count時間前';
  }

  @override
  String get xiaomiExtraTitle => 'Xiaomi / HyperOS · 追加設定';

  @override
  String get xiaomiExtraDesc =>
      'Xiaomi製デバイスでは、バックグラウンドでの通知がブロックされないように以下の権限を許可してください：';

  @override
  String get xiaomiAutostart => '① 自動起動を有効にする';

  @override
  String get xiaomiAutostartSub => '設定 → アプリ → アプリを管理 → AirMemo → 自動起動';

  @override
  String get xiaomiBattery => '② バッテリー制限なし';

  @override
  String get xiaomiBatterySub => '設定 → アプリ → アプリを管理 → AirMemo → 省電力設定 → 制限なし';

  @override
  String get xiaomiNotification => '③ バックグラウンド通知';

  @override
  String get xiaomiNotificationSub => '設定 → 通知 → AirMemo → すべての通知を許可';

  @override
  String get profile => 'マイページ';

  @override
  String get notSignedIn => 'ログインしていません';

  @override
  String get signInToCustomize => 'ログインしてプロフィールをカスタマイズ';

  @override
  String userId(Object id) {
    return 'ID: $id';
  }

  @override
  String get lockScreenWidget => 'ロック画面ウィジェット';

  @override
  String get showOnLockScreen => 'ロック画面に表示';

  @override
  String get showOnLockScreenSub => 'ロック画面に今日のタスクを表示する';

  @override
  String get showGroupTasks => 'グループタスクを表示';

  @override
  String get showGroupTasksSub => '他から割り当てられたタスクを含む';

  @override
  String get maxTasksShown => '最大表示件数';

  @override
  String get lockScreen => 'ロック画面';

  @override
  String get lockScreenNotif => 'ロック画面に通知を表示';

  @override
  String get lockScreenNotifSub => '常駐通知として今日のタスクを表示する';

  @override
  String get notifications => '通知';

  @override
  String get pushNotifications => 'プッシュ通知';

  @override
  String get groupTaskAlerts => 'グループタスク通知';

  @override
  String get doNotDisturb => 'お休みモード';

  @override
  String get account => 'アカウント';

  @override
  String get signInWithEmail => 'メールアドレスでログイン';

  @override
  String get signInWithGoogle => 'Google でログイン';

  @override
  String get signUpWithGoogle => 'Google で登録';

  @override
  String get signInWithApple => 'Apple でログイン';

  @override
  String get signUpWithApple => 'Apple で登録';

  @override
  String get signOut => 'ログアウト';

  @override
  String get appVersion => 'ChatBill v1.0.0';

  @override
  String get editUsername => 'ユーザー名の変更';

  @override
  String get newUsername => '新しいユーザー名';

  @override
  String get cancel => 'キャンセル';

  @override
  String get save => '保存';

  @override
  String get saveChanges => '変更を保存';

  @override
  String get avatarColor => 'アバターカラー';

  @override
  String get createAccount => 'アカウント作成';

  @override
  String get signIn => 'ログイン';

  @override
  String get username => 'ユーザー名';

  @override
  String get email => 'メールアドレス';

  @override
  String get password => 'パスワード';

  @override
  String get register => '新規登録';

  @override
  String get alreadyHaveAccount => 'アカウントをお持ちですか？';

  @override
  String get createNewAccount => '新規アカウントを作成';

  @override
  String taskCount(Object count) {
    return '$count 件のタスク';
  }

  @override
  String tasksCount(Object count) {
    return '$count 件のタスク';
  }

  @override
  String get language => '言語';

  @override
  String get languageEnglish => 'English';

  @override
  String get languageChinese => '中文';

  @override
  String get languageSpanish => 'Español';

  @override
  String get languageJapanese => '日本語';

  @override
  String get welcomeBack => 'おかえりなさい';

  @override
  String get joinSubtitle => 'メールアドレスで OneSay に登録';

  @override
  String get signInSubtitle => 'メールアドレスでログイン';

  @override
  String get emailCodeLogin => 'メール認証コードでログイン';

  @override
  String get emailPasswordLogin => 'メールとパスワードでログイン';

  @override
  String get loginWithCode => '認証コードでログイン';

  @override
  String get loginWithPassword => 'パスワードでログイン';

  @override
  String get verificationCode => '認証コード';

  @override
  String get sendVerificationCode => '認証コードを送信';

  @override
  String get resendVerificationCode => '再送信';

  @override
  String get forgotPassword => 'パスワードをお忘れですか？';

  @override
  String get resetPassword => 'パスワードをリセット';

  @override
  String get resetPasswordSubtitle => 'メール認証コードで新しいパスワードを設定';

  @override
  String get newPassword => '新しいパスワード';

  @override
  String get confirmPassword => 'パスワードを確認';

  @override
  String get passwordsDoNotMatch => '2つのパスワードが一致しません';

  @override
  String get enterVerificationCode => '認証コードを入力してください';

  @override
  String get verificationCodeSent => '認証コードを送信しました。メールをご確認ください。';

  @override
  String verificationCodeSentDebug(Object code) {
    return '認証コードを生成しました: $code';
  }

  @override
  String get emailVerificationUnavailable => 'メール認証は一時的に利用できません。後でもう一度お試しください。';

  @override
  String get backToSignIn => 'ログインに戻る';

  @override
  String get inviteCode => '招待コード';

  @override
  String get fillAllFields => 'すべての項目を入力してください';

  @override
  String get enterUsername => 'ユーザー名を入力してください';

  @override
  String get invalidInviteCode => '無効な招待コードです';

  @override
  String get alreadyHaveAccountSignIn => 'アカウントをお持ちですか？ログインへ';

  @override
  String get noAccountSignUp => 'アカウントがありませんか？登録へ';

  @override
  String get skipForNow => '一時的にスキップ';

  @override
  String get groups => 'グループ';

  @override
  String get loginRequired => 'ログインが必要です';

  @override
  String get loginRequiredBody => 'グループの作成や参加にはログインが必要です。';

  @override
  String get later => '後で';

  @override
  String get createNewGroup => '新規グループを作成';

  @override
  String get inviteFriends => '友達やチームメイトを招待してコラボレーション';

  @override
  String membersTasks(Object members, Object tasks) {
    return '$members 人のメンバー · $tasks 件のタスク';
  }

  @override
  String completedCount(Object done, Object total) {
    return '$done / $total 完了';
  }

  @override
  String doneCount(Object done, Object total) {
    return '$done / $total 完了';
  }

  @override
  String joinCodeCopied(Object code) {
    return '参加コードをコピーしました: $code';
  }

  @override
  String codeLabel(Object code) {
    return 'コード: $code';
  }

  @override
  String get share => '共有';

  @override
  String get leave => '退出';

  @override
  String get membersCanCreate => 'メンバーにタスク作成を許可';

  @override
  String get tabTasks => 'タスク';

  @override
  String get tabGroupChat => 'グループチャット';

  @override
  String get noGroupTasks => 'このグループにはまだタスクがありません。';

  @override
  String get groupTasksFilterAll => 'すべて';

  @override
  String get groupTasksFilterToday => '今日';

  @override
  String get groupTasksFilterPending => '未完了';

  @override
  String get groupTasksFilterDone => '完了';

  @override
  String get messageGroupHint => 'メッセージを入力...';

  @override
  String get leaveGroupTitle => 'グループを退出しますか？';

  @override
  String leaveGroupBody(Object name) {
    return '「$name」を退出しますか？参加コードでいつでも再参加できます。';
  }

  @override
  String get newGroup => '新規グループを作成';

  @override
  String get groupNameHint => 'グループ名...';

  @override
  String get passwordOptional => 'パスワード（任意）';

  @override
  String get maxMembers => '最大人数：';

  @override
  String get color => 'カラー';

  @override
  String get createGroup => 'グループを作成';

  @override
  String get joinGroup => 'グループに参加';

  @override
  String get enterJoinCode => '参加コードを入力...';

  @override
  String get passwordIfRequired => 'パスワード（必要な場合）';

  @override
  String get me => '自分';

  @override
  String get user => 'ユーザー';

  @override
  String get unknown => '不明';

  @override
  String get recognizing => '認識中...';

  @override
  String get listening => '聞き取り中...';

  @override
  String get whatToDo => '何をしますか？';

  @override
  String get addDateTime => '日時を追加';

  @override
  String todayAt(Object time) {
    return '今日、$time';
  }

  @override
  String tomorrowAt(Object time) {
    return '明日、$time';
  }

  @override
  String dateAt(Object date, Object time) {
    return '$date、$time';
  }

  @override
  String get groupSection => 'グループ';

  @override
  String get prioritySection => '優先度';

  @override
  String get personal => '個人';

  @override
  String get priorityHigh => '高';

  @override
  String get priorityMedium => '中';

  @override
  String get priorityLow => '低';

  @override
  String get addReminder => 'リマインダーを追加';

  @override
  String get am => '午前';

  @override
  String get pm => '午後';

  @override
  String get aiDraftedMemo => 'AIがメモを下書きしました';

  @override
  String get title => 'タイトル';

  @override
  String get noDueTime => '期限なし';

  @override
  String priorityLabel(Object name) {
    return '優先度: $name';
  }

  @override
  String get noGroup => 'グループなし';

  @override
  String groupLabel(Object name) {
    return 'グループ: $name';
  }

  @override
  String get discard => '破棄';

  @override
  String get saveNow => '今すぐ保存';

  @override
  String autoSaved(Object title) {
    return '自動保存：$title';
  }

  @override
  String memoSaved(Object title) {
    return 'メモを保存しました：$title';
  }

  @override
  String get noComments => 'コメントはまだありません。\n最初のコメントを書いてみましょう！';

  @override
  String get addComment => 'コメントを追加...';

  @override
  String fromAssignee(Object name) {
    return '作成者：$name';
  }

  @override
  String get releaseToCancel => '離すとキャンセル';

  @override
  String get slideUpToCancel => '上にスワイプしてキャンセル';

  @override
  String recordingEndsIn(Object seconds) {
    return '録音終了まであと $seconds 秒';
  }

  @override
  String get tapToDismiss => 'タップして閉じる';

  @override
  String get analyzing => '分析中…';

  @override
  String get keepHolding => '長押ししたまま話してください…';

  @override
  String get noSpeechDetected => '音声が検出されませんでした。\nタップして閉じる';

  @override
  String get recognitionFailed => '認識に失敗しました。\nタップして閉じる';

  @override
  String get voiceNoNetwork => 'ネットワークに接続されていません。接続してください。';

  @override
  String get weekMon => '月';

  @override
  String get weekTue => '火';

  @override
  String get weekWed => '水';

  @override
  String get weekThu => '木';

  @override
  String get weekFri => '金';

  @override
  String get weekSat => '土';

  @override
  String get weekSun => '日';

  @override
  String get notifVoiceMemo => 'ボイスメモ';

  @override
  String get notifVoiceMemoDesc => 'ボイスメモ自动保存の通知';

  @override
  String get notifActivity => 'アクティビティ';

  @override
  String get notifActivityDesc => 'タスクの更新やリマインダー';

  @override
  String get notifReminders => 'タスクリマインダー';

  @override
  String get notifRemindersDesc => '間近のタスクリマインダー';

  @override
  String get memoAutoSaved => 'メモが自動保存されました';

  @override
  String taskDueIn(Object label) {
    return '⏰ 残り時間：$label';
  }

  @override
  String reminderAheadHours(Object count) {
    return '$count時間';
  }

  @override
  String reminderAheadMinutes(Object count) {
    return '$count分';
  }

  @override
  String activityCreated(Object actor, Object title) {
    return '$actor が「$title」を作成しました';
  }

  @override
  String activityCompleted(Object actor, Object title) {
    return '$actor が「$title」を完了しました';
  }

  @override
  String activityReopened(Object actor, Object title) {
    return '$actor が「$title」を再開しました';
  }

  @override
  String activityJoinedGroup(Object actor, Object name) {
    return '$actor が「$name」に参加しました';
  }

  @override
  String activityLeftGroup(Object actor, Object name) {
    return '$actor が「$name」から退出しました';
  }

  @override
  String activityCreatedGroup(Object actor, Object name) {
    return '$actor がグループ「$name」を作成しました';
  }

  @override
  String activityVoiceAuto(Object actor, Object title) {
    return '$actor がボイスメモ「$title」を自動保存しました';
  }

  @override
  String activityVoiceSaved(Object actor, Object title) {
    return '$actor がボイスメモ「$title」を保存しました';
  }

  @override
  String get groupNotFound => 'グループが見つかりません。参加コードを確認してください。';

  @override
  String get groupRequiresPassword => 'このグループはパスワードが必要です。';

  @override
  String get incorrectPassword => 'パスワードが正しくありません。';

  @override
  String groupFull(Object max) {
    return 'グループの最大人数（$max人）に達しています。';
  }

  @override
  String get emailAlreadyRegistered => 'メールアドレスは既に登録されています';

  @override
  String get accountNotFound => 'アカウントが見つかりません';

  @override
  String get incorrectLoginPassword => 'パスワードが間違っています';

  @override
  String get googleOnlyAccount =>
      'このアカウントは Google ログインを使用しています。Google で続行してください。';

  @override
  String get googleSignInCancelled => 'Google ログインがキャンセルされたか失敗しました';

  @override
  String get appleOnlyAccount => 'このアカウントは Apple ログインを使用しています。Apple で続行してください。';

  @override
  String get appleSignInCancelled => 'Apple ログインがキャンセルされたか失敗しました';

  @override
  String get guideSkip => 'スキップ';

  @override
  String get guideNext => '次へ';

  @override
  String get guideStart => '体験を開始';

  @override
  String get guideStep0Title => 'タスクタブ';

  @override
  String get guideStep0Desc =>
      'ここから「タスク」を開きます。今日または選択した日のタスクを確認し、リスト表示と予定表示を切り替え、リマインダー、優先度、終日項目を管理できます。';

  @override
  String get guideStep1Title => '習慣タブ';

  @override
  String get guideStep1Desc =>
      'ここから「習慣」を開きます。「習慣／統計」を切り替え：習慣ページでは時間帯ごとにチェックインし、毎日の積み重ねを記録；統計ページではヒートマップ、連続日数、達成率を確認できます。';

  @override
  String get guideStep2Title => 'メモタブ';

  @override
  String get guideStep2Desc =>
      'ここから「メモ」を開きます。テキスト、写真、録音、気分を残し、日付ごとに生活の記録を振り返れます。';

  @override
  String get guideStep3Title => 'マイタブ';

  @override
  String get guideStep3Desc =>
      'ここから「マイ」を開きます。プロフィール、メンバーシップ、テーマ、言語、新手ガイドなどを管理できます。';

  @override
  String get guideStep4Title => '音声ボタン';

  @override
  String get guideStep4Desc =>
      '下部のマイクを長押しして話します。AI が意図を判断し、タスクかメモのどちらかに振り分け、内容を整理します。離すと作成、外へ動かすとキャンセルできます。';

  @override
  String get guideStep5Title => 'ドラッグできる追加ボタン';

  @override
  String get guideStep5Desc =>
      'この追加ボタンは画面の左右端へドラッグできます。タップすると現在のページに合わせて、タスク、習慣、または手動メモを追加します。';

  @override
  String get speakTooShort => '長押しして音声入力';

  @override
  String get networkWeakManual => 'ネットワークが弱いため、手動作成モードを開始しました';

  @override
  String get tapAnywhereComplete => '任意の空白部分をタップしてスマート整理を完了';

  @override
  String get chooseLangAndTheme => '言語とテーマカラーの選択';

  @override
  String get selectLanguage => '言語を選択';

  @override
  String get chooseThemeColor => 'テーマカラーを選択';

  @override
  String get appearanceTitle => '外観';

  @override
  String get themeColorLabel => 'テーマカラー';

  @override
  String get backgroundStyleLabel => '背景スタイル';

  @override
  String get backgroundDefault => 'デフォルト';

  @override
  String get backgroundPurple => 'オーロラ紫';

  @override
  String get backgroundMint => 'ミント';

  @override
  String get backgroundOrange => 'オレンジ';

  @override
  String get backgroundGrey => 'グレー';

  @override
  String get themeClassic => 'クラシック';

  @override
  String get themeBlue => 'ブルー';

  @override
  String get themeObsidian => 'オブシディアン';

  @override
  String get themeSakura => 'サクラ';

  @override
  String get lockScreenLiveActivity => 'ロック画面ライブアクティビティ';

  @override
  String get lockScreenDisplay => 'ロック画面表示';

  @override
  String get lockPrivacyShowTitles => 'タイトルを表示';

  @override
  String get lockPrivacyShowTitlesSub => '最大3件のタスクを表示';

  @override
  String get lockPrivacyCountOnly => '件数のみ';

  @override
  String get lockPrivacyCountOnlySub => 'タスクのタイトルを隠す';

  @override
  String get lockPrivacyOff => 'オフ';

  @override
  String get lockPrivacyOffSub => 'ライブアクティビティを非表示';

  @override
  String get helpTutorial => 'ヘルプとチュートリアル';

  @override
  String get showTutorialGuide => '使い方ガイドを見る';

  @override
  String get welcomeSubtitle => 'マルチデバイス同期・爆速AI音声スケジュール管理';

  @override
  String get nextStep => '次へ';

  @override
  String get back => '戻る';

  @override
  String get skipAndStart => 'スキップして体験を開始';

  @override
  String get signInOrSignUp => 'ログイン / 新規登録';

  @override
  String get subscription => 'サブスクリプション';

  @override
  String get paywallQuotaTitle => '今月の無料枠を使い切りました';

  @override
  String get paywallUpgradeBody => 'アップグレードで音声録音と AI 機能を無制限に利用できます';

  @override
  String paywallQuotaBody(Object limit) {
    return '無料プラン：月 $limit 件の音声録音\n購読すると無制限で利用できます';
  }

  @override
  String get subscriptionActivated => '購読が有効になりました！';

  @override
  String get purchaseFailedRetry => '購入に失敗しました。もう一度お試しください';

  @override
  String get appleSubscriptionBoundToOtherAccount =>
      'このApple IDのサブスクリプションは別のOneSayアカウントに連携済みです。そのアカウントでログインするか、別のApple IDを使用してください。';

  @override
  String get appleSubscriptionExpired =>
      'このAppleサブスクリプションは期限切れです。もう一度購読してください。';

  @override
  String get appleSubscriptionCannotVerify =>
      'Appleサブスクリプションを確認できません。後でもう一度お試しください。';

  @override
  String get purchaseRestored => '購読を復元しました';

  @override
  String get restoreNotFound => '復元できる有効な購読が見つかりません';

  @override
  String get purchaseCancelled =>
      '購入が完了しませんでした。すでに購読中の場合は「購入を復元」を使うか、設定のサブスクリプションを確認してください。';

  @override
  String get purchaseCancelledAlreadySubscribed =>
      'この Apple ID には有効な購読があります。重複購入は不要です。「購入を復元」で会員状態を同期してください。';

  @override
  String get restorePurchases => '購入を復元';

  @override
  String get rebindDialogTitle => 'メンバーシップをこのアカウントに移行しますか？';

  @override
  String rebindDialogBody(String accountHint) {
    return 'このAppleメンバーシップは現在アカウント $accountHint に連携されています。現在のアカウントに移行しますか？移行後、元のアカウントはプレミアム解除されます。';
  }

  @override
  String get rebindConfirm => '移行して続行';

  @override
  String get rebindSuccess => 'メンバーシップをこのアカウントに移行しました';

  @override
  String get rebindFailed => '移行に失敗しました。もう一度購入をお試しください';

  @override
  String get yearlyPlan => '年額プラン';

  @override
  String get monthlyPlan => '月額プラン';

  @override
  String get bestValue => 'おすすめ';

  @override
  String get yearlyBillingNote => '年払いで自動更新';

  @override
  String get billedMonthly => '毎月自動更新';

  @override
  String get memberFree => '無料';

  @override
  String get memberPremium => 'プレミアム';

  @override
  String get memberPremiumActive => 'プレミアム有効';

  @override
  String memberFreeDesc(Object limit) {
    return '無料プラン：月 $limit 件の音声録音';
  }

  @override
  String get memberPremiumDesc => '音声録音が無制限';

  @override
  String remainingQuota(Object total, Object used) {
    return '今月の使用量：$used/$total 件';
  }

  @override
  String get voiceLoginRequired => 'サインインして音声機能を使用してください';

  @override
  String memberLoginPrompt(Object limit) {
    return 'サインインで月 $limit 件の音声録音が無料で利用可能';
  }

  @override
  String get manageSubscription => 'サブスクリプションを管理';

  @override
  String get requestRefund => '返金をリクエスト';

  @override
  String get upgradeToPremium => 'プレミアムにアップグレード';

  @override
  String subscriptionExpiry(Object date) {
    return '有効期限：$date';
  }

  @override
  String get expenseTitle => '記帳';

  @override
  String get expenseMonthExpense => '今月の支出';

  @override
  String get expenseMonthIncome => '今月の収入';

  @override
  String get expenseDayExpense => '当日の支出';

  @override
  String get expenseDayIncome => '当日の収入';

  @override
  String get expenseNoRecordsDay => 'この日の記録はありません';

  @override
  String get expenseNoRecordsMonth => '今月の記録はありません';

  @override
  String get expenseAddRecord => '記録を追加';

  @override
  String get expenseEditRecord => '記録を編集';

  @override
  String get expenseRecordSaved => '記録を保存しました';

  @override
  String get expenseRecordUpdated => '記録を更新しました';

  @override
  String get expenseTypeExpense => '支出';

  @override
  String get expenseTypeIncome => '収入';

  @override
  String get expenseAmount => '金額';

  @override
  String get expenseDescription => '説明';

  @override
  String get expenseDescriptionHint => '例：昼食、タクシー代、給料';

  @override
  String get expenseNotes => 'メモ';

  @override
  String get expenseNotesHint => '任意の補足';

  @override
  String get expenseCategory => 'カテゴリ';

  @override
  String get expenseDate => '日付';

  @override
  String get expenseSaveRecord => '保存';

  @override
  String get expenseSaveChanges => '変更を保存';

  @override
  String get expenseSelectCategory => 'カテゴリを選択';

  @override
  String expenseRecordsCount(Object count) {
    return '$count 件の記録';
  }

  @override
  String get expenseInvalidAmount => '有効な金額を入力してください';

  @override
  String get expenseConfirmExpenseTitle => '支出を記録しました';

  @override
  String get expenseConfirmIncomeTitle => '収入を記録しました';

  @override
  String get expenseTapEditAmount => 'タップして金額を編集';

  @override
  String get expenseNoDescription => '説明なし';

  @override
  String get expenseEditAmount => '金額を編集';

  @override
  String get expenseAutoSaved => '自動保存しました';

  @override
  String get expenseCategoryFood => '食事';

  @override
  String get expenseCategoryTransport => '交通';

  @override
  String get expenseCategoryShopping => '買い物';

  @override
  String get expenseCategoryHousing => '住居';

  @override
  String get expenseCategoryEntertainment => '娯楽';

  @override
  String get expenseCategoryHealth => '医療';

  @override
  String get expenseCategoryEducation => '教育';

  @override
  String get expenseCategoryTravel => '旅行';

  @override
  String get expenseCategoryUtilities => '公共料金';

  @override
  String get expenseCategorySalary => '給料';

  @override
  String get expenseCategoryInvestment => '投資';

  @override
  String get expenseCategoryOther => 'その他';

  @override
  String get journalTab => 'すべて';

  @override
  String get activityTab => '日付';

  @override
  String get journalEmpty => 'ノートがありません';

  @override
  String get journalHint => 'マイクを長押しして音声入力';

  @override
  String get journalTitle => 'デイリーノート';

  @override
  String get journalEditTitle => 'ノートを編集';

  @override
  String get journalSaveButton => 'ノートを保存';

  @override
  String get moodPickerTitle => '今日の気分';

  @override
  String get moodHappy => '嬉しい';

  @override
  String get moodExcited => 'ワクワク';

  @override
  String get moodGrateful => '感謝';

  @override
  String get moodCalm => '穏やか';

  @override
  String get moodMeh => '普通';

  @override
  String get moodTired => '疲れた';

  @override
  String get moodAnxious => '不安';

  @override
  String get moodSad => '悲しい';

  @override
  String get addMood => '気分を追加';

  @override
  String get journalDetailTitle => 'ノート詳細';

  @override
  String get detailTabText => '本文と写真';

  @override
  String get detailTabAudio => '音声';

  @override
  String get detailTabMood => '気分';

  @override
  String get writeSomething => '何か書きましょう...';

  @override
  String get cameraLabel => 'カメラ';

  @override
  String get selectPhoto => '写真を選択';

  @override
  String get stopRecording => '停止';

  @override
  String get addRecording => '録音';

  @override
  String get noAudioYet => '録音はまだありません';

  @override
  String get noPhotoYet => '写真はまだありません';

  @override
  String get saveContentBtn => '本文を保存';

  @override
  String get savingContent => '保存中';

  @override
  String get contentNotEmpty => '本文を入力してください';

  @override
  String get contentSaved => '本文を保存しました';

  @override
  String get moodUpdated => '気分を更新しました';

  @override
  String get saveFailedWith => '保存に失敗しました';

  @override
  String get photoLabel => '写真';

  @override
  String get recordingLabel => '録音';

  @override
  String get photoAdded => '写真を追加しました';

  @override
  String get photoAddFailed => '写真の追加に失敗しました。もう一度お試しください';

  @override
  String get photoDeleted => '写真を削除しました';

  @override
  String get recordingAdded => '録音を追加しました';

  @override
  String get recordingDeleted => '録音を削除しました';

  @override
  String get recordStartFailed => '録音の開始に失敗しました。もう一度お試しください';

  @override
  String get recordingSaveFailed => '録音の保存に失敗しました。もう一度お試しください';

  @override
  String get micPermissionRequired => '録音にはマイクの権限が必要です';

  @override
  String get imageSavedToPhotos => '写真に保存しました';

  @override
  String get savePhotoFailed => '保存に失敗しました';

  @override
  String get playFailedWith => '再生に失敗しました';

  @override
  String get imageViewerLabel => '画像を表示';

  @override
  String get voiceInputSemantic => '音声入力';

  @override
  String get searchHint => '検索';

  @override
  String get filterSearch => '検索';

  @override
  String get filterContentTitle => '内容で絞り込み';

  @override
  String get filterByMood => '気分で絞り込み';

  @override
  String get filterByImage => '写真ありで絞り込み';

  @override
  String get filterByAudio => '録音ありで絞り込み';

  @override
  String get filterByFavorite => 'お気に入り';

  @override
  String get editAction => '編集';

  @override
  String get favoriteAction => 'お気に入りに追加';

  @override
  String get unfavoriteAction => 'お気に入り解除';

  @override
  String get favoriteAdded => 'お気に入りに追加しました';

  @override
  String get favoriteRemoved => 'お気に入りを解除しました';

  @override
  String get noteRecordSaveFailedRetry => '保存に失敗しました。もう一度お試しください';

  @override
  String get voiceProcessingFinal => '最終認識結果を処理中...';

  @override
  String get voiceCancelHint => '離すとキャンセル';

  @override
  String get voiceListeningHint => '聞き取り中、離すと自動認識';

  @override
  String get voiceError => '認識失敗';

  @override
  String get voiceCancelled => 'キャンセル';

  @override
  String get voiceHearing => '聞き取り中';

  @override
  String get voiceMoveBack => '上に戻して続行';

  @override
  String voiceRemainingSec(Object sec) {
    return '残り $sec 秒';
  }

  @override
  String get voiceReleaseHint => '離すとコンテンツ生成';

  @override
  String get filterLabel => '絞り込み';

  @override
  String get notesLabel => 'ノート';

  @override
  String get journalLabel => '日記';

  @override
  String get activityLabel => 'アクティビティ';

  @override
  String get todayLabel => '今日';

  @override
  String get yesterdayLabel => '昨日';

  @override
  String journalCount(num count) {
    return '$count件';
  }

  @override
  String imageCountLabel(Object count) {
    return '$count枚';
  }

  @override
  String audioCountLabel(Object count) {
    return '$count件の録音';
  }

  @override
  String get monthJanuary => '1月';

  @override
  String get monthFebruary => '2月';

  @override
  String get monthMarch => '3月';

  @override
  String get monthApril => '4月';

  @override
  String get monthMay => '5月';

  @override
  String get monthJune => '6月';

  @override
  String get monthJuly => '7月';

  @override
  String get monthAugust => '8月';

  @override
  String get monthSeptember => '9月';

  @override
  String get monthOctober => '10月';

  @override
  String get monthNovember => '11月';

  @override
  String get monthDecember => '12月';

  @override
  String yearMonthFormat(Object month, Object year) {
    return '$year年 $month';
  }

  @override
  String get noNotesToday => '今日のノートはありません';

  @override
  String noNotesForDate(Object date) {
    return '$date のノートはありません';
  }

  @override
  String get noNotesRecorded => 'この日はまだ何も記録されていません';

  @override
  String monthDayFormat(Object day, Object month) {
    return '$month月$day日';
  }

  @override
  String yearMonthDayFormat(Object day, Object month, Object year) {
    return '$year年$month月$day日';
  }

  @override
  String get nothingScheduledToday => '今日の予定はありません';

  @override
  String get nothingScheduledDay => 'この日の予定はありません';

  @override
  String get freeTimeHint => 'ゆっくり休みましょう ✨';

  @override
  String get dueToday => '今日が期限';

  @override
  String get calendarLabel => 'カレンダー';

  @override
  String heatmapExpense(Object month) {
    return '支出ヒート · $month';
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
    return '今日 · $day日 支出';
  }

  @override
  String transactionCount(Object cats, Object count) {
    return '$count件$cats';
  }

  @override
  String get categoryShareTitle => '分類比率';

  @override
  String get noExpenseThisMonth => '今月の支出はありません';

  @override
  String get noIncomeThisMonth => '今月の収入はありません';

  @override
  String totalCategories(Object count) {
    return '全 $count 分類';
  }

  @override
  String get collapseLabel => '閉じる';

  @override
  String expandAllCategories(Object count) {
    return '$count分類すべて表示';
  }

  @override
  String get expenseLabel => '支出';

  @override
  String get incomeLabel => '収入';

  @override
  String incomeTotalFormat(Object amount) {
    return ' · 収入 ¥$amount';
  }

  @override
  String expenseTotalFormat(Object amount, Object income) {
    return '支出 ¥$amount$income';
  }

  @override
  String get polishChip => 'AI整理';

  @override
  String get polishPolishing => '整理中…';

  @override
  String get polishPickerTitle => '整理の強さを選ぶ';

  @override
  String get polishLightTitle => '軽く整理';

  @override
  String get polishLightDesc => '言い淀みや繰り返しを削り、誤字を直して原文を保持';

  @override
  String get polishDeepTitle => 'しっかり整える';

  @override
  String get polishDeepDesc => '文の順序を整え、文を統合し、滑らかな文章に';

  @override
  String get polishDone => '整理しました';

  @override
  String get polishFailed => '整理に失敗しました。もう一度お試しください';

  @override
  String get polishEmpty => '整理するにはまず入力してください';

  @override
  String get polishUndo => '整理を取り消す';
}
