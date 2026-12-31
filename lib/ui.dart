import 'package:material_ui/material_ui.dart';

import 'chess.dart';
import 'data/assets_db.dart';

/// Общие цвета тёмной темы.
class Palette {
  static const bg = Color(0xFF151918);
  static const surface = Color(0xFF212725);
  static const surface2 = Color(0xFF2C3431);
  static const text = Color(0xFFE1E6E1);
  static const textStrong = Color(0xFFF6F8F4);
  static const dim = Color(0xFFAAB6AF);
  static const accent = Color(0xFFA9E06D);
  static const good = Color(0xFF93D874);
  static const bad = Color(0xFFFF7970);
  static const warn = Color(0xFFF4B856);
  static const inaccuracy = Color(0xFF56B4E9);
  static const mistake = Color(0xFFE69F00);
  static const blunder = Color(0xFFDF5353);
}

ThemeData buildTheme() {
  final base = ThemeData(brightness: Brightness.dark, useMaterial3: true);
  return base.copyWith(
    scaffoldBackgroundColor: Palette.bg,
    colorScheme: const ColorScheme.dark(
      primary: Palette.accent,
      onPrimary: Palette.bg,
      secondary: Palette.accent,
      secondaryContainer: Color(0xFF33482F),
      onSecondaryContainer: Palette.accent,
      primaryContainer: Palette.accent,
      onPrimaryContainer: Palette.bg,
      surfaceContainer: Palette.surface,
      surfaceContainerHigh: Palette.surface2,
      outline: Color(0xFF58645F),
      surface: Palette.surface,
      onSurface: Palette.text,
      error: Palette.bad,
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: Palette.bg,
      foregroundColor: Palette.textStrong,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(fontSize: 21, fontWeight: FontWeight.w700, color: Palette.textStrong),
    ),
    cardTheme: const CardThemeData(
      color: Palette.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(16))),
    ),
    dividerTheme: const DividerThemeData(color: Color(0xFF35403C), thickness: 1, space: 1),
    textTheme: base.textTheme.apply(bodyColor: Palette.text, displayColor: Palette.textStrong),
    listTileTheme: const ListTileThemeData(
      iconColor: Palette.accent, textColor: Palette.textStrong, minVerticalPadding: 10,
      titleTextStyle: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
      subtitleTextStyle: TextStyle(fontSize: 14, color: Palette.dim, height: 1.35),
    ),
    navigationBarTheme: const NavigationBarThemeData(
      backgroundColor: Palette.surface, indicatorColor: Color(0xFF35482C),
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
        side: const BorderSide(color: Color(0xFF53605A)),
        minimumSize: const Size(48, 48),
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(12))),
      ),
    ),
    snackBarTheme: const SnackBarThemeData(backgroundColor: Palette.surface2, contentTextStyle: TextStyle(color: Palette.textStrong)),
  );
}

/// Заголовок секции мелким текстом.
class SectionLabel extends StatelessWidget {
  final String text;
  const SectionLabel(this.text, {super.key});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
        child: Text(text, style: const TextStyle(fontSize: 13, letterSpacing: 0.7, color: Palette.accent, fontWeight: FontWeight.w700)),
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
          Expanded(child: Text(text, style: const TextStyle(fontSize: 15, height: 1.35, color: Palette.textStrong))),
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
                  style: const TextStyle(color: Palette.dim),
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
        const Text('МАСТЕРА В ЭТОЙ ПОЗИЦИИ', style: TextStyle(fontSize: 12, color: Palette.dim, fontWeight: FontWeight.w600)),
        const SizedBox(height: 6),
        for (final m in moves.take(5))
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(children: [
              SizedBox(width: 56, child: Text(ruSan(m.san), style: const TextStyle(color: Palette.textStrong, fontWeight: FontWeight.w600))),
              SizedBox(width: 48, child: Text('${(100 * m.total / total).round()}%', style: const TextStyle(color: Palette.dim))),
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
