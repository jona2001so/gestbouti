import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';
import 'dart:async';
import 'providers/auth_provider.dart';
import 'providers/settings_provider.dart';
import 'providers/sync_provider.dart';
import 'providers/subscription_provider.dart';
import 'l10n/app_localizations.dart';
import 'l10n/locale_provider.dart';
import 'theme/app_theme.dart';
import 'screens/home_screen.dart';
import 'screens/subscription/force_subscription_screen.dart';
import 'screens/auth/reset_password_screen.dart';
import 'screens/auth/forgot_password_screen.dart';
import 'screens/settings/change_password_screen.dart';
import 'screens/landing/landing_screen.dart';
import 'util/browser_url.dart';

class GestBoutiqueApp extends StatelessWidget {
  const GestBoutiqueApp({super.key});

  @override
  Widget build(BuildContext context) {
    final isDarkMode = context.select<SettingsProvider, bool>(
      (s) => s.isDarkMode,
    );
    final locale = context.watch<LocaleProvider>().locale;
    final auth = context.watch<AuthProvider>();
    final sub = context.watch<SubscriptionProvider>();

    final resetToken = _getResetTokenFromURL();

    Widget home;
    if (resetToken != null) {
      home = ResetPasswordScreen(token: resetToken);
    } else if (auth.status == AuthStatus.authenticated) {
      // Verrou d'abonnement : expiré (et état chargé) => écran bloquant.
      // Tant que l'état n'est pas chargé (connexion, bascule de compte),
      // on ne bloque pas pour éviter un flash injustifié.
      home = (sub.isInitialized && !sub.isActive)
          ? const ForceSubscriptionScreen()
          : _AuthenticatedArea();
    } else {
      home = const LandingScreen();
    }

    return MaterialApp(
      title: 'Gest-Boutique',
      debugShowCheckedModeBanner: false,
      locale: locale,
      supportedLocales: const [Locale('fr'), Locale('en')],
      localizationsDelegates: const [
        AppLocalizationsDelegate(),
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: isDarkMode ? ThemeMode.dark : ThemeMode.light,
      home: _AppLifecycleWrapper(child: home),
      routes: {
        '/home': (context) => const HomeScreen(),
        '/change-password': (context) => const ChangePasswordScreen(),
        '/forgot-password': (context) => const ForgotPasswordScreen(),
      },
    );
  }

  String? _getResetTokenFromURL() {
    if (!kIsWeb) return null;
    try {
      final base = browserUrl;
      debugPrint('[reset-password] URL = $base | fragment = ${base.fragment}');

      // Format 1 : fragment (#/reset-password?token=...)
      final fragment = base.fragment;
      if (fragment.contains('reset-password')) {
        final tok = Uri.tryParse(fragment)?.queryParameters['token'];
        if (tok != null && tok.isNotEmpty) return tok;
      }

      // Format 2 : chemin de l'URL (/reset-password?token=...)
      if (base.path.contains('reset-password')) {
        final tok = base.queryParameters['token'];
        if (tok != null && tok.isNotEmpty) return tok;
      }

      // Format 3 : recherche brute du jeton dans toute l'URL
      final idx = base.toString().indexOf('token=');
      if (idx != -1) {
        var tok = base.toString().substring(idx + 6);
        final amp = tok.indexOf('&');
        if (amp != -1) tok = tok.substring(0, amp);
        if (tok.isNotEmpty) return Uri.decodeComponent(tok);
      }
      return null;
    } catch (_) {
      return null;
    }
  }
}

class _AuthenticatedArea extends StatefulWidget {
  @override
  State<_AuthenticatedArea> createState() => _AuthenticatedAreaState();
}

class _AuthenticatedAreaState extends State<_AuthenticatedArea> {
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
  }

  @override
  Widget build(BuildContext context) {
    return const HomeScreen();
  }
}

class _AppLifecycleWrapper extends StatefulWidget {
  final Widget child;
  const _AppLifecycleWrapper({required this.child});

  @override
  State<_AppLifecycleWrapper> createState() => _AppLifecycleWrapperState();
}

class _AppLifecycleWrapperState extends State<_AppLifecycleWrapper>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed || !mounted) return;
    final sync = context.read<SyncProvider>();
    unawaited(sync.triggerSync());
  }

  @override
  Widget build(BuildContext context) => widget.child;
}