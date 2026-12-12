import 'package:flutter/widgets.dart';
import '../data/doc_repository.dart';
import '../data/settings_store.dart';

class AppDeps {
  const AppDeps(this.repo, this.settings);
  final DocRepository repo;
  final SettingsStore settings;
}

/// Cấp các phụ thuộc (repository, settings) cho cây widget.
class AppScope extends InheritedWidget {
  const AppScope({super.key, required this.deps, required super.child});
  final AppDeps deps;

  static AppDeps of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()!.deps;

  @override
  bool updateShouldNotify(AppScope old) => deps != old.deps;
}
