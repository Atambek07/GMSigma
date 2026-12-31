import 'dart:io' show Directory;

import 'package:flutter_test/flutter_test.dart';
import 'package:gmsigma/data/assets_db.dart';
import 'package:gmsigma/screens/opening_tree.dart';
import 'package:gmsigma/screens/review.dart';
import 'package:gmsigma/store.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  setUpAll(() async {
    Store.overrideDir = Directory.systemTemp.createTempSync('gmsigma_tree').path;
    await Store.instance.load();
  });

  Future<void> open(WidgetTester t, Widget w) async {
    t.view.physicalSize = const Size(1080, 2400);
    t.view.devicePixelRatio = 2.625;
    addTearDown(t.view.reset);
    await t.runAsync(() => AssetsDb.instance.load());
    await t.pumpWidget(MaterialApp(home: w));
    await t.pump(const Duration(milliseconds: 300));
  }

  testWidgets('Дерево: ход по списку, мастера, проверка по памяти и чёрные', (t) async {
    await open(t, const OpeningTreeScreen());
    await t.tap(find.text('1. e4'));
    await t.pump();
    expect(find.textContaining('1...'), findsWidgets);
    expect(find.text('Проверить по памяти'), findsOneWidget);
    await t.scrollUntilVisible(find.text('МАСТЕРА В ЭТОЙ ПОЗИЦИИ'), 300, scrollable: find.byType(Scrollable).last);
    await t.scrollUntilVisible(find.text('Чёрными'), -300, scrollable: find.byType(Scrollable).last);
    await t.tap(find.text('Чёрными'));
    await t.pump();
    expect(find.text('Начальная позиция'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('Разбор: выход из репертуара ведёт в нужную позицию дерева', (t) async {
    final g = SavedGame(id: 'dev', date: DateTime(2027), sans: ['e4', 'e5', 'Nf3', 'Nc6', 'Bb5', 'a6'], userWhite: true);
    await open(t, ReviewScreen(game: g));
    await t.scrollUntilVisible(find.text('Выход из репертуара'), 200, scrollable: find.byType(Scrollable).last);
    expect(find.textContaining('по репертуару Сc4'), findsOneWidget);
    await t.tap(find.text('Выход из репертуара'));
    await t.pumpAndSettle();
    expect(find.text('Дерево дебютов'), findsOneWidget);
    expect(find.textContaining('3. Сc4'), findsWidgets);
    expect(t.takeException(), isNull);
  });
}
