import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'core/config/app_config.dart';
import 'core/theme/app_theme.dart';
import 'features/home/home_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(url: AppConfig.supabaseUrl, anonKey: AppConfig.supabaseAnonKey);
  await MobileAds.instance.initialize();
  runApp(const ProviderScope(child: ProMaxApp()));
}

class ProMaxApp extends StatelessWidget {
  const ProMaxApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: AppConfig.appName,
        theme: buildTheme(),
        debugShowCheckedModeBanner: false,
        home: const HomeScreen(), // gate with an auth screen in production
      );
}
