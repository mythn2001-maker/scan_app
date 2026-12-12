import 'package:flutter/material.dart';
import 'data/app_database.dart';
import 'data/doc_repository.dart';
import 'data/settings_store.dart';
import 'state/app_scope.dart';
import 'ui/home_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final adb = await AppDatabase.open();
  final repo = DocRepository(adb);
  final settings = await SettingsStore.load();
  await repo.purgeOldTrash();
  runApp(AppScope(deps: AppDeps(repo, settings), child: const ScanApp()));
}

class ScanApp extends StatelessWidget {
  const ScanApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Scan tài liệu',
      debugShowCheckedModeBanner: false,
      themeMode: ThemeMode.system,
      theme: ThemeData(useMaterial3: true, colorSchemeSeed: Colors.teal),
      darkTheme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: Colors.teal,
        brightness: Brightness.dark,
      ),
      home: const HomePage(),
    );
  }
}
