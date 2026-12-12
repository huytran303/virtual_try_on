import 'package:flutter/material.dart';

import 'app_state.dart';
import 'theme.dart';
import 'screens/catalog.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  app = AppState();
  await app.restore();
  runApp(const TryOnApp());
}

class TryOnApp extends StatelessWidget {
  const TryOnApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Mặc Ổn Không?',
      debugShowCheckedModeBanner: false,
      theme: studioTheme(),
      home: const CatalogScreen(),
    );
  }
}
