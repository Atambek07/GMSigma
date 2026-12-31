import 'package:material_ui/material_ui.dart';

import 'chess.dart';
import 'data/assets_db.dart';

/// Общие цвета тёмной темы.
/// Цвета оформления. Светлая тема переключается в настройках: значения читаются при построении экрана.
class Palette {
  static bool light = false;
  static Color _p(int dark, int bright) => Color(light ? bright : dark);
  static Color get bg => _p(0xFF151918, 0xFFF4F6F2);
  static Color get surface => _p(0xFF212725, 0xFFFFFFFF);
  static Color get surface2 => _p(0xFF2C3431, 0xFFE4E9E3);
  static Color get text => _p(0xFFE1E6E1, 0xFF27302B);
  static Color get textStrong => _p(0xFFF6F8F4, 0xFF111713);
  static Color get dim => _p(0xFFAAB6AF, 0xFF5A6760);
  static Color get accent => _p(0xFFA9E06D, 0xFF3F7A1C);
  static Color get good => _p(0xFF93D874, 0xFF2F7D32);
  static Color get bad => _p(0xFFFF7970, 0xFFC62828);
  static Color get warn => _p(0xFFF4B856, 0xFF9A6200);
  static Color get inaccuracy => _p(0xFF56B4E9, 0xFF1F6FA8);
  static Color get mistake => _p(0xFFE69F00, 0xFFB36B00);
  static Color get blunder => _p(0xFFDF5353, 0xFFB71C1C);
}

ThemeData buildTheme() {
  final base = ThemeData(brightness: Palette.light ? Brightness.light : Brightness.dark, useMaterial3: true);
  final scheme = Palette.light ? ColorScheme.light : ColorScheme.dark;
  return base.copyWith(
    scaffoldBackgroundColor: Palette.bg,
    colorScheme: scheme(
      primary: Palette.accent,
      onPrimary: Palette.bg,
      secondary: Palette.accent,
      secondaryContainer: Palette._p(0xFF33482F, 0xFFD6EBC4),
      onSecondaryContainer: Palette.accent,
      primaryContainer: Palette.accent,
      onPrimaryContainer: Palette.bg,
      surfaceContainer: Palette.surface,
      surfaceContainerHigh: Palette.surface2,
      outline: Palette._p(0xFF58645F, 0xFF8A968F),
      surface: Palette.surface,
      onSurface: Palette.text,
      error: Palette.bad,
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: Palette.bg,
      foregroundColor: Palette.textStrong,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(fontSize: 21, fontWeight: FontWeight.w700, color: Palette.textStrong),
    ),
    cardTheme: CardThemeData(
      color: Palette.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(16))),
    ),
    dividerTheme: DividerThemeData(color: Palette._p(0xFF35403C, 0xFFD5DBD5), thickness: 1, space: 1),
    textTheme: base.textTheme.apply(bodyColor: Palette.text, displayColor: Palette.textStrong),
    listTileTheme: ListTileThemeData(
      iconColor: Palette.accent, textColor: Palette.textStrong, minVerticalPadding: 10,
      titleTextStyle: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
      subtitleTextStyle: TextStyle(fontSize: 14, color: Palette.dim, height: 1.35),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Palette.surface, indicatorColor: Palette._p(0xFF35482C, 0xFFD6EBC4),
      elevation: 0, height: 72,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true, fillColor: Palette.surface,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: Palette.accent,
        foregroundColor: Palette.bg,
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        minimumSize: const Size(48, 48),
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(12))),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: Palette.textStrong,
        side: BorderSide(color: Palette._p(0xFF53605A, 0xFF9AA69F)),
        minimumSize: const Size(48, 48),
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(12))),
      ),
    ),
    snackBarTheme: SnackBarThemeData(backgroundColor: Palette.surface2, contentTextStyle: TextStyle(color: Palette.textStrong)),
  );
}

/// Заголовок секции мелким текстом.
class SectionLabel extends StatelessWidget {
  final String text;
  const SectionLabel(this.text, {super.key});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
        child: Text(text, style: TextStyle(fontSize: 13, letterSpacing: 0.7, color: Palette.accent, fontWeight: FontWeight.w700)),
      );
}

/// Плашка-сообщение под доской.
class InfoBox extends StatelessWidget {
  final String text;
  final Color? color;
  final Widget? trailing;
  const InfoBox(this.text, {super.key, this.color, this.trailing});
  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Palette.surface,
          border: Border(left: BorderSide(color: color ?? Palette.accent, width: 3)),
        ),
        child: Row(children: [
          Expanded(child: Text(text, style: TextStyle(fontSize: 15, height: 1.35, color: Palette.textStrong))),
          ?trailing,
        ]),
      );
}

void toast(BuildContext context, String msg) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg), duration: const Duration(seconds: 2)));

/// Горизонтальная лента ходов с подсветкой текущего.
class MoveStrip extends StatelessWidget {
  final List<String> labels; // уже отформатированные SAN
  final int current; // индекс подсвеченного хода, -1 — нет
  final void Function(int)? onTap;
  final int startPly;
  final List<Color?>? colors;
  const MoveStrip({super.key, required this.labels, required this.current, this.onTap, this.startPly = 0, this.colors});

