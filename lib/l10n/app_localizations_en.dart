// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'ChatBill';

  @override
  String get navToday => 'Tasks';

  @override
  String get navStats => 'Expenses';

  @override
  String get navGroups => 'Groups';

  @override
  String get navJournal => 'Notes';

  @override
  String get navActivity => 'Activity';

  @override
  String get navProfile => 'Profile';

  @override
  String get today => 'Today';

  @override
  String get tomorrow => 'Tomorrow';

  @override
  String get yesterday => 'Yesterday';

  @override
  String get all => 'All';

  @override
  String get delete => 'Delete';

  @override
  String noTasksFor(Object date) {
    return '$date No tasks for $date';
  }

  @override
  String doneProgress(Object done, Object total) {
    return '$done/$total done';
  }

  @override
  String get onlyCreatorCanDelete =>
      'Only the task creator can delete group tasks.';

  @override
  String get newTask => 'New Task';

  @override
  String get you => 'You';

  @override
  String get goToToday => 'Today';

  @override
  String get scheduleCompactMode => 'Compact';

  @override
  String get scheduleFullDayMode => 'Full day';

  @override
  String get activity => 'Activity';

  @override
  String get markAllRead => 'Mark all read';

  @override
  String get noActivityYet => 'No activity yet';

  @override
  String get sectionNew => 'NEW';

  @override
  String get sectionEarlier => 'EARLIER';

  @override
  String get justNow => 'Just now';

  @override
  String minAgo(Object count) {
    return '$count min ago';
  }

  @override
  String hoursAgo(Object count) {
    return '${count}h ago';
  }

  @override
  String daysAgo(Object count) {
    return '${count}d ago';
  }

  @override
  String get overdue => 'Overdue';

  @override
  String get taskReminders => 'Task Reminders';

  @override
  String get taskRemindersDesc =>
      'Get notified before a task is due. Works for tasks with a set time.';

  @override
  String get exactAlarmPermission =>
      'Exact alarm permission needed. Tap to grant in Settings.';

  @override
  String get remindMe => 'REMIND ME';

  @override
  String minBefore(Object count) {
    return '$count min before';
  }

  @override
  String hoursBefore(Object count) {
    return '${count}h before';
  }

  @override
  String get xiaomiExtraTitle => 'Xiaomi / HyperOS · Extra Settings';

  @override
  String get xiaomiExtraDesc =>
      'On Xiaomi devices, enable these permissions so background notifications are not blocked:';

  @override
  String get xiaomiAutostart => 'Enable Autostart';

  @override
  String get xiaomiAutostartSub =>
      'Settings → Apps → Manage apps → AirMemo → Autostart';

  @override
  String get xiaomiBattery => 'Unrestricted battery';

  @override
  String get xiaomiBatterySub =>
      'Settings → Apps → Manage apps → AirMemo → Battery → No restrictions';

  @override
  String get xiaomiNotification => 'Background notifications';

  @override
  String get xiaomiNotificationSub =>
      'Settings → Notifications → AirMemo → Enable all';

  @override
  String get profile => 'Profile';

  @override
  String get notSignedIn => 'Not signed in';

  @override
  String get signInToCustomize => 'Sign in to customize your profile';

  @override
  String userId(Object id) {
    return 'ID: $id';
  }

  @override
  String get lockScreenWidget => 'Lock Screen Widget';

  @override
  String get showOnLockScreen => 'Show on Lock Screen';

  @override
  String get showOnLockScreenSub => 'Display today\'s tasks on lock screen';

  @override
  String get showGroupTasks => 'Show group tasks';

  @override
  String get showGroupTasksSub => 'Include tasks assigned by others';

  @override
  String get maxTasksShown => 'Max tasks shown';

  @override
  String get lockScreen => 'Lock Screen';

  @override
  String get lockScreenNotif => 'Show tasks on lock screen';

  @override
  String get lockScreenNotifSub =>
      'Display today\'s tasks as a persistent notification';

  @override
  String get notifications => 'Notifications';

  @override
  String get pushNotifications => 'Push Notifications';

  @override
  String get groupTaskAlerts => 'Group Task Alerts';

  @override
  String get doNotDisturb => 'Do Not Disturb';

  @override
  String get account => 'Account';

  @override
  String get signInWithEmail => 'Sign In with Email';

  @override
  String get signInWithGoogle => 'Continue with Google';

  @override
  String get signUpWithGoogle => 'Sign up with Google';

  @override
  String get signInWithApple => 'Continue with Apple';

  @override
  String get signUpWithApple => 'Sign up with Apple';

  @override
  String get signOut => 'Sign Out';

  @override
  String get appVersion => 'ChatBill v1.0.0';

  @override
  String get editUsername => 'Edit Username';

  @override
  String get newUsername => 'New username';

  @override
  String get cancel => 'Cancel';

  @override
  String get save => 'Save';

  @override
  String get saveChanges => 'Save Changes';

  @override
  String get avatarColor => 'Avatar Color';

  @override
  String get createAccount => 'Create Account';

  @override
  String get signIn => 'Sign In';

  @override
  String get username => 'Username';

  @override
  String get email => 'Email';

  @override
  String get password => 'Password';

  @override
  String get register => 'Register';

  @override
  String get alreadyHaveAccount => 'Already have an account?';

  @override
  String get createNewAccount => 'Create new account';

  @override
  String taskCount(Object count) {
    return '$count task';
  }

  @override
  String tasksCount(Object count) {
    return '$count tasks';
  }

  @override
  String get language => 'Language';

  @override
  String get languageEnglish => 'English';

  @override
  String get languageChinese => '中文';

  @override
  String get languageSpanish => 'Español';

  @override
  String get languageJapanese => '日本語';

  @override
  String get welcomeBack => 'Welcome Back';

  @override
  String get joinSubtitle => 'Join OneSay with your email';

  @override
  String get signInSubtitle => 'Sign in with your email';

  @override
  String get emailCodeLogin => 'Email code login';

  @override
  String get emailPasswordLogin => 'Email password login';

  @override
  String get loginWithCode => 'Code login';

  @override
  String get loginWithPassword => 'Password login';

  @override
  String get verificationCode => 'Verification code';

  @override
  String get sendVerificationCode => 'Send code';

  @override
  String get resendVerificationCode => 'Resend code';

  @override
  String get forgotPassword => 'Forgot password?';

  @override
  String get resetPassword => 'Reset password';

  @override
  String get resetPasswordSubtitle => 'Set a new password with an email code';

  @override
  String get newPassword => 'New password';

  @override
  String get confirmPassword => 'Confirm password';

  @override
  String get passwordsDoNotMatch => 'The two passwords do not match';

  @override
  String get enterVerificationCode => 'Enter the verification code';

  @override
  String get verificationCodeSent =>
      'Verification code sent. Please check your email.';

  @override
  String verificationCodeSentDebug(Object code) {
    return 'Verification code generated: $code';
  }

  @override
  String get emailVerificationUnavailable =>
      'Email verification is temporarily unavailable. Please try again later.';

  @override
  String get backToSignIn => 'Back to sign in';

  @override
  String get inviteCode => 'Invite Code';

  @override
  String get fillAllFields => 'Please fill in all fields';

  @override
  String get enterUsername => 'Enter a username';

  @override
  String get invalidInviteCode => 'Invalid invite code';

  @override
  String get alreadyHaveAccountSignIn => 'Already have an account? Sign in';

  @override
  String get noAccountSignUp => 'Don\'t have an account? Sign up';

  @override
  String get skipForNow => 'Skip for now';

  @override
  String get groups => 'Groups';

  @override
  String get loginRequired => 'Login Required';

  @override
  String get loginRequiredBody => 'Sign in to create or join groups.';

  @override
  String get later => 'Later';

  @override
  String get createNewGroup => 'Create a New Group';

  @override
  String get inviteFriends => 'Invite friends or teammates to collaborate';

  @override
  String membersTasks(Object members, Object tasks) {
    return '$members members · $tasks tasks';
  }

  @override
  String completedCount(Object done, Object total) {
    return '$done / $total completed';
  }

  @override
  String doneCount(Object done, Object total) {
    return '$done / $total done';
  }

  @override
  String joinCodeCopied(Object code) {
    return 'Join code copied: $code';
  }

  @override
  String codeLabel(Object code) {
    return 'Code: $code';
  }

  @override
  String get share => 'Share';

  @override
  String get leave => 'Leave';

  @override
  String get membersCanCreate => 'Members can create tasks';

  @override
  String get tabTasks => 'Tasks';

  @override
  String get tabGroupChat => 'Group Chat';

  @override
  String get noGroupTasks => 'No tasks in this group yet.';

  @override
  String get groupTasksFilterAll => 'All';

  @override
  String get groupTasksFilterToday => 'Today';

  @override
  String get groupTasksFilterPending => 'Pending';

  @override
  String get groupTasksFilterDone => 'Done';

  @override
  String get messageGroupHint => 'Message group...';

  @override
  String get leaveGroupTitle => 'Leave group?';

  @override
  String leaveGroupBody(Object name) {
    return 'Leave \"$name\"? You can rejoin with the code.';
  }

  @override
  String get newGroup => 'New Group';

  @override
  String get groupNameHint => 'Group name...';

  @override
  String get passwordOptional => 'Password (optional)';

  @override
  String get maxMembers => 'Max members: ';

  @override
  String get color => 'COLOR';

  @override
  String get createGroup => 'Create Group';

  @override
  String get joinGroup => 'Join Group';

  @override
  String get enterJoinCode => 'Enter join code...';

  @override
  String get passwordIfRequired => 'Password (if required)';

  @override
  String get me => 'Me';

  @override
  String get user => 'User';

  @override
  String get unknown => 'Unknown';

  @override
  String get recognizing => 'Recognizing...';

  @override
  String get listening => 'Listening...';

  @override
  String get whatToDo => 'What do you need to do?';

  @override
  String get addDateTime => 'Add date & time';

  @override
  String todayAt(Object time) {
    return 'Today, $time';
  }

  @override
  String tomorrowAt(Object time) {
    return 'Tomorrow, $time';
  }

  @override
  String dateAt(Object date, Object time) {
    return '$date, $time';
  }

  @override
  String get groupSection => 'GROUP';

  @override
  String get prioritySection => 'PRIORITY';

  @override
  String get personal => 'Personal';

  @override
  String get priorityHigh => 'High';

  @override
  String get priorityMedium => 'Medium';

  @override
  String get priorityLow => 'Low';

  @override
  String get addReminder => 'Add Reminder';

  @override
  String get am => 'AM';

  @override
  String get pm => 'PM';

  @override
  String get aiDraftedMemo => 'AI drafted your memo';

  @override
  String get title => 'Title';

  @override
  String get noDueTime => 'No due time';

  @override
  String priorityLabel(Object name) {
    return 'Priority: $name';
  }

  @override
  String get noGroup => 'No group';

  @override
  String groupLabel(Object name) {
    return 'Group: $name';
  }

  @override
  String get discard => 'Discard';

  @override
  String get saveNow => 'Save now';

  @override
  String autoSaved(Object title) {
    return 'Auto-saved: $title';
  }

  @override
  String memoSaved(Object title) {
    return 'Memo saved: $title';
  }

  @override
  String get noComments => 'No comments yet.\nBe the first to say something!';

  @override
  String get addComment => 'Add a comment...';

  @override
  String fromAssignee(Object name) {
    return 'from $name';
  }

  @override
  String get releaseToCancel => 'Release to cancel';

  @override
  String get slideUpToCancel => 'Slide up to cancel';

  @override
  String recordingEndsIn(Object seconds) {
    return 'Recording ends in ${seconds}s';
  }

  @override
  String get tapToDismiss => 'Tap to dismiss';

  @override
  String get analyzing => 'Analyzing…';

  @override
  String get keepHolding => 'Keep holding, speak now…';

  @override
  String get noSpeechDetected => 'No speech detected.\nTap to dismiss.';

  @override
  String get recognitionFailed => 'Recognition failed.\nTap to dismiss.';

  @override
  String get voiceNoNetwork =>
      'No network connection. Please connect to the internet.';

  @override
  String get weekMon => 'Mon';

  @override
  String get weekTue => 'Tue';

  @override
  String get weekWed => 'Wed';

  @override
  String get weekThu => 'Thu';

  @override
  String get weekFri => 'Fri';

  @override
  String get weekSat => 'Sat';

  @override
  String get weekSun => 'Sun';

  @override
  String get notifVoiceMemo => 'Voice Memo';

  @override
  String get notifVoiceMemoDesc => 'Voice memo auto-save notifications';

  @override
  String get notifActivity => 'Activity';

  @override
  String get notifActivityDesc => 'Task updates and reminders';

  @override
  String get notifReminders => 'Task Reminders';

  @override
  String get notifRemindersDesc => 'Upcoming task reminders';

  @override
  String get memoAutoSaved => 'Memo auto-saved';

  @override
  String taskDueIn(Object label) {
    return 'Task due in $label';
  }

  @override
  String reminderAheadHours(Object count) {
    return '${count}h';
  }

  @override
  String reminderAheadMinutes(Object count) {
    return '${count}min';
  }

  @override
  String activityCreated(Object actor, Object title) {
    return '$actor created \"$title\"';
  }

  @override
  String activityCompleted(Object actor, Object title) {
    return '$actor completed \"$title\"';
  }

  @override
  String activityReopened(Object actor, Object title) {
    return '$actor reopened \"$title\"';
  }

  @override
  String activityJoinedGroup(Object actor, Object name) {
    return '$actor joined \"$name\"';
  }

  @override
  String activityLeftGroup(Object actor, Object name) {
    return '$actor left \"$name\"';
  }

  @override
  String activityCreatedGroup(Object actor, Object name) {
    return '$actor created group \"$name\"';
  }

  @override
  String activityVoiceAuto(Object actor, Object title) {
    return '$actor auto-saved voice memo: \"$title\"';
  }

  @override
  String activityVoiceSaved(Object actor, Object title) {
    return '$actor saved voice memo: \"$title\"';
  }

  @override
  String get groupNotFound => 'Group not found. Check the join code.';

  @override
  String get groupRequiresPassword => 'This group requires a password.';

  @override
  String get incorrectPassword => 'Incorrect password.';

  @override
  String groupFull(Object max) {
    return 'Group is full ($max members max).';
  }

  @override
  String get emailAlreadyRegistered => 'Email already registered';

  @override
  String get accountNotFound => 'Account not found';

  @override
  String get incorrectLoginPassword => 'Incorrect password';

  @override
  String get googleOnlyAccount =>
      'This account uses Google sign-in. Continue with Google.';

  @override
  String get googleSignInCancelled => 'Google sign-in cancelled or failed';

  @override
  String get appleOnlyAccount =>
      'This account uses Apple sign-in. Continue with Apple.';

  @override
  String get appleSignInCancelled => 'Apple sign-in cancelled or failed';

  @override
  String get guideSkip => 'Skip';

  @override
  String get guideNext => 'Next';

  @override
  String get guideStart => 'Get Started';

  @override
  String get guideStep0Title => 'Tasks Tab';

  @override
  String get guideStep0Desc =>
      'Open Tasks here. Review today or the selected date, switch between list and schedule views, and manage reminders, priority, and all-day items.';

  @override
  String get guideStep1Title => 'Habits Tab';

  @override
  String get guideStep1Desc =>
      'Open Habits here. Switch between the Habits and Stats segments: check in by time of day on Habits, and review your heatmap, streaks, and completion rate on Stats.';

  @override
  String get guideStep2Title => 'Notes Tab';

  @override
  String get guideStep2Desc =>
      'Open Notes here. Capture text, photos, recordings, and moods, then revisit your days by date.';

  @override
  String get guideStep3Title => 'Profile Tab';

  @override
  String get guideStep3Desc =>
      'Open Profile here. Manage your profile, membership, themes, language, and the beginner guide.';

  @override
  String get guideStep4Title => 'Voice Button';

  @override
  String get guideStep4Desc =>
      'Press and hold the microphone to speak. AI detects your intent, routes it to a task or note when possible, and organizes the result. Release to create, or drag away to cancel.';

  @override
  String get guideStep5Title => 'Draggable Plus';

  @override
  String get guideStep5Desc =>
      'Drag this plus button to either screen edge. Tap it to add in the current page: a task in Tasks, a new habit in Habits, or a manual note in Notes.';

  @override
  String get speakTooShort => 'Press and hold to enter voice';

  @override
  String get networkWeakManual =>
      'Weak connection. Directing to manual task input...';

  @override
  String get tapAnywhereComplete => 'Tap anywhere to complete AirMemo';

  @override
  String get chooseLangAndTheme => 'Select Language & Theme Color';

  @override
  String get selectLanguage => 'Select Language';

  @override
  String get chooseThemeColor => 'Choose Theme Color';

  @override
  String get appearanceTitle => 'Appearance';

  @override
  String get themeColorLabel => 'Theme Color';

  @override
  String get backgroundStyleLabel => 'Background Style';

  @override
  String get backgroundDefault => 'Default';

  @override
  String get backgroundPurple => 'Purple';

  @override
  String get backgroundMint => 'Mint';

  @override
  String get backgroundOrange => 'Orange';

  @override
  String get backgroundGrey => 'Grey';

  @override
  String get themeClassic => 'Classic';

  @override
  String get themeBlue => 'Blue';

  @override
  String get themeObsidian => 'Obsidian';

  @override
  String get themeSakura => 'Sakura';

  @override
  String get lockScreenLiveActivity => 'Lock Screen Live Activity';

  @override
  String get lockScreenDisplay => 'Lock screen display';

  @override
  String get lockPrivacyShowTitles => 'Show titles';

  @override
  String get lockPrivacyShowTitlesSub => 'Show up to 3 tasks';

  @override
  String get lockPrivacyCountOnly => 'Count only';

  @override
  String get lockPrivacyCountOnlySub => 'Hide task titles';

  @override
  String get lockPrivacyOff => 'Off';

  @override
  String get lockPrivacyOffSub => 'Hide Live Activity';

  @override
  String get helpTutorial => 'Help & Tutorial';

  @override
  String get showTutorialGuide => 'Show Tutorial Guide';

  @override
  String get welcomeSubtitle => 'Team Sync · Hyper-fast AI Voice Scheduler';

  @override
  String get nextStep => 'Next';

  @override
  String get back => 'Back';

  @override
  String get skipAndStart => 'Skip & Start Free';

  @override
  String get signInOrSignUp => 'Sign Up / Sign In';

  @override
  String get subscription => 'Subscription';

  @override
  String get paywallQuotaTitle => 'Monthly Free Quota Reached';

  @override
  String get paywallUpgradeBody =>
      'Upgrade for unlimited voice records and AI features';

  @override
  String paywallQuotaBody(Object limit) {
    return 'Free plan: $limit voice records per month\nSubscribe for unlimited access';
  }

  @override
  String get subscriptionActivated => 'Subscription activated!';

  @override
  String get purchaseFailedRetry => 'Purchase failed, please try again';

  @override
  String get appleSubscriptionBoundToOtherAccount =>
      'This Apple ID subscription is already linked to another OneSay account. Sign in to that account or use another Apple ID.';

  @override
  String get appleSubscriptionExpired =>
      'This Apple subscription has expired. Please subscribe again.';

  @override
  String get appleSubscriptionCannotVerify =>
      'Unable to verify this Apple subscription. Please try again later.';

  @override
  String get purchaseRestored => 'Subscription restored';

  @override
  String get restoreNotFound => 'No active subscription found';

  @override
  String get purchaseCancelled =>
      'Purchase was not completed. If you are already subscribed, use Restore Purchase or check Subscriptions in Settings.';

  @override
  String get purchaseCancelledAlreadySubscribed =>
      'This Apple ID already has an active subscription. Use Restore Purchase to sync your membership.';

  @override
  String get restorePurchases => 'Restore Purchase';

  @override
  String get rebindDialogTitle => 'Transfer membership to this account?';

  @override
  String rebindDialogBody(String accountHint) {
    return 'This Apple membership is currently linked to account $accountHint. Transfer it to the current account? The original account will no longer be premium.';
  }

  @override
  String get rebindConfirm => 'Transfer & continue';

  @override
  String get rebindSuccess => 'Membership transferred to this account';

  @override
  String get rebindFailed => 'Transfer failed, please retry the purchase';

  @override
  String get yearlyPlan => 'Yearly';

  @override
  String get monthlyPlan => 'Monthly';

  @override
  String get bestValue => 'Best Value';

  @override
  String get yearlyBillingNote => 'Billed yearly';

  @override
  String get billedMonthly => 'Billed monthly';

  @override
  String get memberFree => 'Free';

  @override
  String get memberPremium => 'Premium';

  @override
  String get memberPremiumActive => 'Premium Active';

  @override
  String memberFreeDesc(Object limit) {
    return 'Free plan: $limit voice records/month';
  }

  @override
  String get memberPremiumDesc => 'Unlimited voice records';

  @override
  String remainingQuota(Object total, Object used) {
    return '$used/$total voice records used this month';
  }

  @override
  String get voiceLoginRequired => 'Please sign in to use voice';

  @override
  String memberLoginPrompt(Object limit) {
    return 'Sign in for $limit free voice records/month';
  }

  @override
  String get manageSubscription => 'Manage subscription';

  @override
  String get requestRefund => 'Request refund';

  @override
  String get upgradeToPremium => 'Upgrade to Premium';

  @override
  String subscriptionExpiry(Object date) {
    return 'Expires $date';
  }

  @override
  String get expenseTitle => 'Expenses';

  @override
  String get expenseMonthExpense => 'Month Expense';

  @override
  String get expenseMonthIncome => 'Month Income';

  @override
  String get expenseDayExpense => 'Day Expense';

  @override
  String get expenseDayIncome => 'Day Income';

  @override
  String get expenseNoRecordsDay => 'No records this day';

  @override
  String get expenseNoRecordsMonth => 'No records this month';

  @override
  String get expenseAddRecord => 'Add Record';

  @override
  String get expenseEditRecord => 'Edit Record';

  @override
  String get expenseRecordSaved => 'Record saved';

  @override
  String get expenseRecordUpdated => 'Record updated';

  @override
  String get expenseTypeExpense => 'Expense';

  @override
  String get expenseTypeIncome => 'Income';

  @override
  String get expenseAmount => 'Amount';

  @override
  String get expenseDescription => 'Description';

  @override
  String get expenseDescriptionHint => 'Lunch, taxi, salary...';

  @override
  String get expenseNotes => 'Notes';

  @override
  String get expenseNotesHint => 'Optional details';

  @override
  String get expenseCategory => 'Category';

  @override
  String get expenseDate => 'Date';

  @override
  String get expenseSaveRecord => 'Save Record';

  @override
  String get expenseSaveChanges => 'Save Changes';

  @override
  String get expenseSelectCategory => 'Select Category';

  @override
  String expenseRecordsCount(Object count) {
    return '$count records';
  }

  @override
  String get expenseInvalidAmount => 'Enter a valid amount';

  @override
  String get expenseConfirmExpenseTitle => 'Expense Recorded';

  @override
  String get expenseConfirmIncomeTitle => 'Income Recorded';

  @override
  String get expenseTapEditAmount => 'Tap to edit amount';

  @override
  String get expenseNoDescription => 'No description';

  @override
  String get expenseEditAmount => 'Edit Amount';

  @override
  String get expenseAutoSaved => 'Auto saved';

  @override
  String get expenseCategoryFood => 'Food';

  @override
  String get expenseCategoryTransport => 'Transport';

  @override
  String get expenseCategoryShopping => 'Shopping';

  @override
  String get expenseCategoryHousing => 'Housing';

  @override
  String get expenseCategoryEntertainment => 'Entertainment';

  @override
  String get expenseCategoryHealth => 'Health';

  @override
  String get expenseCategoryEducation => 'Education';

  @override
  String get expenseCategoryTravel => 'Travel';

  @override
  String get expenseCategoryUtilities => 'Utilities';

  @override
  String get expenseCategorySalary => 'Salary';

  @override
  String get expenseCategoryInvestment => 'Investment';

  @override
  String get expenseCategoryOther => 'Other';

  @override
  String get journalTab => 'All';

  @override
  String get activityTab => 'Date';

  @override
  String get journalEmpty => 'No journal entries';

  @override
  String get journalHint => 'Long press mic to record your journal';

  @override
  String get journalTitle => 'Daily Journal';

  @override
  String get journalEditTitle => 'Edit Journal';

  @override
  String get journalSaveButton => 'Save Journal';

  @override
  String get moodPickerTitle => 'How are you feeling?';

  @override
  String get moodHappy => 'Happy';

  @override
  String get moodExcited => 'Excited';

  @override
  String get moodGrateful => 'Grateful';

  @override
  String get moodCalm => 'Calm';

  @override
  String get moodMeh => 'Meh';

  @override
  String get moodTired => 'Tired';

  @override
  String get moodAnxious => 'Anxious';

  @override
  String get moodSad => 'Sad';

  @override
  String get addMood => 'Add mood';

  @override
  String get journalDetailTitle => 'Note Detail';

  @override
  String get detailTabText => 'Text & Photos';

  @override
  String get detailTabAudio => 'Audio';

  @override
  String get detailTabMood => 'Mood';

  @override
  String get writeSomething => 'Write something...';

  @override
  String get cameraLabel => 'Camera';

  @override
  String get selectPhoto => 'Choose Photo';

  @override
  String get stopRecording => 'Stop';

  @override
  String get addRecording => 'Record';

  @override
  String get noAudioYet => 'No audio yet';

  @override
  String get noPhotoYet => 'No photos yet';

  @override
  String get saveContentBtn => 'Save Text';

  @override
  String get savingContent => 'Saving';

  @override
  String get contentNotEmpty => 'Content cannot be empty';

  @override
  String get contentSaved => 'Text saved';

  @override
  String get moodUpdated => 'Mood updated';

  @override
  String get saveFailedWith => 'Save failed';

  @override
  String get photoLabel => 'Photo';

  @override
  String get recordingLabel => 'Recording';

  @override
  String get photoAdded => 'Photo added';

  @override
  String get photoAddFailed => 'Failed to add photo, please try again';

  @override
  String get photoDeleted => 'Photo deleted';

  @override
  String get recordingAdded => 'Recording added';

  @override
  String get recordingDeleted => 'Recording deleted';

  @override
  String get recordStartFailed => 'Failed to start recording, please try again';

  @override
  String get recordingSaveFailed =>
      'Failed to save recording, please try again';

  @override
  String get micPermissionRequired =>
      'Microphone permission required to record';

  @override
  String get imageSavedToPhotos => 'Saved to Photos';

  @override
  String get savePhotoFailed => 'Save failed';

  @override
  String get playFailedWith => 'Playback failed';

  @override
  String get imageViewerLabel => 'View image';

  @override
  String get voiceInputSemantic => 'Voice input';

  @override
  String get searchHint => 'Search';

  @override
  String get filterSearch => 'Search';

  @override
  String get filterContentTitle => 'Filter by content';

  @override
  String get filterByMood => 'By mood';

  @override
  String get filterByImage => 'With photos';

  @override
  String get filterByAudio => 'With audio';

  @override
  String get filterByFavorite => 'Favorites';

  @override
  String get editAction => 'Edit';

  @override
  String get favoriteAction => 'Favorite';

  @override
  String get unfavoriteAction => 'Unfavorite';

  @override
  String get favoriteAdded => 'Added to favorites';

  @override
  String get favoriteRemoved => 'Removed from favorites';

  @override
  String get noteRecordSaveFailedRetry => 'Save failed, please try again';

  @override
  String get voiceProcessingFinal => 'Processing final result...';

  @override
  String get voiceCancelHint => 'Release to cancel';

  @override
  String get voiceListeningHint => 'Listening, release to finish';

  @override
  String get voiceError => 'Recognition failed';

  @override
  String get voiceCancelled => 'Cancelled';

  @override
  String get voiceHearing => 'Listening';

  @override
  String get voiceMoveBack => 'Slide back to continue';

  @override
  String voiceRemainingSec(Object sec) {
    return '$sec sec remaining';
  }

  @override
  String get voiceReleaseHint => 'Release to create';

  @override
  String get filterLabel => 'Filter';

  @override
  String get notesLabel => 'Notes';

  @override
  String get journalLabel => 'Journal';

  @override
  String get activityLabel => 'Activity';

  @override
  String get todayLabel => 'Today';

  @override
  String get yesterdayLabel => 'Yesterday';

  @override
  String journalCount(num count) {
    return '$count entries';
  }

  @override
  String imageCountLabel(Object count) {
    return '$count photos';
  }

  @override
  String audioCountLabel(Object count) {
    return '$count recordings';
  }

  @override
  String get monthJanuary => 'January';

  @override
  String get monthFebruary => 'February';

  @override
  String get monthMarch => 'March';

  @override
  String get monthApril => 'April';

  @override
  String get monthMay => 'May';

  @override
  String get monthJune => 'June';

  @override
  String get monthJuly => 'July';

  @override
  String get monthAugust => 'August';

  @override
  String get monthSeptember => 'September';

  @override
  String get monthOctober => 'October';

  @override
  String get monthNovember => 'November';

  @override
  String get monthDecember => 'December';

  @override
  String yearMonthFormat(Object month, Object year) {
    return '$month $year';
  }

  @override
  String get noNotesToday => 'No notes today';

  @override
  String noNotesForDate(Object date) {
    return 'No notes for $date';
  }

  @override
  String get noNotesRecorded => 'No notes were recorded on this day';

  @override
  String monthDayFormat(Object day, Object month) {
    return '$month/$day';
  }

  @override
  String yearMonthDayFormat(Object day, Object month, Object year) {
    return '$month/$day/$year';
  }

  @override
  String get nothingScheduledToday => 'Nothing scheduled today';

  @override
  String get nothingScheduledDay => 'Nothing scheduled this day';

  @override
  String get freeTimeHint => 'Enjoy your free time ✨';

  @override
  String get dueToday => 'Today';

  @override
  String get calendarLabel => 'Calendar';

  @override
  String heatmapExpense(Object month) {
    return 'Spending Heat · $month';
  }

  @override
  String get heatmapLow => 'Low';

  @override
  String get heatmapHigh => 'High';

  @override
  String dayExpenseFormat(Object day) {
    return 'Day $day';
  }

  @override
  String dayExpenseTodayFormat(Object day) {
    return 'Today · Day $day';
  }

  @override
  String transactionCount(Object cats, Object count) {
    return '$count txn$cats';
  }

  @override
  String get categoryShareTitle => 'Category Share';

  @override
  String get noExpenseThisMonth => 'No expenses this month';

  @override
  String get noIncomeThisMonth => 'No income this month';

  @override
  String totalCategories(Object count) {
    return '$count categories';
  }

  @override
  String get collapseLabel => 'Collapse';

  @override
  String expandAllCategories(Object count) {
    return 'Show all $count categories';
  }

  @override
  String get expenseLabel => 'Expense';

  @override
  String get incomeLabel => 'Income';

  @override
  String incomeTotalFormat(Object amount) {
    return ' · Income ¥$amount';
  }

  @override
  String expenseTotalFormat(Object amount, Object income) {
    return 'Expense ¥$amount$income';
  }

  @override
  String get polishChip => 'AI Polish';

  @override
  String get polishPolishing => 'Polishing…';

  @override
  String get polishPickerTitle => 'Choose polish level';

  @override
  String get polishLightTitle => 'Light tidy';

  @override
  String get polishLightDesc =>
      'Remove fillers and slips, fix typos, keep your words';

  @override
  String get polishDeepTitle => 'Deep rewrite';

  @override
  String get polishDeepDesc =>
      'Reorder logic, merge sentences, smoother written style';

  @override
  String get polishDone => 'Polished';

  @override
  String get polishFailed => 'Polish failed, please retry';

  @override
  String get polishEmpty => 'Type something first to polish';

  @override
  String get polishUndo => 'Undo polish';
}
