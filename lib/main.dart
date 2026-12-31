import 'package:material_ui/material_ui.dart';

import 'screens/home.dart';
import 'store.dart';
import 'ui.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Store.instance.load();
  runApp(const ChessApp());
}

class ChessApp extends StatelessWidget {
  const ChessApp({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Store.instance,
    builder: (context, _) {
      final s = Store.instance;
      return MaterialApp(
        // Цвета Palette читаются при построении: смена темы пересоздаёт экраны с главной.
        key: ValueKey(s.lightTheme),
        title: 'GMSigma',
        debugShowCheckedModeBanner: false,
        theme: _theme(s.lightTheme, s.animations),
        home: const HomeScreen(),
      );
    },
  );
}

// Тема пересобирается только при смене настроек, а не на каждое сохранение прогресса.
(bool, bool)? _themeKey;
ThemeData? _themeCache;

ThemeData _theme(bool light, bool animations) {
  if (_themeKey == (light, animations)) return _themeCache!;
  Palette.light = light;
  final theme = buildTheme();
  _themeKey = (light, animations);
  return _themeCache = animations
      ? theme
      : theme.copyWith(
          pageTransitionsTheme: const PageTransitionsTheme(
            builders: {TargetPlatform.android: _NoTransition(), TargetPlatform.iOS: _NoTransition()},
          ),
        );
}

class _NoTransition extends PageTransitionsBuilder {
  const _NoTransition();
  @override
  Widget buildTransitions<T>(PageRoute<T> route, BuildContext c, Animation<double> a, Animation<double> b, Widget child) =>
      child;
}
