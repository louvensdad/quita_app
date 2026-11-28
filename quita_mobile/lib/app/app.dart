import 'package:material_ui/material_ui.dart';

import '../data/app_state.dart';
import '../features/entry/onboarding_page.dart';
import '../features/entry/splash.dart';
import 'shell.dart';
import 'theme.dart';

/// Acesso ao estado do app em qualquer widget, com reconstrução quando ele muda.
class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child}) : super(notifier: state);
  static AppState of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;
  static AppState read(BuildContext context) => context.getInheritedWidgetOfExactType<AppScope>()!.notifier!;
}

class QuitaApp extends StatelessWidget {
  const QuitaApp({super.key, required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) => AppScope(
        state: state,
        child: ListenableBuilder(
          listenable: state,
          builder: (context, _) => MaterialApp(
            title: 'Quita',
            debugShowCheckedModeBanner: false,
            theme: buildTheme(Brightness.light),
            darkTheme: buildTheme(Brightness.dark),
            themeMode: state.themeMode,
            themeAnimationDuration: QMotion.normal,
            locale: const Locale('pt', 'BR'),
            supportedLocales: const [Locale('pt', 'BR')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            home: !state.loaded
                ? const SplashPage()
                : !state.onboarded
                    ? const OnboardingFlow()
                    : const Shell(),
          ),
        ),
      );
}
