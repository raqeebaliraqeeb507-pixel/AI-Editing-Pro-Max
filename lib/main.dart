import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:purchases_flutter/purchases_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'core/config/app_config.dart';
import 'core/theme/app_theme.dart';
import 'data/models/template.dart';
import 'features/editor/editor_screen.dart';
import 'features/editor/models/timeline.dart';
import 'features/home/home_screen.dart';
import 'features/paywall/paywall_screen.dart';
import 'features/templates/template_creator_screen.dart';
import 'features/templates/template_use_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  String? bootError;
  try {
    await Supabase.initialize(url: AppConfig.supabaseUrl, anonKey: AppConfig.supabaseAnonKey);
    final auth = Supabase.instance.client.auth;
    // Anonymous account => the 2 free trial exports work from first launch.
    // Enable "Anonymous sign-ins" in Supabase Auth settings. Upgrade to
    // email/Google login later with auth.updateUser / linkIdentity.
    if (auth.currentSession == null) await auth.signInAnonymously();
    if (AppConfig.revenueCatKey.isNotEmpty) {
      await Purchases.configure(PurchasesConfiguration(AppConfig.revenueCatKey)
        ..appUserID = auth.currentUser?.id);
    }
  } catch (e) {
    bootError = '$e';
  }
  runApp(ProviderScope(child: ProMaxApp(bootError: bootError)));
}

class ProMaxApp extends StatelessWidget {
  final String? bootError;
  const ProMaxApp({super.key, this.bootError});

  Route<dynamic>? _route(RouteSettings s) {
    switch (s.name) {
      case '/editor':
        return MaterialPageRoute(builder: (_) => EditorScreen(project: s.arguments as Project?));
      case '/template-create':
        return MaterialPageRoute(builder: (_) => TemplateCreatorScreen(project: s.arguments as Project));
      case '/template-fill':
        return MaterialPageRoute(builder: (_) => TemplateUseScreen(template: s.arguments as VideoTemplate));
      case '/paywall':
        return MaterialPageRoute(fullscreenDialog: true, builder: (_) => const PaywallScreen());
    }
    return null;
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: AppConfig.appName,
        theme: buildTheme(),
        debugShowCheckedModeBanner: false,
        onGenerateRoute: _route,
        home: bootError == null
            ? const HomeScreen()
            : Scaffold(
                body: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      'The app could not start.\n\n$bootError\n\n'
                      'Check SUPABASE_URL and SUPABASE_ANON_KEY (build secrets) and that anonymous sign-ins are enabled.',
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              ),
      );
}
