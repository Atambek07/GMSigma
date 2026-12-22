// Живая проверка загрузки партий. Запуск: LIVE=1 flutter test test/import_live_test.dart
import 'dart:io' show Platform, File, Directory;

import 'package:flutter_test/flutter_test.dart';
import 'package:gmsigma/analysis.dart';
import 'package:gmsigma/data/repertoire.dart';
import 'package:gmsigma/engine.dart';
import 'package:gmsigma/import.dart';

void main() {
  final live = Platform.environment['LIVE'] == '1';

  test('Chess.com и Lichess: Atambek07', () async {
    final imp = GameImporter();
    try {
      final cc = await imp.chesscom('Atambek07', months: 1);
      expect(cc, isNotEmpty);
      expect(cc.first.sans.length, greaterThan(3));
      final li = await imp.lichess('Atambek07', max: 10);
      expect(li, isNotEmpty);
      // ignore: avoid_print
      print('chess.com: ${cc.length} партий, lichess: ${li.length}; пример: ${cc.first.white}–${cc.first.black} ${cc.first.result}');

      final bin = File('${Directory.current.path}/tools/stockfish-host');
      if (bin.existsSync()) {
        Stockfish.overridePath = bin.path;
        final g = cc.first;
        final issues = await findOpeningIssues(g, repertoireMoves(builtinLines, g.userWhite), stockfishEvaluator(depth: 8), 'тест');
        // ignore: avoid_print
        print('Ошибки в дебюте первой партии: ${issues.map((o) => '${o.kind}: ${o.played} → ${o.bestSan}').join('; ')}');
      }
    } finally {
      imp.close();
    }
  }, skip: live ? false : 'нужен LIVE=1', timeout: const Timeout(Duration(minutes: 5)));
}
