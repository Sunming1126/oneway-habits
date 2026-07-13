import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:firebase_core/firebase_core.dart';
import 'firebase_options.dart';
import 'l10n/app_localizations.dart';
import 'core/constants/app_theme.dart';
import 'core/locale/locale_service.dart';
import 'data/services/cloud_service.dart';
import 'data/services/session_service.dart';
import 'data/services/notification_service.dart';
import 'data/services/theme_service.dart';
import 'data/services/quota_service.dart';
import 'data/services/subscription_manager.dart';
import 'data/services/lock_screen_live_activity_service.dart';
import 'presentation/screens/main_shell.dart';
import 'presentation/screens/auth/welcome_screen.dart';
import 'presentation/screens/auth/onboarding_welcome_screen.dart';
import 'presentation/widgets/keyboard_dismiss_scope.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);
  // 新独立 app：iOS 后端指向独立的 habits.onesay.top 实例（8023），
  // 与原 onesay.top（8013，原 iOS app）物理隔离、数据不混。
  // 仍可用 --dart-define=ONESAY_IOS_API_BASE_URL=... 临时覆盖（如切沙箱）。
  const iosApiBaseUrl = String.fromEnvironment(
    'ONESAY_IOS_API_BASE_URL',
    defaultValue: 'https://habits.onesay.top',
  );
  CloudService.instance.configure(
    baseUrl: defaultTargetPlatform == TargetPlatform.iOS
        ? iosApiBaseUrl
        : 'http://43.173.103.77/chatbill',
    apiKey: '',
  );
  await LocaleService.instance.init();
  await ThemeService.instance.init();
  await SessionService.instance.init();

  await LockScreenLiveActivityService.instance.init();

  runApp(const ChatBillApp());

  // These services are not required to paint the first usable frame. Starting
  // them after that frame keeps a real cold launch responsive while preserving
  // their normal startup behavior.
  WidgetsBinding.instance.addPostFrameCallback((_) {
    unawaited(_initializeDeferredServices());
  });
}

Future<void> _initializeDeferredServices() async {
  final quota = _runDeferredInit('quota', QuotaService.instance.init);
  final notifications = _runDeferredInit(
    'notifications',
    NotificationService.instance.init,
  );

  await Future.wait([quota, notifications]);

  await Future.wait([
    _runDeferredInit('subscriptions', SubscriptionManager.instance.init),
    _runDeferredInit(
      'notification reschedule',
      NotificationService.instance.rescheduleAllFromDatabase,
    ),
  ]);
}

Future<void> _runDeferredInit(
  String name,
  Future<void> Function() initialize,
) async {
  try {
    await initialize();
  } catch (error, stackTrace) {
    debugPrint('[Startup] Deferred $name initialization failed: $error');
    debugPrintStack(stackTrace: stackTrace);
  }
}

class ChatBillApp extends StatefulWidget {
  const ChatBillApp({super.key});

  @override
  State<ChatBillApp> createState() => _ChatBillAppState();
}

class _ChatBillAppState extends State<ChatBillApp> {
  bool _checkedOnboarding = false;
  bool _shouldShowOnboarding = false;

  @override
  void initState() {
    super.initState();
    LocaleService.instance.addListener(_onLocaleChanged);
    _checkOnboarding();
  }

  Future<void> _checkOnboarding() async {
    final prefs = await SharedPreferences.getInstance();
    final hasShown = prefs.getBool('has_shown_onboarding_welcome_v1') ?? false;
    final isLoggedIn = SessionService.instance.isLoggedIn;

    setState(() {
      _shouldShowOnboarding = !hasShown && !isLoggedIn;
      _checkedOnboarding = true;
    });
  }

  @override
  void dispose() {
    LocaleService.instance.removeListener(_onLocaleChanged);
    super.dispose();
  }

  void _onLocaleChanged() => setState(() {});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        ThemeService.instance,
        LocaleService.instance,
      ]),
      builder: (context, _) {
        return MaterialApp(
          title: 'OneSay: Voice Memo',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light,
          builder: (context, child) =>
              KeyboardDismissScope(child: child ?? const SizedBox.shrink()),
          locale: LocaleService.instance.locale,
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          routes: {
            '/main': (_) => const MainShell(),
            '/welcome': (_) => const WelcomeScreen(),
          },
          home: !_checkedOnboarding
              ? const Scaffold(body: Center(child: CircularProgressIndicator()))
              : (_shouldShowOnboarding
                    ? const OnboardingWelcomeScreen()
                    : MainShell(
                        key: ValueKey(
                          LocaleService.instance.locale.languageCode,
                        ),
                      )),
        );
      },
    );
  }
}