  @override
  Widget build(BuildContext context) {
    Widget item(int i) {
      final ply = startPly + i;
      final num = ply.isEven ? '${ply ~/ 2 + 1}. ' : (i == 0 ? '${ply ~/ 2 + 1}... ' : '');
      return InkWell(
        onTap: onTap == null ? null : () => onTap!(i),
        child: Container(
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          decoration: BoxDecoration(
            color: i == current ? Palette.accent.withValues(alpha: 0.35) : null,
            borderRadius: BorderRadius.circular(3),
          ),
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: num,
                  style: TextStyle(color: Palette.dim),
                ),
                TextSpan(
                  text: labels[i],
                  style: TextStyle(color: colors?[i] ?? Palette.textStrong, fontWeight: FontWeight.w500),
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (onTap != null) {
      return SizedBox(
        height: 48,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (var i = 0; i < labels.length; i++)
                if (i == (current < 0 ? 0 : current))
                  Builder(
                    builder: (context) {
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        if (!context.mounted) return;
                        Scrollable.of(context).position.ensureVisible(context.findRenderObject()!, alignment: 0.5);
                      });
                      return item(i);
                    },
                  )
                else
                  item(i),
            ],
          ),
        ),
      );
    }
    return SizedBox(
      height: 48,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        reverse: true,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        itemCount: labels.length,
        itemBuilder: (context, j) => item(labels.length - 1 - j),
      ),
    );
  }
}

/// Что играли мастера в этой позиции (офлайн-выжимка Lichess Masters). Ключ — SAN от начальной позиции.
class MastersPanel extends StatelessWidget {
  final List<String> sans;
  const MastersPanel({super.key, required this.sans});

  @override
  Widget build(BuildContext context) {
    final moves = AssetsDb.instance.masters[sans.join(' ')];
    if (moves == null || moves.isEmpty) return const SizedBox.shrink();
    final total = moves.fold<int>(0, (a, m) => a + m.total);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('МАСТЕРА В ЭТОЙ ПОЗИЦИИ', style: TextStyle(fontSize: 12, color: Palette.dim, fontWeight: FontWeight.w600)),
        const SizedBox(height: 6),
        for (final m in moves.take(5))
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(children: [
              SizedBox(width: 56, child: Text(ruSan(m.san), style: TextStyle(color: Palette.textStrong, fontWeight: FontWeight.w600))),
              SizedBox(width: 48, child: Text('${(100 * m.total / total).round()}%', style: TextStyle(color: Palette.dim))),
              Expanded(child: _WdlBar(m)),
            ]),
          ),
      ]),
    );
  }
}

/// Полоса «победы белых / ничьи / победы чёрных».
class _WdlBar extends StatelessWidget {
  final MasterMove m;
  const _WdlBar(this.m);
  @override
  Widget build(BuildContext context) {
    Widget part(int n, Color c, Color t) => Expanded(
          flex: n == 0 ? 0 : n,
          child: Container(
            height: 18,
            color: c,
            alignment: Alignment.center,
            child: n * 100 ~/ (m.total == 0 ? 1 : m.total) >= 12
                ? Text('${n * 100 ~/ m.total}', style: TextStyle(fontSize: 11, color: t))
                : null,
          ),
        );
    return ClipRRect(
      borderRadius: BorderRadius.circular(3),
      child: Row(children: [
        part(m.white, const Color(0xFFDDDDDD), Colors.black),
        part(m.draws, const Color(0xFF777777), Colors.white),
        part(m.black, const Color(0xFF222222), Colors.white),
      ]),
    );
  }
}

/// Доска остаётся неподвижной, даже когда список ходов или подсказок длинный.
class BoardLayout extends StatelessWidget {
  final Widget board;
  final List<Widget> children;
  final Widget? clocks;
  final double barWidth;
  const BoardLayout({super.key, required this.board, required this.children, this.clocks, this.barWidth = 0});

  @override
  Widget build(BuildContext context) => SafeArea(child: LayoutBuilder(builder: (context, c) {
    final wide = c.maxWidth >= 700 || (c.maxWidth >= 510 && c.maxWidth > c.maxHeight);
    final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
    final details = ListView(padding: const EdgeInsets.only(bottom: 24), children: children);
    if (keyboard && !wide && c.maxHeight < 380) return details;
    if (wide) {
      final size = (c.maxWidth * .56 - barWidth).clamp(0.0, c.maxHeight);
      return Row(children: [
        SizedBox.square(dimension: size + barWidth, child: Center(child: SizedBox(height: size, child: board))),
        Expanded(child: Column(children: [?clocks, Expanded(child: details)])),
      ]);
    }
    return Column(children: [
      ?clocks,
      Expanded(child: LayoutBuilder(builder: (_, area) {
        final size = (area.maxWidth - barWidth).clamp(0.0, area.maxHeight * .64);
        return Column(children: [
          SizedBox(width: size + barWidth, height: size, child: board),
          Expanded(child: details),
        ]);
      })),
    ]);
  }));
}

/// Читаемая ширина на планшете, поля для выреза и системной навигации.
class PageList extends StatelessWidget {
  final List<Widget> children;
  final EdgeInsets padding;
  const PageList({super.key, required this.children, this.padding = const EdgeInsets.only(bottom: 24)});

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Align(alignment: Alignment.topCenter,
      child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 720),
        child: ListView(padding: padding, children: children))),
  );
}
