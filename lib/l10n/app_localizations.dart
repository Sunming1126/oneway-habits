import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_es.dart';
import 'app_localizations_ja.dart';
import 'app_localizations_zh.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('es'),
    Locale('ja'),
    Locale('zh'),
  ];

  /// No description provided for @appTitle.
  ///
  /// In en, this message translates to:
  /// **'ChatBill'**
  String get appTitle;

  /// No description provided for @navToday.
  ///
  /// In en, this message translates to:
  /// **'Tasks'**
  String get navToday;

  /// No description provided for @navStats.
  ///
  /// In en, this message translates to:
  /// **'Expenses'**
  String get navStats;

  /// No description provided for @navGroups.
  ///
  /// In en, this message translates to:
  /// **'Groups'**
  String get navGroups;

  /// No description provided for @navJournal.
  ///
  /// In en, this message translates to:
  /// **'Notes'**
  String get navJournal;

  /// No description provided for @navActivity.
  ///
  /// In en, this message translates to:
  /// **'Activity'**
  String get navActivity;

  /// No description provided for @navProfile.
  ///
  /// In en, this message translates to:
  /// **'Profile'**
  String get navProfile;

  /// No description provided for @today.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get today;

  /// No description provided for @tomorrow.
  ///
  /// In en, this message translates to:
  /// **'Tomorrow'**
  String get tomorrow;

  /// No description provided for @yesterday.
  ///
  /// In en, this message translates to:
  /// **'Yesterday'**
  String get yesterday;

  /// No description provided for @all.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get all;

  /// No description provided for @delete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get delete;

  /// No description provided for @noTasksFor.
  ///
  /// In en, this message translates to:
  /// **'{date} No tasks for {date}'**
  String noTasksFor(Object date);

  /// No description provided for @doneProgress.
  ///
  /// In en, this message translates to:
  /// **'{done}/{total} done'**
  String doneProgress(Object done, Object total);

  /// No description provided for @onlyCreatorCanDelete.
  ///
  /// In en, this message translates to:
  /// **'Only the task creator can delete group tasks.'**
  String get onlyCreatorCanDelete;

  /// No description provided for @newTask.
  ///
  /// In en, this message translates to:
  /// **'New Task'**
  String get newTask;

  /// No description provided for @you.
  ///
  /// In en, this message translates to:
  /// **'You'**
  String get you;

  /// No description provided for @goToToday.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get goToToday;

  /// No description provided for @scheduleCompactMode.
  ///
  /// In en, this message translates to:
  /// **'Compact'**
  String get scheduleCompactMode;

  /// No description provided for @scheduleFullDayMode.
  ///
  /// In en, this message translates to:
  /// **'Full day'**
  String get scheduleFullDayMode;

  /// No description provided for @activity.
  ///
  /// In en, this message translates to:
  /// **'Activity'**
  String get activity;

  /// No description provided for @markAllRead.
  ///
  /// In en, this message translates to:
  /// **'Mark all read'**
  String get markAllRead;

  /// No description provided for @noActivityYet.
  ///
  /// In en, this message translates to:
  /// **'No activity yet'**
  String get noActivityYet;

  /// No description provided for @sectionNew.
  ///
  /// In en, this message translates to:
  /// **'NEW'**
  String get sectionNew;

  /// No description provided for @sectionEarlier.
  ///
  /// In en, this message translates to:
  /// **'EARLIER'**
  String get sectionEarlier;

  /// No description provided for @justNow.
  ///
  /// In en, this message translates to:
  /// **'Just now'**
  String get justNow;

  /// No description provided for @minAgo.
  ///
  /// In en, this message translates to:
  /// **'{count} min ago'**
  String minAgo(Object count);

  /// No description provided for @hoursAgo.
  ///
  /// In en, this message translates to:
  /// **'{count}h ago'**
  String hoursAgo(Object count);

  /// No description provided for @daysAgo.
  ///
  /// In en, this message translates to:
  /// **'{count}d ago'**
  String daysAgo(Object count);

  /// No description provided for @overdue.
  ///
  /// In en, this message translates to:
  /// **'Overdue'**
  String get overdue;

  /// No description provided for @taskReminders.
  ///
  /// In en, this message translates to:
  /// **'Task Reminders'**
  String get taskReminders;

  /// No description provided for @taskRemindersDesc.
  ///
  /// In en, this message translates to:
  /// **'Get notified before a task is due. Works for tasks with a set time.'**
  String get taskRemindersDesc;

  /// No description provided for @exactAlarmPermission.
  ///
  /// In en, this message translates to:
  /// **'Exact alarm permission needed. Tap to grant in Settings.'**
  String get exactAlarmPermission;

  /// No description provided for @remindMe.
  ///
  /// In en, this message translates to:
  /// **'REMIND ME'**
  String get remindMe;

  /// No description provided for @minBefore.
  ///
  /// In en, this message translates to:
  /// **'{count} min before'**
  String minBefore(Object count);

  /// No description provided for @hoursBefore.
  ///
  /// In en, this message translates to:
  /// **'{count}h before'**
  String hoursBefore(Object count);

  /// No description provided for @xiaomiExtraTitle.
  ///
  /// In en, this message translates to:
  /// **'Xiaomi / HyperOS · Extra Settings'**
  String get xiaomiExtraTitle;

  /// No description provided for @xiaomiExtraDesc.
  ///
  /// In en, this message translates to:
  /// **'On Xiaomi devices, enable these permissions so background notifications are not blocked:'**
  String get xiaomiExtraDesc;

  /// No description provided for @xiaomiAutostart.
  ///
  /// In en, this message translates to:
  /// **'Enable Autostart'**
  String get xiaomiAutostart;

  /// No description provided for @xiaomiAutostartSub.
  ///
  /// In en, this message translates to:
  /// **'Settings → Apps → Manage apps → AirMemo → Autostart'**
  String get xiaomiAutostartSub;

  /// No description provided for @xiaomiBattery.
  ///
  /// In en, this message translates to:
  /// **'Unrestricted battery'**
  String get xiaomiBattery;

  /// No description provided for @xiaomiBatterySub.
  ///
  /// In en, this message translates to:
  /// **'Settings → Apps → Manage apps → AirMemo → Battery → No restrictions'**
  String get xiaomiBatterySub;

  /// No description provided for @xiaomiNotification.
  ///
  /// In en, this message translates to:
  /// **'Background notifications'**
  String get xiaomiNotification;

  /// No description provided for @xiaomiNotificationSub.
  ///
  /// In en, this message translates to:
  /// **'Settings → Notifications → AirMemo → Enable all'**
  String get xiaomiNotificationSub;

  /// No description provided for @profile.
  ///
  /// In en, this message translates to:
  /// **'Profile'**
  String get profile;

  /// No description provided for @notSignedIn.
  ///
  /// In en, this message translates to:
  /// **'Not signed in'**
  String get notSignedIn;

  /// No description provided for @signInToCustomize.
  ///
  /// In en, this message translates to:
  /// **'Sign in to customize your profile'**
  String get signInToCustomize;

  /// No description provided for @userId.
  ///
  /// In en, this message translates to:
  /// **'ID: {id}'**
  String userId(Object id);

  /// No description provided for @lockScreenWidget.
  ///
  /// In en, this message translates to:
  /// **'Lock Screen Widget'**
  String get lockScreenWidget;

  /// No description provided for @showOnLockScreen.
  ///
  /// In en, this message translates to:
  /// **'Show on Lock Screen'**
  String get showOnLockScreen;

  /// No description provided for @showOnLockScreenSub.
  ///
  /// In en, this message translates to:
  /// **'Display today\'s tasks on lock screen'**
  String get showOnLockScreenSub;

  /// No description provided for @showGroupTasks.
  ///
  /// In en, this message translates to:
  /// **'Show group tasks'**
  String get showGroupTasks;

  /// No description provided for @showGroupTasksSub.
  ///
  /// In en, this message translates to:
  /// **'Include tasks assigned by others'**
  String get showGroupTasksSub;

  /// No description provided for @maxTasksShown.
  ///
  /// In en, this message translates to:
  /// **'Max tasks shown'**
  String get maxTasksShown;

  /// No description provided for @lockScreen.
  ///
  /// In en, this message translates to:
  /// **'Lock Screen'**
  String get lockScreen;

  /// No description provided for @lockScreenNotif.
  ///
  /// In en, this message translates to:
  /// **'Show tasks on lock screen'**
  String get lockScreenNotif;

  /// No description provided for @lockScreenNotifSub.
  ///
  /// In en, this message translates to:
  /// **'Display today\'s tasks as a persistent notification'**
  String get lockScreenNotifSub;

  /// No description provided for @notifications.
  ///
  /// In en, this message translates to:
  /// **'Notifications'**
  String get notifications;

  /// No description provided for @pushNotifications.
  ///
  /// In en, this message translates to:
  /// **'Push Notifications'**
  String get pushNotifications;

  /// No description provided for @groupTaskAlerts.
  ///
  /// In en, this message translates to:
  /// **'Group Task Alerts'**
  String get groupTaskAlerts;

  /// No description provided for @doNotDisturb.
  ///
  /// In en, this message translates to:
  /// **'Do Not Disturb'**
  String get doNotDisturb;

  /// No description provided for @account.
  ///
  /// In en, this message translates to:
  /// **'Account'**
  String get account;

  /// No description provided for @signInWithEmail.
  ///
  /// In en, this message translates to:
  /// **'Sign In with Email'**
  String get signInWithEmail;

  /// No description provided for @signInWithGoogle.
  ///
  /// In en, this message translates to:
  /// **'Continue with Google'**
  String get signInWithGoogle;

  /// No description provided for @signUpWithGoogle.
  ///
  /// In en, this message translates to:
  /// **'Sign up with Google'**
  String get signUpWithGoogle;

  /// No description provided for @signInWithApple.
  ///
  /// In en, this message translates to:
  /// **'Continue with Apple'**
  String get signInWithApple;

  /// No description provided for @signUpWithApple.
  ///
  /// In en, this message translates to:
  /// **'Sign up with Apple'**
  String get signUpWithApple;

  /// No description provided for @signOut.
  ///
  /// In en, this message translates to:
  /// **'Sign Out'**
  String get signOut;

  /// No description provided for @appVersion.
  ///
  /// In en, this message translates to:
  /// **'ChatBill v1.0.0'**
  String get appVersion;

  /// No description provided for @editUsername.
  ///
  /// In en, this message translates to:
  /// **'Edit Username'**
  String get editUsername;

  /// No description provided for @newUsername.
  ///
  /// In en, this message translates to:
  /// **'New username'**
  String get newUsername;

  /// No description provided for @cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// No description provided for @save.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get save;

  /// No description provided for @saveChanges.
  ///
  /// In en, this message translates to:
  /// **'Save Changes'**
  String get saveChanges;

  /// No description provided for @avatarColor.
  ///
  /// In en, this message translates to:
  /// **'Avatar Color'**
  String get avatarColor;

  /// No description provided for @createAccount.
  ///
  /// In en, this message translates to:
  /// **'Create Account'**
  String get createAccount;

  /// No description provided for @signIn.
  ///
  /// In en, this message translates to:
  /// **'Sign In'**
  String get signIn;

  /// No description provided for @username.
  ///
  /// In en, this message translates to:
  /// **'Username'**
  String get username;

  /// No description provided for @email.
  ///
  /// In en, this message translates to:
  /// **'Email'**
  String get email;

  /// No description provided for @password.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get password;

  /// No description provided for @register.
  ///
  /// In en, this message translates to:
  /// **'Register'**
  String get register;

  /// No description provided for @alreadyHaveAccount.
  ///
  /// In en, this message translates to:
  /// **'Already have an account?'**
  String get alreadyHaveAccount;

  /// No description provided for @createNewAccount.
  ///
  /// In en, this message translates to:
  /// **'Create new account'**
  String get createNewAccount;

  /// No description provided for @taskCount.
  ///
  /// In en, this message translates to:
  /// **'{count} task'**
  String taskCount(Object count);

  /// No description provided for @tasksCount.
  ///
  /// In en, this message translates to:
  /// **'{count} tasks'**
  String tasksCount(Object count);

  /// No description provided for @language.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get language;

  /// No description provided for @languageEnglish.
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get languageEnglish;

  /// No description provided for @languageChinese.
  ///
  /// In en, this message translates to:
  /// **'中文'**
  String get languageChinese;

  /// No description provided for @languageSpanish.
  ///
  /// In en, this message translates to:
  /// **'Español'**
  String get languageSpanish;

  /// No description provided for @languageJapanese.
  ///
  /// In en, this message translates to:
  /// **'日本語'**
  String get languageJapanese;

  /// No description provided for @welcomeBack.
  ///
  /// In en, this message translates to:
  /// **'Welcome Back'**
  String get welcomeBack;

  /// No description provided for @joinSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Join OneSay with your email'**
  String get joinSubtitle;

  /// No description provided for @signInSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Sign in with your email'**
  String get signInSubtitle;

  /// No description provided for @emailCodeLogin.
  ///
  /// In en, this message translates to:
  /// **'Email code login'**
  String get emailCodeLogin;

  /// No description provided for @emailPasswordLogin.
  ///
  /// In en, this message translates to:
  /// **'Email password login'**
  String get emailPasswordLogin;

  /// No description provided for @loginWithCode.
  ///
  /// In en, this message translates to:
  /// **'Code login'**
  String get loginWithCode;

  /// No description provided for @loginWithPassword.
  ///
  /// In en, this message translates to:
  /// **'Password login'**
  String get loginWithPassword;

  /// No description provided for @verificationCode.
  ///
  /// In en, this message translates to:
  /// **'Verification code'**
  String get verificationCode;

  /// No description provided for @sendVerificationCode.
  ///
  /// In en, this message translates to:
  /// **'Send code'**
  String get sendVerificationCode;

  /// No description provided for @resendVerificationCode.
  ///
  /// In en, this message translates to:
  /// **'Resend code'**
  String get resendVerificationCode;

  /// No description provided for @forgotPassword.
  ///
  /// In en, this message translates to:
  /// **'Forgot password?'**
  String get forgotPassword;

  /// No description provided for @resetPassword.
  ///
  /// In en, this message translates to:
  /// **'Reset password'**
  String get resetPassword;

  /// No description provided for @resetPasswordSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Set a new password with an email code'**
  String get resetPasswordSubtitle;

  /// No description provided for @newPassword.
  ///
  /// In en, this message translates to:
  /// **'New password'**
  String get newPassword;

  /// No description provided for @confirmPassword.
  ///
  /// In en, this message translates to:
  /// **'Confirm password'**
  String get confirmPassword;

  /// No description provided for @passwordsDoNotMatch.
  ///
  /// In en, this message translates to:
  /// **'The two passwords do not match'**
  String get passwordsDoNotMatch;

  /// No description provided for @enterVerificationCode.
  ///
  /// In en, this message translates to:
  /// **'Enter the verification code'**
  String get enterVerificationCode;

  /// No description provided for @verificationCodeSent.
  ///
  /// In en, this message translates to:
  /// **'Verification code sent. Please check your email.'**
  String get verificationCodeSent;

  /// No description provided for @verificationCodeSentDebug.
  ///
  /// In en, this message translates to:
  /// **'Verification code generated: {code}'**
  String verificationCodeSentDebug(Object code);

  /// No description provided for @emailVerificationUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Email verification is temporarily unavailable. Please try again later.'**
  String get emailVerificationUnavailable;

  /// No description provided for @backToSignIn.
  ///
  /// In en, this message translates to:
  /// **'Back to sign in'**
  String get backToSignIn;

  /// No description provided for @inviteCode.
  ///
  /// In en, this message translates to:
  /// **'Invite Code'**
  String get inviteCode;

  /// No description provided for @fillAllFields.
  ///
  /// In en, this message translates to:
  /// **'Please fill in all fields'**
  String get fillAllFields;

  /// No description provided for @enterUsername.
  ///
  /// In en, this message translates to:
  /// **'Enter a username'**
  String get enterUsername;

  /// No description provided for @invalidInviteCode.
  ///
  /// In en, this message translates to:
  /// **'Invalid invite code'**
  String get invalidInviteCode;

  /// No description provided for @alreadyHaveAccountSignIn.
  ///
  /// In en, this message translates to:
  /// **'Already have an account? Sign in'**
  String get alreadyHaveAccountSignIn;

  /// No description provided for @noAccountSignUp.
  ///
  /// In en, this message translates to:
  /// **'Don\'t have an account? Sign up'**
  String get noAccountSignUp;

  /// No description provided for @skipForNow.
  ///
  /// In en, this message translates to:
  /// **'Skip for now'**
  String get skipForNow;

  /// No description provided for @groups.
  ///
  /// In en, this message translates to:
  /// **'Groups'**
  String get groups;

  /// No description provided for @loginRequired.
  ///
  /// In en, this message translates to:
  /// **'Login Required'**
  String get loginRequired;

  /// No description provided for @loginRequiredBody.
  ///
  /// In en, this message translates to:
  /// **'Sign in to create or join groups.'**
  String get loginRequiredBody;

  /// No description provided for @later.
  ///
  /// In en, this message translates to:
  /// **'Later'**
  String get later;

  /// No description provided for @createNewGroup.
  ///
  /// In en, this message translates to:
  /// **'Create a New Group'**
  String get createNewGroup;

  /// No description provided for @inviteFriends.
  ///
  /// In en, this message translates to:
  /// **'Invite friends or teammates to collaborate'**
  String get inviteFriends;

  /// No description provided for @membersTasks.
  ///
  /// In en, this message translates to:
  /// **'{members} members · {tasks} tasks'**
  String membersTasks(Object members, Object tasks);

  /// No description provided for @completedCount.
  ///
  /// In en, this message translates to:
  /// **'{done} / {total} completed'**
  String completedCount(Object done, Object total);

  /// No description provided for @doneCount.
  ///
  /// In en, this message translates to:
  /// **'{done} / {total} done'**
  String doneCount(Object done, Object total);

  /// No description provided for @joinCodeCopied.
  ///
  /// In en, this message translates to:
  /// **'Join code copied: {code}'**
  String joinCodeCopied(Object code);

  /// No description provided for @codeLabel.
  ///
  /// In en, this message translates to:
  /// **'Code: {code}'**
  String codeLabel(Object code);

  /// No description provided for @share.
  ///
  /// In en, this message translates to:
  /// **'Share'**
  String get share;

  /// No description provided for @leave.
  ///
  /// In en, this message translates to:
  /// **'Leave'**
  String get leave;

  /// No description provided for @membersCanCreate.
  ///
  /// In en, this message translates to:
  /// **'Members can create tasks'**
  String get membersCanCreate;

  /// No description provided for @tabTasks.
  ///
  /// In en, this message translates to:
  /// **'Tasks'**
  String get tabTasks;

  /// No description provided for @tabGroupChat.
  ///
  /// In en, this message translates to:
  /// **'Group Chat'**
  String get tabGroupChat;

  /// No description provided for @noGroupTasks.
  ///
  /// In en, this message translates to:
  /// **'No tasks in this group yet.'**
  String get noGroupTasks;

  /// No description provided for @groupTasksFilterAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get groupTasksFilterAll;

  /// No description provided for @groupTasksFilterToday.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get groupTasksFilterToday;

  /// No description provided for @groupTasksFilterPending.
  ///
  /// In en, this message translates to:
  /// **'Pending'**
  String get groupTasksFilterPending;

  /// No description provided for @groupTasksFilterDone.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get groupTasksFilterDone;

  /// No description provided for @messageGroupHint.
  ///
  /// In en, this message translates to:
  /// **'Message group...'**
  String get messageGroupHint;

  /// No description provided for @leaveGroupTitle.
  ///
  /// In en, this message translates to:
  /// **'Leave group?'**
  String get leaveGroupTitle;

  /// No description provided for @leaveGroupBody.
  ///
  /// In en, this message translates to:
  /// **'Leave \"{name}\"? You can rejoin with the code.'**
  String leaveGroupBody(Object name);

  /// No description provided for @newGroup.
  ///
  /// In en, this message translates to:
  /// **'New Group'**
  String get newGroup;

  /// No description provided for @groupNameHint.
  ///
  /// In en, this message translates to:
  /// **'Group name...'**
  String get groupNameHint;

  /// No description provided for @passwordOptional.
  ///
  /// In en, this message translates to:
  /// **'Password (optional)'**
  String get passwordOptional;

  /// No description provided for @maxMembers.
  ///
  /// In en, this message translates to:
  /// **'Max members: '**
  String get maxMembers;

  /// No description provided for @color.
  ///
  /// In en, this message translates to:
  /// **'COLOR'**
  String get color;

  /// No description provided for @createGroup.
  ///
  /// In en, this message translates to:
  /// **'Create Group'**
  String get createGroup;

  /// No description provided for @joinGroup.
  ///
  /// In en, this message translates to:
  /// **'Join Group'**
  String get joinGroup;

  /// No description provided for @enterJoinCode.
  ///
  /// In en, this message translates to:
  /// **'Enter join code...'**
  String get enterJoinCode;

  /// No description provided for @passwordIfRequired.
  ///
  /// In en, this message translates to:
  /// **'Password (if required)'**
  String get passwordIfRequired;

  /// No description provided for @me.
  ///
  /// In en, this message translates to:
  /// **'Me'**
  String get me;

  /// No description provided for @user.
  ///
  /// In en, this message translates to:
  /// **'User'**
  String get user;

  /// No description provided for @unknown.
  ///
  /// In en, this message translates to:
  /// **'Unknown'**
  String get unknown;

  /// No description provided for @recognizing.
  ///
  /// In en, this message translates to:
  /// **'Recognizing...'**
  String get recognizing;

  /// No description provided for @listening.
  ///
  /// In en, this message translates to:
  /// **'Listening...'**
  String get listening;

  /// No description provided for @whatToDo.
  ///
  /// In en, this message translates to:
  /// **'What do you need to do?'**
  String get whatToDo;

  /// No description provided for @addDateTime.
  ///
  /// In en, this message translates to:
  /// **'Add date & time'**
  String get addDateTime;

  /// No description provided for @todayAt.
  ///
  /// In en, this message translates to:
  /// **'Today, {time}'**
  String todayAt(Object time);

  /// No description provided for @tomorrowAt.
  ///
  /// In en, this message translates to:
  /// **'Tomorrow, {time}'**
  String tomorrowAt(Object time);

  /// No description provided for @dateAt.
  ///
  /// In en, this message translates to:
  /// **'{date}, {time}'**
  String dateAt(Object date, Object time);

  /// No description provided for @groupSection.
  ///
  /// In en, this message translates to:
  /// **'GROUP'**
  String get groupSection;

  /// No description provided for @prioritySection.
  ///
  /// In en, this message translates to:
  /// **'PRIORITY'**
  String get prioritySection;

  /// No description provided for @personal.
  ///
  /// In en, this message translates to:
  /// **'Personal'**
  String get personal;

  /// No description provided for @priorityHigh.
  ///
  /// In en, this message translates to:
  /// **'High'**
  String get priorityHigh;

  /// No description provided for @priorityMedium.
  ///
  /// In en, this message translates to:
  /// **'Medium'**
  String get priorityMedium;

  /// No description provided for @priorityLow.
  ///
  /// In en, this message translates to:
  /// **'Low'**
  String get priorityLow;

  /// No description provided for @addReminder.
  ///
  /// In en, this message translates to:
  /// **'Add Reminder'**
  String get addReminder;

  /// No description provided for @am.
  ///
  /// In en, this message translates to:
  /// **'AM'**
  String get am;

  /// No description provided for @pm.
  ///
  /// In en, this message translates to:
  /// **'PM'**
  String get pm;

  /// No description provided for @aiDraftedMemo.
  ///
  /// In en, this message translates to:
  /// **'AI drafted your memo'**
  String get aiDraftedMemo;

  /// No description provided for @title.
  ///
  /// In en, this message translates to:
  /// **'Title'**
  String get title;

  /// No description provided for @noDueTime.
  ///
  /// In en, this message translates to:
  /// **'No due time'**
  String get noDueTime;

  /// No description provided for @priorityLabel.
  ///
  /// In en, this message translates to:
  /// **'Priority: {name}'**
  String priorityLabel(Object name);

  /// No description provided for @noGroup.
  ///
  /// In en, this message translates to:
  /// **'No group'**
  String get noGroup;

  /// No description provided for @groupLabel.
  ///
  /// In en, this message translates to:
  /// **'Group: {name}'**
  String groupLabel(Object name);

  /// No description provided for @discard.
  ///
  /// In en, this message translates to:
  /// **'Discard'**
  String get discard;

  /// No description provided for @saveNow.
  ///
  /// In en, this message translates to:
  /// **'Save now'**
  String get saveNow;

  /// No description provided for @autoSaved.
  ///
  /// In en, this message translates to:
  /// **'Auto-saved: {title}'**
  String autoSaved(Object title);

  /// No description provided for @memoSaved.
  ///
  /// In en, this message translates to:
  /// **'Memo saved: {title}'**
  String memoSaved(Object title);

  /// No description provided for @noComments.
  ///
  /// In en, this message translates to:
  /// **'No comments yet.\nBe the first to say something!'**
  String get noComments;

  /// No description provided for @addComment.
  ///
  /// In en, this message translates to:
  /// **'Add a comment...'**
  String get addComment;

  /// No description provided for @fromAssignee.
  ///
  /// In en, this message translates to:
  /// **'from {name}'**
  String fromAssignee(Object name);

  /// No description provided for @releaseToCancel.
  ///
  /// In en, this message translates to:
  /// **'Release to cancel'**
  String get releaseToCancel;

  /// No description provided for @slideUpToCancel.
  ///
  /// In en, this message translates to:
  /// **'Slide up to cancel'**
  String get slideUpToCancel;

  /// No description provided for @recordingEndsIn.
  ///
  /// In en, this message translates to:
  /// **'Recording ends in {seconds}s'**
  String recordingEndsIn(Object seconds);

  /// No description provided for @tapToDismiss.
  ///
  /// In en, this message translates to:
  /// **'Tap to dismiss'**
  String get tapToDismiss;

  /// No description provided for @analyzing.
  ///
  /// In en, this message translates to:
  /// **'Analyzing…'**
  String get analyzing;

  /// No description provided for @keepHolding.
  ///
  /// In en, this message translates to:
  /// **'Keep holding, speak now…'**
  String get keepHolding;

  /// No description provided for @noSpeechDetected.
  ///
  /// In en, this message translates to:
  /// **'No speech detected.\nTap to dismiss.'**
  String get noSpeechDetected;

  /// No description provided for @recognitionFailed.
  ///
  /// In en, this message translates to:
  /// **'Recognition failed.\nTap to dismiss.'**
  String get recognitionFailed;

  /// No description provided for @voiceNoNetwork.
  ///
  /// In en, this message translates to:
  /// **'No network connection. Please connect to the internet.'**
  String get voiceNoNetwork;

  /// No description provided for @weekMon.
  ///
  /// In en, this message translates to:
  /// **'Mon'**
  String get weekMon;

  /// No description provided for @weekTue.
  ///
  /// In en, this message translates to:
  /// **'Tue'**
  String get weekTue;

  /// No description provided for @weekWed.
  ///
  /// In en, this message translates to:
  /// **'Wed'**
  String get weekWed;

  /// No description provided for @weekThu.
  ///
  /// In en, this message translates to:
  /// **'Thu'**
  String get weekThu;

  /// No description provided for @weekFri.
  ///
  /// In en, this message translates to:
  /// **'Fri'**
  String get weekFri;

  /// No description provided for @weekSat.
  ///
  /// In en, this message translates to:
  /// **'Sat'**
  String get weekSat;

  /// No description provided for @weekSun.
  ///
  /// In en, this message translates to:
  /// **'Sun'**
  String get weekSun;

  /// No description provided for @notifVoiceMemo.
  ///
  /// In en, this message translates to:
  /// **'Voice Memo'**
  String get notifVoiceMemo;

  /// No description provided for @notifVoiceMemoDesc.
  ///
  /// In en, this message translates to:
  /// **'Voice memo auto-save notifications'**
  String get notifVoiceMemoDesc;

  /// No description provided for @notifActivity.
  ///
  /// In en, this message translates to:
  /// **'Activity'**
  String get notifActivity;

  /// No description provided for @notifActivityDesc.
  ///
  /// In en, this message translates to:
  /// **'Task updates and reminders'**
  String get notifActivityDesc;

  /// No description provided for @notifReminders.
  ///
  /// In en, this message translates to:
  /// **'Task Reminders'**
  String get notifReminders;

  /// No description provided for @notifRemindersDesc.
  ///
  /// In en, this message translates to:
  /// **'Upcoming task reminders'**
  String get notifRemindersDesc;

  /// No description provided for @memoAutoSaved.
  ///
  /// In en, this message translates to:
  /// **'Memo auto-saved'**
  String get memoAutoSaved;

  /// No description provided for @taskDueIn.
  ///
  /// In en, this message translates to:
  /// **'Task due in {label}'**
  String taskDueIn(Object label);

  /// No description provided for @reminderAheadHours.
  ///
  /// In en, this message translates to:
  /// **'{count}h'**
  String reminderAheadHours(Object count);

  /// No description provided for @reminderAheadMinutes.
  ///
  /// In en, this message translates to:
  /// **'{count}min'**
  String reminderAheadMinutes(Object count);

  /// No description provided for @activityCreated.
  ///
  /// In en, this message translates to:
  /// **'{actor} created \"{title}\"'**
  String activityCreated(Object actor, Object title);

  /// No description provided for @activityCompleted.
  ///
  /// In en, this message translates to:
  /// **'{actor} completed \"{title}\"'**
  String activityCompleted(Object actor, Object title);

  /// No description provided for @activityReopened.
  ///
  /// In en, this message translates to:
  /// **'{actor} reopened \"{title}\"'**
  String activityReopened(Object actor, Object title);

  /// No description provided for @activityJoinedGroup.
  ///
  /// In en, this message translates to:
  /// **'{actor} joined \"{name}\"'**
  String activityJoinedGroup(Object actor, Object name);

  /// No description provided for @activityLeftGroup.
  ///
  /// In en, this message translates to:
  /// **'{actor} left \"{name}\"'**
  String activityLeftGroup(Object actor, Object name);

  /// No description provided for @activityCreatedGroup.
  ///
  /// In en, this message translates to:
  /// **'{actor} created group \"{name}\"'**
  String activityCreatedGroup(Object actor, Object name);

  /// No description provided for @activityVoiceAuto.
  ///
  /// In en, this message translates to:
  /// **'{actor} auto-saved voice memo: \"{title}\"'**
  String activityVoiceAuto(Object actor, Object title);

  /// No description provided for @activityVoiceSaved.
  ///
  /// In en, this message translates to:
  /// **'{actor} saved voice memo: \"{title}\"'**
  String activityVoiceSaved(Object actor, Object title);

  /// No description provided for @groupNotFound.
  ///
  /// In en, this message translates to:
  /// **'Group not found. Check the join code.'**
  String get groupNotFound;

  /// No description provided for @groupRequiresPassword.
  ///
  /// In en, this message translates to:
  /// **'This group requires a password.'**
  String get groupRequiresPassword;

  /// No description provided for @incorrectPassword.
  ///
  /// In en, this message translates to:
  /// **'Incorrect password.'**
  String get incorrectPassword;

  /// No description provided for @groupFull.
  ///
  /// In en, this message translates to:
  /// **'Group is full ({max} members max).'**
  String groupFull(Object max);

  /// No description provided for @emailAlreadyRegistered.
  ///
  /// In en, this message translates to:
  /// **'Email already registered'**
  String get emailAlreadyRegistered;

  /// No description provided for @accountNotFound.
  ///
  /// In en, this message translates to:
  /// **'Account not found'**
  String get accountNotFound;

  /// No description provided for @incorrectLoginPassword.
  ///
  /// In en, this message translates to:
  /// **'Incorrect password'**
  String get incorrectLoginPassword;

  /// No description provided for @googleOnlyAccount.
  ///
  /// In en, this message translates to:
  /// **'This account uses Google sign-in. Continue with Google.'**
  String get googleOnlyAccount;

  /// No description provided for @googleSignInCancelled.
  ///
  /// In en, this message translates to:
  /// **'Google sign-in cancelled or failed'**
  String get googleSignInCancelled;

  /// No description provided for @appleOnlyAccount.
  ///
  /// In en, this message translates to:
  /// **'This account uses Apple sign-in. Continue with Apple.'**
  String get appleOnlyAccount;

  /// No description provided for @appleSignInCancelled.
  ///
  /// In en, this message translates to:
  /// **'Apple sign-in cancelled or failed'**
  String get appleSignInCancelled;

  /// No description provided for @guideSkip.
  ///
  /// In en, this message translates to:
  /// **'Skip'**
  String get guideSkip;

  /// No description provided for @guideNext.
  ///
  /// In en, this message translates to:
  /// **'Next'**
  String get guideNext;

  /// No description provided for @guideStart.
  ///
  /// In en, this message translates to:
  /// **'Get Started'**
  String get guideStart;

  /// No description provided for @guideStep0Title.
  ///
  /// In en, this message translates to:
  /// **'Tasks Tab'**
  String get guideStep0Title;

  /// No description provided for @guideStep0Desc.
  ///
  /// In en, this message translates to:
  /// **'Open Tasks here. Review today or the selected date, switch between list and schedule views, and manage reminders, priority, and all-day items.'**
  String get guideStep0Desc;

  /// No description provided for @guideStep1Title.
  ///
  /// In en, this message translates to:
  /// **'Habits Tab'**
  String get guideStep1Title;

  /// No description provided for @guideStep1Desc.
  ///
  /// In en, this message translates to:
  /// **'Open Habits here. Switch between the Habits and Stats segments: check in by time of day on Habits, and review your heatmap, streaks, and completion rate on Stats.'**
  String get guideStep1Desc;

  /// No description provided for @guideStep2Title.
  ///
  /// In en, this message translates to:
  /// **'Notes Tab'**
  String get guideStep2Title;

  /// No description provided for @guideStep2Desc.
  ///
  /// In en, this message translates to:
  /// **'Open Notes here. Capture text, photos, recordings, and moods, then revisit your days by date.'**
  String get guideStep2Desc;

  /// No description provided for @guideStep3Title.
  ///
  /// In en, this message translates to:
  /// **'Profile Tab'**
  String get guideStep3Title;

  /// No description provided for @guideStep3Desc.
  ///
  /// In en, this message translates to:
  /// **'Open Profile here. Manage your profile, membership, themes, language, and the beginner guide.'**
  String get guideStep3Desc;

  /// No description provided for @guideStep4Title.
  ///
  /// In en, this message translates to:
  /// **'Voice Button'**
  String get guideStep4Title;

  /// No description provided for @guideStep4Desc.
  ///
  /// In en, this message translates to:
  /// **'Press and hold the microphone to speak. AI detects your intent, routes it to a task or note when possible, and organizes the result. Release to create, or drag away to cancel.'**
  String get guideStep4Desc;

  /// No description provided for @guideStep5Title.
  ///
  /// In en, this message translates to:
  /// **'Draggable Plus'**
  String get guideStep5Title;

  /// No description provided for @guideStep5Desc.
  ///
  /// In en, this message translates to:
  /// **'Drag this plus button to either screen edge. Tap it to add in the current page: a task in Tasks, a new habit in Habits, or a manual note in Notes.'**
  String get guideStep5Desc;

  /// No description provided for @speakTooShort.
  ///
  /// In en, this message translates to:
  /// **'Press and hold to enter voice'**
  String get speakTooShort;

  /// No description provided for @networkWeakManual.
  ///
  /// In en, this message translates to:
  /// **'Weak connection. Directing to manual task input...'**
  String get networkWeakManual;

  /// No description provided for @tapAnywhereComplete.
  ///
  /// In en, this message translates to:
  /// **'Tap anywhere to complete AirMemo'**
  String get tapAnywhereComplete;

  /// No description provided for @chooseLangAndTheme.
  ///
  /// In en, this message translates to:
  /// **'Select Language & Theme Color'**
  String get chooseLangAndTheme;

  /// No description provided for @selectLanguage.
  ///
  /// In en, this message translates to:
  /// **'Select Language'**
  String get selectLanguage;

  /// No description provided for @chooseThemeColor.
  ///
  /// In en, this message translates to:
  /// **'Choose Theme Color'**
  String get chooseThemeColor;

  /// No description provided for @appearanceTitle.
  ///
  /// In en, this message translates to:
  /// **'Appearance'**
  String get appearanceTitle;

  /// No description provided for @themeColorLabel.
  ///
  /// In en, this message translates to:
  /// **'Theme Color'**
  String get themeColorLabel;

  /// No description provided for @backgroundStyleLabel.
  ///
  /// In en, this message translates to:
  /// **'Background Style'**
  String get backgroundStyleLabel;

  /// No description provided for @backgroundDefault.
  ///
  /// In en, this message translates to:
  /// **'Default'**
  String get backgroundDefault;

  /// No description provided for @backgroundPurple.
  ///
  /// In en, this message translates to:
  /// **'Purple'**
  String get backgroundPurple;

  /// No description provided for @backgroundMint.
  ///
  /// In en, this message translates to:
  /// **'Mint'**
  String get backgroundMint;

  /// No description provided for @backgroundOrange.
  ///
  /// In en, this message translates to:
  /// **'Orange'**
  String get backgroundOrange;

  /// No description provided for @backgroundGrey.
  ///
  /// In en, this message translates to:
  /// **'Grey'**
  String get backgroundGrey;

  /// No description provided for @themeClassic.
  ///
  /// In en, this message translates to:
  /// **'Classic'**
  String get themeClassic;

  /// No description provided for @themeBlue.
  ///
  /// In en, this message translates to:
  /// **'Blue'**
  String get themeBlue;

  /// No description provided for @themeObsidian.
  ///
  /// In en, this message translates to:
  /// **'Obsidian'**
  String get themeObsidian;

  /// No description provided for @themeSakura.
  ///
  /// In en, this message translates to:
  /// **'Sakura'**
  String get themeSakura;

  /// No description provided for @lockScreenLiveActivity.
  ///
  /// In en, this message translates to:
  /// **'Lock Screen Live Activity'**
  String get lockScreenLiveActivity;

  /// No description provided for @lockScreenDisplay.
  ///
  /// In en, this message translates to:
  /// **'Lock screen display'**
  String get lockScreenDisplay;

  /// No description provided for @lockPrivacyShowTitles.
  ///
  /// In en, this message translates to:
  /// **'Show titles'**
  String get lockPrivacyShowTitles;

  /// No description provided for @lockPrivacyShowTitlesSub.
  ///
  /// In en, this message translates to:
  /// **'Show up to 3 tasks'**
  String get lockPrivacyShowTitlesSub;

  /// No description provided for @lockPrivacyCountOnly.
  ///
  /// In en, this message translates to:
  /// **'Count only'**
  String get lockPrivacyCountOnly;

  /// No description provided for @lockPrivacyCountOnlySub.
  ///
  /// In en, this message translates to:
  /// **'Hide task titles'**
  String get lockPrivacyCountOnlySub;

  /// No description provided for @lockPrivacyOff.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get lockPrivacyOff;

  /// No description provided for @lockPrivacyOffSub.
  ///
  /// In en, this message translates to:
  /// **'Hide Live Activity'**
  String get lockPrivacyOffSub;

  /// No description provided for @helpTutorial.
  ///
  /// In en, this message translates to:
  /// **'Help & Tutorial'**
  String get helpTutorial;

  /// No description provided for @showTutorialGuide.
  ///
  /// In en, this message translates to:
  /// **'Show Tutorial Guide'**
  String get showTutorialGuide;

  /// No description provided for @welcomeSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Team Sync · Hyper-fast AI Voice Scheduler'**
  String get welcomeSubtitle;

  /// No description provided for @nextStep.
  ///
  /// In en, this message translates to:
  /// **'Next'**
  String get nextStep;

  /// No description provided for @back.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get back;

  /// No description provided for @skipAndStart.
  ///
  /// In en, this message translates to:
  /// **'Skip & Start Free'**
  String get skipAndStart;

  /// No description provided for @signInOrSignUp.
  ///
  /// In en, this message translates to:
  /// **'Sign Up / Sign In'**
  String get signInOrSignUp;

  /// No description provided for @subscription.
  ///
  /// In en, this message translates to:
  /// **'Subscription'**
  String get subscription;

  /// No description provided for @paywallQuotaTitle.
  ///
  /// In en, this message translates to:
  /// **'Monthly Free Quota Reached'**
  String get paywallQuotaTitle;

  /// No description provided for @paywallUpgradeBody.
  ///
  /// In en, this message translates to:
  /// **'Upgrade for unlimited voice records and AI features'**
  String get paywallUpgradeBody;

  /// No description provided for @paywallQuotaBody.
  ///
  /// In en, this message translates to:
  /// **'Free plan: {limit} voice records per month\nSubscribe for unlimited access'**
  String paywallQuotaBody(Object limit);

  /// No description provided for @subscriptionActivated.
  ///
  /// In en, this message translates to:
  /// **'Subscription activated!'**
  String get subscriptionActivated;

  /// No description provided for @purchaseFailedRetry.
  ///
  /// In en, this message translates to:
  /// **'Purchase failed, please try again'**
  String get purchaseFailedRetry;

  /// No description provided for @appleSubscriptionBoundToOtherAccount.
  ///
  /// In en, this message translates to:
  /// **'This Apple ID subscription is already linked to another OneSay account. Sign in to that account or use another Apple ID.'**
  String get appleSubscriptionBoundToOtherAccount;

  /// No description provided for @appleSubscriptionExpired.
  ///
  /// In en, this message translates to:
  /// **'This Apple subscription has expired. Please subscribe again.'**
  String get appleSubscriptionExpired;

  /// No description provided for @appleSubscriptionCannotVerify.
  ///
  /// In en, this message translates to:
  /// **'Unable to verify this Apple subscription. Please try again later.'**
  String get appleSubscriptionCannotVerify;

  /// No description provided for @purchaseRestored.
  ///
  /// In en, this message translates to:
  /// **'Subscription restored'**
  String get purchaseRestored;

  /// No description provided for @restoreNotFound.
  ///
  /// In en, this message translates to:
  /// **'No active subscription found'**
  String get restoreNotFound;

  /// No description provided for @purchaseCancelled.
  ///
  /// In en, this message translates to:
  /// **'Purchase was not completed. If you are already subscribed, use Restore Purchase or check Subscriptions in Settings.'**
  String get purchaseCancelled;

  /// No description provided for @purchaseCancelledAlreadySubscribed.
  ///
  /// In en, this message translates to:
  /// **'This Apple ID already has an active subscription. Use Restore Purchase to sync your membership.'**
  String get purchaseCancelledAlreadySubscribed;

  /// No description provided for @restorePurchases.
  ///
  /// In en, this message translates to:
  /// **'Restore Purchase'**
  String get restorePurchases;

  /// No description provided for @rebindDialogTitle.
  ///
  /// In en, this message translates to:
  /// **'Transfer membership to this account?'**
  String get rebindDialogTitle;

  /// No description provided for @rebindDialogBody.
  ///
  /// In en, this message translates to:
  /// **'This Apple membership is currently linked to account {accountHint}. Transfer it to the current account? The original account will no longer be premium.'**
  String rebindDialogBody(String accountHint);

  /// No description provided for @rebindConfirm.
  ///
  /// In en, this message translates to:
  /// **'Transfer & continue'**
  String get rebindConfirm;

  /// No description provided for @rebindSuccess.
  ///
  /// In en, this message translates to:
  /// **'Membership transferred to this account'**
  String get rebindSuccess;

  /// No description provided for @rebindFailed.
  ///
  /// In en, this message translates to:
  /// **'Transfer failed, please retry the purchase'**
  String get rebindFailed;

  /// No description provided for @yearlyPlan.
  ///
  /// In en, this message translates to:
  /// **'Yearly'**
  String get yearlyPlan;

  /// No description provided for @monthlyPlan.
  ///
  /// In en, this message translates to:
  /// **'Monthly'**
  String get monthlyPlan;

  /// No description provided for @bestValue.
  ///
  /// In en, this message translates to:
  /// **'Best Value'**
  String get bestValue;

  /// No description provided for @yearlyBillingNote.
  ///
  /// In en, this message translates to:
  /// **'Billed yearly'**
  String get yearlyBillingNote;

  /// No description provided for @billedMonthly.
  ///
  /// In en, this message translates to:
  /// **'Billed monthly'**
  String get billedMonthly;

  /// No description provided for @memberFree.
  ///
  /// In en, this message translates to:
  /// **'Free'**
  String get memberFree;

  /// No description provided for @memberPremium.
  ///
  /// In en, this message translates to:
  /// **'Premium'**
  String get memberPremium;

  /// No description provided for @memberPremiumActive.
  ///
  /// In en, this message translates to:
  /// **'Premium Active'**
  String get memberPremiumActive;

  /// No description provided for @memberFreeDesc.
  ///
  /// In en, this message translates to:
  /// **'Free plan: {limit} voice records/month'**
  String memberFreeDesc(Object limit);

  /// No description provided for @memberPremiumDesc.
  ///
  /// In en, this message translates to:
  /// **'Unlimited voice records'**
  String get memberPremiumDesc;

  /// No description provided for @remainingQuota.
  ///
  /// In en, this message translates to:
  /// **'{used}/{total} voice records used this month'**
  String remainingQuota(Object total, Object used);

  /// No description provided for @voiceLoginRequired.
  ///
  /// In en, this message translates to:
  /// **'Please sign in to use voice'**
  String get voiceLoginRequired;

  /// No description provided for @memberLoginPrompt.
  ///
  /// In en, this message translates to:
  /// **'Sign in for {limit} free voice records/month'**
  String memberLoginPrompt(Object limit);

  /// No description provided for @manageSubscription.
  ///
  /// In en, this message translates to:
  /// **'Manage subscription'**
  String get manageSubscription;

  /// No description provided for @requestRefund.
  ///
  /// In en, this message translates to:
  /// **'Request refund'**
  String get requestRefund;

  /// No description provided for @upgradeToPremium.
  ///
  /// In en, this message translates to:
  /// **'Upgrade to Premium'**
  String get upgradeToPremium;

  /// No description provided for @subscriptionExpiry.
  ///
  /// In en, this message translates to:
  /// **'Expires {date}'**
  String subscriptionExpiry(Object date);

  /// No description provided for @expenseTitle.
  ///
  /// In en, this message translates to:
  /// **'Expenses'**
  String get expenseTitle;

  /// No description provided for @expenseMonthExpense.
  ///
  /// In en, this message translates to:
  /// **'Month Expense'**
  String get expenseMonthExpense;

  /// No description provided for @expenseMonthIncome.
  ///
  /// In en, this message translates to:
  /// **'Month Income'**
  String get expenseMonthIncome;

  /// No description provided for @expenseDayExpense.
  ///
  /// In en, this message translates to:
  /// **'Day Expense'**
  String get expenseDayExpense;

  /// No description provided for @expenseDayIncome.
  ///
  /// In en, this message translates to:
  /// **'Day Income'**
  String get expenseDayIncome;

  /// No description provided for @expenseNoRecordsDay.
  ///
  /// In en, this message translates to:
  /// **'No records this day'**
  String get expenseNoRecordsDay;

  /// No description provided for @expenseNoRecordsMonth.
  ///
  /// In en, this message translates to:
  /// **'No records this month'**
  String get expenseNoRecordsMonth;

  /// No description provided for @expenseAddRecord.
  ///
  /// In en, this message translates to:
  /// **'Add Record'**
  String get expenseAddRecord;

  /// No description provided for @expenseEditRecord.
  ///
  /// In en, this message translates to:
  /// **'Edit Record'**
  String get expenseEditRecord;

  /// No description provided for @expenseRecordSaved.
  ///
  /// In en, this message translates to:
  /// **'Record saved'**
  String get expenseRecordSaved;

  /// No description provided for @expenseRecordUpdated.
  ///
  /// In en, this message translates to:
  /// **'Record updated'**
  String get expenseRecordUpdated;

  /// No description provided for @expenseTypeExpense.
  ///
  /// In en, this message translates to:
  /// **'Expense'**
  String get expenseTypeExpense;

  /// No description provided for @expenseTypeIncome.
  ///
  /// In en, this message translates to:
  /// **'Income'**
  String get expenseTypeIncome;

  /// No description provided for @expenseAmount.
  ///
  /// In en, this message translates to:
  /// **'Amount'**
  String get expenseAmount;

  /// No description provided for @expenseDescription.
  ///
  /// In en, this message translates to:
  /// **'Description'**
  String get expenseDescription;

  /// No description provided for @expenseDescriptionHint.
  ///
  /// In en, this message translates to:
  /// **'Lunch, taxi, salary...'**
  String get expenseDescriptionHint;

  /// No description provided for @expenseNotes.
  ///
  /// In en, this message translates to:
  /// **'Notes'**
  String get expenseNotes;

  /// No description provided for @expenseNotesHint.
  ///
  /// In en, this message translates to:
  /// **'Optional details'**
  String get expenseNotesHint;

  /// No description provided for @expenseCategory.
  ///
  /// In en, this message translates to:
  /// **'Category'**
  String get expenseCategory;

  /// No description provided for @expenseDate.
  ///
  /// In en, this message translates to:
  /// **'Date'**
  String get expenseDate;

  /// No description provided for @expenseSaveRecord.
  ///
  /// In en, this message translates to:
  /// **'Save Record'**
  String get expenseSaveRecord;

  /// No description provided for @expenseSaveChanges.
  ///
  /// In en, this message translates to:
  /// **'Save Changes'**
  String get expenseSaveChanges;

  /// No description provided for @expenseSelectCategory.
  ///
  /// In en, this message translates to:
  /// **'Select Category'**
  String get expenseSelectCategory;

  /// No description provided for @expenseRecordsCount.
  ///
  /// In en, this message translates to:
  /// **'{count} records'**
  String expenseRecordsCount(Object count);

  /// No description provided for @expenseInvalidAmount.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid amount'**
  String get expenseInvalidAmount;

  /// No description provided for @expenseConfirmExpenseTitle.
  ///
  /// In en, this message translates to:
  /// **'Expense Recorded'**
  String get expenseConfirmExpenseTitle;

  /// No description provided for @expenseConfirmIncomeTitle.
  ///
  /// In en, this message translates to:
  /// **'Income Recorded'**
  String get expenseConfirmIncomeTitle;

  /// No description provided for @expenseTapEditAmount.
  ///
  /// In en, this message translates to:
  /// **'Tap to edit amount'**
  String get expenseTapEditAmount;

  /// No description provided for @expenseNoDescription.
  ///
  /// In en, this message translates to:
  /// **'No description'**
  String get expenseNoDescription;

  /// No description provided for @expenseEditAmount.
  ///
  /// In en, this message translates to:
  /// **'Edit Amount'**
  String get expenseEditAmount;

  /// No description provided for @expenseAutoSaved.
  ///
  /// In en, this message translates to:
  /// **'Auto saved'**
  String get expenseAutoSaved;

  /// No description provided for @expenseCategoryFood.
  ///
  /// In en, this message translates to:
  /// **'Food'**
  String get expenseCategoryFood;

  /// No description provided for @expenseCategoryTransport.
  ///
  /// In en, this message translates to:
  /// **'Transport'**
  String get expenseCategoryTransport;

  /// No description provided for @expenseCategoryShopping.
  ///
  /// In en, this message translates to:
  /// **'Shopping'**
  String get expenseCategoryShopping;

  /// No description provided for @expenseCategoryHousing.
  ///
  /// In en, this message translates to:
  /// **'Housing'**
  String get expenseCategoryHousing;

  /// No description provided for @expenseCategoryEntertainment.
  ///
  /// In en, this message translates to:
  /// **'Entertainment'**
  String get expenseCategoryEntertainment;

  /// No description provided for @expenseCategoryHealth.
  ///
  /// In en, this message translates to:
  /// **'Health'**
  String get expenseCategoryHealth;

  /// No description provided for @expenseCategoryEducation.
  ///
  /// In en, this message translates to:
  /// **'Education'**
  String get expenseCategoryEducation;

  /// No description provided for @expenseCategoryTravel.
  ///
  /// In en, this message translates to:
  /// **'Travel'**
  String get expenseCategoryTravel;

  /// No description provided for @expenseCategoryUtilities.
  ///
  /// In en, this message translates to:
  /// **'Utilities'**
  String get expenseCategoryUtilities;

  /// No description provided for @expenseCategorySalary.
  ///
  /// In en, this message translates to:
  /// **'Salary'**
  String get expenseCategorySalary;

  /// No description provided for @expenseCategoryInvestment.
  ///
  /// In en, this message translates to:
  /// **'Investment'**
  String get expenseCategoryInvestment;

  /// No description provided for @expenseCategoryOther.
  ///
  /// In en, this message translates to:
  /// **'Other'**
  String get expenseCategoryOther;

  /// No description provided for @journalTab.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get journalTab;

  /// No description provided for @activityTab.
  ///
  /// In en, this message translates to:
  /// **'Date'**
  String get activityTab;

  /// No description provided for @journalEmpty.
  ///
  /// In en, this message translates to:
  /// **'No journal entries'**
  String get journalEmpty;

  /// No description provided for @journalHint.
  ///
  /// In en, this message translates to:
  /// **'Long press mic to record your journal'**
  String get journalHint;

  /// No description provided for @journalTitle.
  ///
  /// In en, this message translates to:
  /// **'Daily Journal'**
  String get journalTitle;

  /// No description provided for @journalEditTitle.
  ///
  /// In en, this message translates to:
  /// **'Edit Journal'**
  String get journalEditTitle;

  /// No description provided for @journalSaveButton.
  ///
  /// In en, this message translates to:
  /// **'Save Journal'**
  String get journalSaveButton;

  /// No description provided for @moodPickerTitle.
  ///
  /// In en, this message translates to:
  /// **'How are you feeling?'**
  String get moodPickerTitle;

  /// No description provided for @moodHappy.
  ///
  /// In en, this message translates to:
  /// **'Happy'**
  String get moodHappy;

  /// No description provided for @moodExcited.
  ///
  /// In en, this message translates to:
  /// **'Excited'**
  String get moodExcited;

  /// No description provided for @moodGrateful.
  ///
  /// In en, this message translates to:
  /// **'Grateful'**
  String get moodGrateful;

  /// No description provided for @moodCalm.
  ///
  /// In en, this message translates to:
  /// **'Calm'**
  String get moodCalm;

  /// No description provided for @moodMeh.
  ///
  /// In en, this message translates to:
  /// **'Meh'**
  String get moodMeh;

  /// No description provided for @moodTired.
  ///
  /// In en, this message translates to:
  /// **'Tired'**
  String get moodTired;

  /// No description provided for @moodAnxious.
  ///
  /// In en, this message translates to:
  /// **'Anxious'**
  String get moodAnxious;

  /// No description provided for @moodSad.
  ///
  /// In en, this message translates to:
  /// **'Sad'**
  String get moodSad;

  /// No description provided for @addMood.
  ///
  /// In en, this message translates to:
  /// **'Add mood'**
  String get addMood;

  /// No description provided for @journalDetailTitle.
  ///
  /// In en, this message translates to:
  /// **'Note Detail'**
  String get journalDetailTitle;

  /// No description provided for @detailTabText.
  ///
  /// In en, this message translates to:
  /// **'Text & Photos'**
  String get detailTabText;

  /// No description provided for @detailTabAudio.
  ///
  /// In en, this message translates to:
  /// **'Audio'**
  String get detailTabAudio;

  /// No description provided for @detailTabMood.
  ///
  /// In en, this message translates to:
  /// **'Mood'**
  String get detailTabMood;

  /// No description provided for @writeSomething.
  ///
  /// In en, this message translates to:
  /// **'Write something...'**
  String get writeSomething;

  /// No description provided for @cameraLabel.
  ///
  /// In en, this message translates to:
  /// **'Camera'**
  String get cameraLabel;

  /// No description provided for @selectPhoto.
  ///
  /// In en, this message translates to:
  /// **'Choose Photo'**
  String get selectPhoto;

  /// No description provided for @stopRecording.
  ///
  /// In en, this message translates to:
  /// **'Stop'**
  String get stopRecording;

  /// No description provided for @addRecording.
  ///
  /// In en, this message translates to:
  /// **'Record'**
  String get addRecording;

  /// No description provided for @noAudioYet.
  ///
  /// In en, this message translates to:
  /// **'No audio yet'**
  String get noAudioYet;

  /// No description provided for @noPhotoYet.
  ///
  /// In en, this message translates to:
  /// **'No photos yet'**
  String get noPhotoYet;

  /// No description provided for @saveContentBtn.
  ///
  /// In en, this message translates to:
  /// **'Save Text'**
  String get saveContentBtn;

  /// No description provided for @savingContent.
  ///
  /// In en, this message translates to:
  /// **'Saving'**
  String get savingContent;

  /// No description provided for @contentNotEmpty.
  ///
  /// In en, this message translates to:
  /// **'Content cannot be empty'**
  String get contentNotEmpty;

  /// No description provided for @contentSaved.
  ///
  /// In en, this message translates to:
  /// **'Text saved'**
  String get contentSaved;

  /// No description provided for @moodUpdated.
  ///
  /// In en, this message translates to:
  /// **'Mood updated'**
  String get moodUpdated;

  /// No description provided for @saveFailedWith.
  ///
  /// In en, this message translates to:
  /// **'Save failed'**
  String get saveFailedWith;

  /// No description provided for @photoLabel.
  ///
  /// In en, this message translates to:
  /// **'Photo'**
  String get photoLabel;

  /// No description provided for @recordingLabel.
  ///
  /// In en, this message translates to:
  /// **'Recording'**
  String get recordingLabel;

  /// No description provided for @photoAdded.
  ///
  /// In en, this message translates to:
  /// **'Photo added'**
  String get photoAdded;

  /// No description provided for @photoAddFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to add photo, please try again'**
  String get photoAddFailed;

  /// No description provided for @photoDeleted.
  ///
  /// In en, this message translates to:
  /// **'Photo deleted'**
  String get photoDeleted;

  /// No description provided for @recordingAdded.
  ///
  /// In en, this message translates to:
  /// **'Recording added'**
  String get recordingAdded;

  /// No description provided for @recordingDeleted.
  ///
  /// In en, this message translates to:
  /// **'Recording deleted'**
  String get recordingDeleted;

  /// No description provided for @recordStartFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to start recording, please try again'**
  String get recordStartFailed;

  /// No description provided for @recordingSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to save recording, please try again'**
  String get recordingSaveFailed;

  /// No description provided for @micPermissionRequired.
  ///
  /// In en, this message translates to:
  /// **'Microphone permission required to record'**
  String get micPermissionRequired;

  /// No description provided for @imageSavedToPhotos.
  ///
  /// In en, this message translates to:
  /// **'Saved to Photos'**
  String get imageSavedToPhotos;

  /// No description provided for @savePhotoFailed.
  ///
  /// In en, this message translates to:
  /// **'Save failed'**
  String get savePhotoFailed;

  /// No description provided for @playFailedWith.
  ///
  /// In en, this message translates to:
  /// **'Playback failed'**
  String get playFailedWith;

  /// No description provided for @imageViewerLabel.
  ///
  /// In en, this message translates to:
  /// **'View image'**
  String get imageViewerLabel;

  /// No description provided for @voiceInputSemantic.
  ///
  /// In en, this message translates to:
  /// **'Voice input'**
  String get voiceInputSemantic;

  /// No description provided for @searchHint.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get searchHint;

  /// No description provided for @filterSearch.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get filterSearch;

  /// No description provided for @filterContentTitle.
  ///
  /// In en, this message translates to:
  /// **'Filter by content'**
  String get filterContentTitle;

  /// No description provided for @filterByMood.
  ///
  /// In en, this message translates to:
  /// **'By mood'**
  String get filterByMood;

  /// No description provided for @filterByImage.
  ///
  /// In en, this message translates to:
  /// **'With photos'**
  String get filterByImage;

  /// No description provided for @filterByAudio.
  ///
  /// In en, this message translates to:
  /// **'With audio'**
  String get filterByAudio;

  /// No description provided for @filterByFavorite.
  ///
  /// In en, this message translates to:
  /// **'Favorites'**
  String get filterByFavorite;

  /// No description provided for @editAction.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get editAction;

  /// No description provided for @favoriteAction.
  ///
  /// In en, this message translates to:
  /// **'Favorite'**
  String get favoriteAction;

  /// No description provided for @unfavoriteAction.
  ///
  /// In en, this message translates to:
  /// **'Unfavorite'**
  String get unfavoriteAction;

  /// No description provided for @favoriteAdded.
  ///
  /// In en, this message translates to:
  /// **'Added to favorites'**
  String get favoriteAdded;

  /// No description provided for @favoriteRemoved.
  ///
  /// In en, this message translates to:
  /// **'Removed from favorites'**
  String get favoriteRemoved;

  /// No description provided for @noteRecordSaveFailedRetry.
  ///
  /// In en, this message translates to:
  /// **'Save failed, please try again'**
  String get noteRecordSaveFailedRetry;

  /// No description provided for @voiceProcessingFinal.
  ///
  /// In en, this message translates to:
  /// **'Processing final result...'**
  String get voiceProcessingFinal;

  /// No description provided for @voiceCancelHint.
  ///
  /// In en, this message translates to:
  /// **'Release to cancel'**
  String get voiceCancelHint;

  /// No description provided for @voiceListeningHint.
  ///
  /// In en, this message translates to:
  /// **'Listening, release to finish'**
  String get voiceListeningHint;

  /// No description provided for @voiceError.
  ///
  /// In en, this message translates to:
  /// **'Recognition failed'**
  String get voiceError;

  /// No description provided for @voiceCancelled.
  ///
  /// In en, this message translates to:
  /// **'Cancelled'**
  String get voiceCancelled;

  /// No description provided for @voiceHearing.
  ///
  /// In en, this message translates to:
  /// **'Listening'**
  String get voiceHearing;

  /// No description provided for @voiceMoveBack.
  ///
  /// In en, this message translates to:
  /// **'Slide back to continue'**
  String get voiceMoveBack;

  /// No description provided for @voiceRemainingSec.
  ///
  /// In en, this message translates to:
  /// **'{sec} sec remaining'**
  String voiceRemainingSec(Object sec);

  /// No description provided for @voiceReleaseHint.
  ///
  /// In en, this message translates to:
  /// **'Release to create'**
  String get voiceReleaseHint;

  /// No description provided for @filterLabel.
  ///
  /// In en, this message translates to:
  /// **'Filter'**
  String get filterLabel;

  /// No description provided for @notesLabel.
  ///
  /// In en, this message translates to:
  /// **'Notes'**
  String get notesLabel;

  /// No description provided for @journalLabel.
  ///
  /// In en, this message translates to:
  /// **'Journal'**
  String get journalLabel;

  /// No description provided for @activityLabel.
  ///
  /// In en, this message translates to:
  /// **'Activity'**
  String get activityLabel;

  /// No description provided for @todayLabel.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get todayLabel;

  /// No description provided for @yesterdayLabel.
  ///
  /// In en, this message translates to:
  /// **'Yesterday'**
  String get yesterdayLabel;

  /// No description provided for @journalCount.
  ///
  /// In en, this message translates to:
  /// **'{count} entries'**
  String journalCount(num count);

  /// No description provided for @imageCountLabel.
  ///
  /// In en, this message translates to:
  /// **'{count} photos'**
  String imageCountLabel(Object count);

  /// No description provided for @audioCountLabel.
  ///
  /// In en, this message translates to:
  /// **'{count} recordings'**
  String audioCountLabel(Object count);

  /// No description provided for @monthJanuary.
  ///
  /// In en, this message translates to:
  /// **'January'**
  String get monthJanuary;

  /// No description provided for @monthFebruary.
  ///
  /// In en, this message translates to:
  /// **'February'**
  String get monthFebruary;

  /// No description provided for @monthMarch.
  ///
  /// In en, this message translates to:
  /// **'March'**
  String get monthMarch;

  /// No description provided for @monthApril.
  ///
  /// In en, this message translates to:
  /// **'April'**
  String get monthApril;

  /// No description provided for @monthMay.
  ///
  /// In en, this message translates to:
  /// **'May'**
  String get monthMay;

  /// No description provided for @monthJune.
  ///
  /// In en, this message translates to:
  /// **'June'**
  String get monthJune;

  /// No description provided for @monthJuly.
  ///
  /// In en, this message translates to:
  /// **'July'**
  String get monthJuly;

  /// No description provided for @monthAugust.
  ///
  /// In en, this message translates to:
  /// **'August'**
  String get monthAugust;

  /// No description provided for @monthSeptember.
  ///
  /// In en, this message translates to:
  /// **'September'**
  String get monthSeptember;

  /// No description provided for @monthOctober.
  ///
  /// In en, this message translates to:
  /// **'October'**
  String get monthOctober;

  /// No description provided for @monthNovember.
  ///
  /// In en, this message translates to:
  /// **'November'**
  String get monthNovember;

  /// No description provided for @monthDecember.
  ///
  /// In en, this message translates to:
  /// **'December'**
  String get monthDecember;

  /// No description provided for @yearMonthFormat.
  ///
  /// In en, this message translates to:
  /// **'{month} {year}'**
  String yearMonthFormat(Object month, Object year);

  /// No description provided for @noNotesToday.
  ///
  /// In en, this message translates to:
  /// **'No notes today'**
  String get noNotesToday;

  /// No description provided for @noNotesForDate.
  ///
  /// In en, this message translates to:
  /// **'No notes for {date}'**
  String noNotesForDate(Object date);

  /// No description provided for @noNotesRecorded.
  ///
  /// In en, this message translates to:
  /// **'No notes were recorded on this day'**
  String get noNotesRecorded;

  /// No description provided for @monthDayFormat.
  ///
  /// In en, this message translates to:
  /// **'{month}/{day}'**
  String monthDayFormat(Object day, Object month);

  /// No description provided for @yearMonthDayFormat.
  ///
  /// In en, this message translates to:
  /// **'{month}/{day}/{year}'**
  String yearMonthDayFormat(Object day, Object month, Object year);

  /// No description provided for @nothingScheduledToday.
  ///
  /// In en, this message translates to:
  /// **'Nothing scheduled today'**
  String get nothingScheduledToday;

  /// No description provided for @nothingScheduledDay.
  ///
  /// In en, this message translates to:
  /// **'Nothing scheduled this day'**
  String get nothingScheduledDay;

  /// No description provided for @freeTimeHint.
  ///
  /// In en, this message translates to:
  /// **'Enjoy your free time ✨'**
  String get freeTimeHint;

  /// No description provided for @dueToday.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get dueToday;

  /// No description provided for @calendarLabel.
  ///
  /// In en, this message translates to:
  /// **'Calendar'**
  String get calendarLabel;

  /// No description provided for @heatmapExpense.
  ///
  /// In en, this message translates to:
  /// **'Spending Heat · {month}'**
  String heatmapExpense(Object month);

  /// No description provided for @heatmapLow.
  ///
  /// In en, this message translates to:
  /// **'Low'**
  String get heatmapLow;

  /// No description provided for @heatmapHigh.
  ///
  /// In en, this message translates to:
  /// **'High'**
  String get heatmapHigh;

  /// No description provided for @dayExpenseFormat.
  ///
  /// In en, this message translates to:
  /// **'Day {day}'**
  String dayExpenseFormat(Object day);

  /// No description provided for @dayExpenseTodayFormat.
  ///
  /// In en, this message translates to:
  /// **'Today · Day {day}'**
  String dayExpenseTodayFormat(Object day);

  /// No description provided for @transactionCount.
  ///
  /// In en, this message translates to:
  /// **'{count} txn{cats}'**
  String transactionCount(Object cats, Object count);

  /// No description provided for @categoryShareTitle.
  ///
  /// In en, this message translates to:
  /// **'Category Share'**
  String get categoryShareTitle;

  /// No description provided for @noExpenseThisMonth.
  ///
  /// In en, this message translates to:
  /// **'No expenses this month'**
  String get noExpenseThisMonth;

  /// No description provided for @noIncomeThisMonth.
  ///
  /// In en, this message translates to:
  /// **'No income this month'**
  String get noIncomeThisMonth;

  /// No description provided for @totalCategories.
  ///
  /// In en, this message translates to:
  /// **'{count} categories'**
  String totalCategories(Object count);

  /// No description provided for @collapseLabel.
  ///
  /// In en, this message translates to:
  /// **'Collapse'**
  String get collapseLabel;

  /// No description provided for @expandAllCategories.
  ///
  /// In en, this message translates to:
  /// **'Show all {count} categories'**
  String expandAllCategories(Object count);

  /// No description provided for @expenseLabel.
  ///
  /// In en, this message translates to:
  /// **'Expense'**
  String get expenseLabel;

  /// No description provided for @incomeLabel.
  ///
  /// In en, this message translates to:
  /// **'Income'**
  String get incomeLabel;

  /// No description provided for @incomeTotalFormat.
  ///
  /// In en, this message translates to:
  /// **' · Income ¥{amount}'**
  String incomeTotalFormat(Object amount);

  /// No description provided for @expenseTotalFormat.
  ///
  /// In en, this message translates to:
  /// **'Expense ¥{amount}{income}'**
  String expenseTotalFormat(Object amount, Object income);

  /// No description provided for @polishChip.
  ///
  /// In en, this message translates to:
  /// **'AI Polish'**
  String get polishChip;

  /// No description provided for @polishPolishing.
  ///
  /// In en, this message translates to:
  /// **'Polishing…'**
  String get polishPolishing;

  /// No description provided for @polishPickerTitle.
  ///
  /// In en, this message translates to:
  /// **'Choose polish level'**
  String get polishPickerTitle;

  /// No description provided for @polishLightTitle.
  ///
  /// In en, this message translates to:
  /// **'Light tidy'**
  String get polishLightTitle;

  /// No description provided for @polishLightDesc.
  ///
  /// In en, this message translates to:
  /// **'Remove fillers and slips, fix typos, keep your words'**
  String get polishLightDesc;

  /// No description provided for @polishDeepTitle.
  ///
  /// In en, this message translates to:
  /// **'Deep rewrite'**
  String get polishDeepTitle;

  /// No description provided for @polishDeepDesc.
  ///
  /// In en, this message translates to:
  /// **'Reorder logic, merge sentences, smoother written style'**
  String get polishDeepDesc;

  /// No description provided for @polishDone.
  ///
  /// In en, this message translates to:
  /// **'Polished'**
  String get polishDone;

  /// No description provided for @polishFailed.
  ///
  /// In en, this message translates to:
  /// **'Polish failed, please retry'**
  String get polishFailed;

  /// No description provided for @polishEmpty.
  ///
  /// In en, this message translates to:
  /// **'Type something first to polish'**
  String get polishEmpty;

  /// No description provided for @polishUndo.
  ///
  /// In en, this message translates to:
  /// **'Undo polish'**
  String get polishUndo;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'es', 'ja', 'zh'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'es':
      return AppLocalizationsEs();
    case 'ja':
      return AppLocalizationsJa();
    case 'zh':
      return AppLocalizationsZh();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
