import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gmsigma/store.dart';

/// Копия в формате 1.5.0: без полей, появившихся в 1.6–2.0.
final v15 = jsonEncode({
  'app': 'gmsigma',
  'version': 1,
  'state': {
    'boardStyle': 2,
    'lichessNick': 'nick',
    'chesscomNick': 'nick',
    'gameRating': 1010,
    'puzzleRating': 1100,
    'gameRatingHistory': [900, 1010],
    'puzzleRatingHistory': [1000, 1100],
    'activeDays': ['2026-12-20'],
    'games': [
      {'id': 'b1', 'date': '2026-12-20T10:00:00.000', 'sans': ['e4', 'e5'], 'userWhite': true, 'level': 3, 'result': '*', 'source': 'bot'},
    ],
    'customLines': [
      {'id': 'c1', 'opening': 'Испанская', 'name': '3.Сb5', 'white': true, 'moves': [['e4', ''], ['e5', ''], ['Nf3', ''], ['Nc6', ''], ['Bb5', 'x']]},
    ],
    'cards': [
      {'fen': 'f', 'uci': 'e2e4', 'san': 'e4', 'label': 'l', 'stage': 1, 'due': '2026-12-21', 'lapses': 0},
    ],
    'linePracticed': {'c1': '2026-12-20'},
    'lineErrors': {'c1': 2},
    'themeStats': {'fork': {'a': 5, 's': 3}},
    'solvedPuzzles': ['p1'],
    'dailySolvedDay': '2026-12-20',
    'mistakeTags': {'hanging': 4},
    'analyzedImported': ['i1'],
    'lessonsRead': ['op-principles'],
    'myPuzzles': ['my:i1:3,fen,a b,0,myMistake'],
    'openingIssues': [],
  },
  'imported': [
    {'id': 'i1', 'date': '2026-12-19T10:00:00.000', 'sans': ['d4', 'd5'], 'userWhite': true, 'result': '1-0', 'source': 'chesscom'},
  ],
});

void main() {
  final s = Store.instance;
  late Directory dir;
  setUpAll(() async {
    dir = Directory.systemTemp.createTempSync('gmsigma_migration');
    Store.overrideDir = dir.path;
    await s.load();
  });

  test('Копия 1.5.0 восстанавливается в 2.0 без потерь, новые поля по умолчанию', () async {
    s.resetState();
    await s.restoreBackup(v15);
    expect([s.boardStyle, s.gameRating, s.puzzleRating], [2, 1010, 1100]);
    expect(s.games.single.result, '*');
    expect(s.customLines.single.id, 'c1');
    expect(s.cards.values.single.stage, 1);
    expect([s.lineErrors['c1'], s.themeStats['fork']!.solved, s.mistakeTags['hanging']], [2, 3, 4]);
    expect(s.imported.single.id, 'i1');
    expect(s.lessonsRead, {'op-principles'});
    expect([s.lessonsDone, s.puzzleRepeats, s.puzzleEvents], [isEmpty, isEmpty, isEmpty]);
    expect([s.lightTheme, s.pieceSet, s.animations, s.plan, s.sprintBest], [false, 0, true, null, 0]);
    // Повторная выгрузка и загрузка в 2.0 сохраняет всё.
    final again = s.exportBackup();
    s.resetState();
    await s.restoreBackup(again);
    expect(s.customLines.single.moves.last.why, 'x');
    expect(File('${dir.path}/state.json').existsSync(), isTrue);
  });

  test('Повреждённая копия не перезаписывает текущие данные даже частично', () async {
    s.resetState();
    await s.restoreBackup(v15);
    final broken = (jsonDecode(v15) as Map)..['imported'] = [{'id': 1}];
    await expectLater(s.restoreBackup(jsonEncode(broken)), throwsA(anything));
    final badState = (jsonDecode(v15) as Map)..['state'] = {'games': 'не список'};
    await expectLater(s.restoreBackup(jsonEncode(badState)), throwsFormatException);
    await expectLater(s.restoreBackup('{"app":"gmsigma"'), throwsFormatException);
    expect([s.puzzleRating, s.imported.single.id, s.games.single.id], [1100, 'i1', 'b1']);
  });
}
