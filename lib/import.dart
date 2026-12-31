import 'dart:async';
import 'dart:convert';
import 'dart:io' show HttpClient, HttpException, SocketException, HttpStatus;

import 'analysis.dart';
import 'chess.dart';
import 'data/assets_db.dart';
import 'data/repertoire.dart';
import 'store.dart';

/// Загрузка партий по нику через публичные API Lichess и Chess.com.
class GameImporter {
  static const _ua = 'GMSigma personal chess trainer (Flutter)';
  final HttpClient _http = HttpClient()..connectionTimeout = const Duration(seconds: 20);

  /// GET с одной повторной попыткой при обрыве соединения.
  Future<String> _get(String url, {String accept = 'application/json'}) async {
    try {
      return await _getOnce(url, accept);
    } on SocketException {
      await Future<void>.delayed(const Duration(seconds: 2));
      return _getOnce(url, accept);
    }
  }

  Future<String> _getOnce(String url, String accept) async {
    final req = await _http.getUrl(Uri.parse(url)).timeout(const Duration(seconds: 30));
    req.headers.set('User-Agent', _ua);
    req.headers.set('Accept', accept);
    final res = await req.close().timeout(const Duration(seconds: 60));
    final body = await res.transform(utf8.decoder).join().timeout(const Duration(seconds: 120));
    if (res.statusCode == HttpStatus.notFound) throw const HttpException('Игрок не найден');
    if (res.statusCode == HttpStatus.tooManyRequests) throw const HttpException('Слишком много запросов, попробуйте через минуту');
    if (res.statusCode != HttpStatus.ok) throw HttpException('Ошибка сервера ${res.statusCode}');
    return body;
  }

  /// Последние [max] партий с Lichess (стандартные шахматы).
  Future<List<SavedGame>> lichess(String nick, {int max = 100}) async {
    final body = await _get(
      'https://lichess.org/api/games/user/${Uri.encodeComponent(nick)}?max=$max&moves=true&tags=true&clocks=false&evals=false&opening=false',
      accept: 'application/x-ndjson',
    );
    final out = <SavedGame>[];
    for (final line in const LineSplitter().convert(body)) {
      if (line.trim().isEmpty) continue;
      try {
        final j = jsonDecode(line) as Map<String, dynamic>;
        if (j['variant'] != 'standard' || j['initialFen'] != null) continue;
        final moves = (j['moves'] as String? ?? '').split(' ').where((s) => s.isNotEmpty).toList();
        if (moves.length < 4) continue;
        final players = j['players'] as Map<String, dynamic>? ?? {};
        String name(String side) => ((players[side] as Map?)?['user'] as Map?)?['name'] as String? ?? '?';
        final white = name('white'), black = name('black');
        final userWhite = white.toLowerCase() == nick.toLowerCase();
        final winner = j['winner'] as String?;
        final status = j['status'] as String? ?? '';
        final result = winner == 'white'
            ? '1-0'
            : winner == 'black'
                ? '0-1'
                : (status == 'draw' || status == 'stalemate' || status == 'outoftime')
                    ? '1/2-1/2'
                    : '*';
        out.add(SavedGame(
          id: 'lichess:${j['id']}',
          date: DateTime.fromMillisecondsSinceEpoch(j['createdAt'] as int? ?? 0),
          sans: moves,
          userWhite: userWhite,
          result: result,
          source: 'lichess',
          userRating: (players[userWhite ? 'white' : 'black'] as Map?)?['rating'] as int?,
          white: white,
          black: black,
          url: 'https://lichess.org/${j['id']}',
        ));
      } catch (_) {
        // Битая строка ndjson — пропускаем только её.
        continue;
      }
    }
    return out;
  }

  /// Партии с Chess.com за последние [months] месяцев.
  Future<List<SavedGame>> chesscom(String nick, {int months = 3}) async {
    final n = Uri.encodeComponent(nick.toLowerCase());
    final arch = jsonDecode(await _get('https://api.chess.com/pub/player/$n/games/archives')) as Map<String, dynamic>;
    final urls = (arch['archives'] as List? ?? []).cast<String>();
    final out = <SavedGame>[];
    for (final url in urls.reversed.take(months)) {
      final data = jsonDecode(await _get(url)) as Map<String, dynamic>;
      for (final g in (data['games'] as List? ?? []).cast<Map<String, dynamic>>()) {
        if (g['rules'] != 'chess') continue;
        final pgn = g['pgn'] as String?;
        if (pgn == null) continue;
        final parsed = PgnGame.parsePgn(pgn);
        if (parsed.headers.containsKey('FEN') && parsed.headers['SetUp'] == '1') continue;
        final sans = [for (final m in parsed.moves.mainline()) m.san];
        if (sans.length < 4) continue;
        final white = (g['white'] as Map?)?['username'] as String? ?? parsed.headers['White'] ?? '?';
        final black = (g['black'] as Map?)?['username'] as String? ?? parsed.headers['Black'] ?? '?';
        final userWhite = white.toLowerCase() == nick.toLowerCase();
        out.add(SavedGame(
          id: 'chesscom:${g['url'] ?? g['uuid']}',
          date: DateTime.fromMillisecondsSinceEpoch(((g['end_time'] as int?) ?? 0) * 1000),
          sans: sans,
          userWhite: userWhite,
          result: parsed.headers['Result'] ?? '*',
          source: 'chesscom',
          userRating: (g[userWhite ? 'white' : 'black'] as Map?)?['rating'] as int?,
          white: white,
          black: black,
          url: g['url'] as String?,
        ));
      }
    }
    return out;
  }

  void close() => _http.close(force: true);
}

/// Добавляет новые партии в хранилище, возвращает число новых.
int mergeImported(Store s, List<SavedGame> games) {
  final known = {for (final g in s.imported) g.id: g};
  var added = 0;
  for (final g in games) {
    final old = known[g.id];
    if (old != null) {
      old.userRating ??= g.userRating; // повторный импорт дополняет рейтинг, но не дублирует партию
    } else {
      known[g.id] = g;
      s.imported.add(g);
      added++;
    }
  }
  s.imported.sort((a, b) => b.date.compareTo(a.date));
  return added;
}

String importErrorText(Object e) => switch (e) {
      SocketException() => 'Нет соединения с интернетом',
      TimeoutException() => 'Сервер не ответил вовремя',
      HttpException(:final message) => message,
      _ => 'Ошибка: $e',
    };

/// Ошибка в дебюте из моей партии.
class OpeningIssue {
  final String gameId;
  final String fen; // позиция перед моим ходом
  final String played; // SAN сыгранного
  final String bestUci; // правильный ход (по репертуару или движку)
  final String bestSan;
  final String kind; // 'rep' — отклонение от репертуара, 'engine' — ошибка по движку
  final String opening; // название дебюта
  final int ply;
  const OpeningIssue(this.gameId, this.fen, this.played, this.bestUci, this.bestSan, this.kind, this.opening, this.ply);

  Map<String, dynamic> toJson() =>
      {'g': gameId, 'f': fen, 'p': played, 'u': bestUci, 's': bestSan, 'k': kind, 'o': opening, 'n': ply};
  static OpeningIssue fromJson(Map<String, dynamic> j) => OpeningIssue(j['g'] as String, j['f'] as String, j['p'] as String,
      j['u'] as String, j['s'] as String, j['k'] as String, j['o'] as String? ?? '', j['n'] as int? ?? 0);
}

String posKey(Position p) => p.fen.split(' ').take(4).join(' ');

/// Ходы репертуара за [white]: ключ позиции → допустимые ходы (UCI).
Map<String, Set<String>> repertoireMoves(List<RepLine> lines, bool white) {
  final map = <String, Set<String>>{};
  for (final l in lines.where((l) => l.white == white)) {
    Position pos = Chess.initial;
    for (final m in l.moves) {
      final mv = pos.parseSan(m.san);
      if (mv == null) break;
      if (pos.turn == (white ? Side.white : Side.black)) {
        map.putIfAbsent(posKey(pos), () => {}).add(standardUci(pos, mv as NormalMove));
      }
      pos = pos.play(mv);
    }
  }
  return map;
}

/// Ищет в начале партии отклонение от репертуара и первую ошибку по движку (первые [plies] полуходов).
Future<List<OpeningIssue>> findOpeningIssues(
  SavedGame g,
  Map<String, Set<String>> rep,
  Evaluator eval,
  String openingName, {
  int plies = 24,
}) async {
  final positions = replaySans(null, g.sans);
  final userSide = g.userWhite ? Side.white : Side.black;
  final out = <OpeningIssue>[];
  // 1. Отклонение от репертуара.
  for (var i = 0; i < positions.length - 1 && i < plies; i++) {
    final pos = positions[i];
    if (pos.turn != userSide) continue;
    final expected = rep[posKey(pos)];
    if (expected == null) break; // вышли из репертуара (например, соперник сыграл иначе)
    final played = uciOfSan(pos, g.sans[i]);
    if (played != null && !expected.contains(played)) {
      final best = expected.first;
      out.add(OpeningIssue(g.id, pos.fen, g.sans[i], best, sanOf(pos, best) ?? best, 'rep', openingName, i));
      break;
    }
  }
  // 2. Первая ошибка или зевок по движку в дебюте.
  final n = positions.length - 1 < plies ? positions.length - 1 : plies;
  PosEval? prev;
  for (var i = 0; i < n; i++) {
    final e0 = prev ?? await eval(positions[i]);
    final e1 = await eval(positions[i + 1]);
    prev = e1;
    if (positions[i].turn != userSide) continue;
    final r = reviewPly(positions[i], positions[i + 1], g.sans[i], e0, e1, i, book: AssetsDb.instance.isBook(g.sans, i + 1));
    if (r.cls.trainable && r.bestUci != null) {
      final san = sanOf(positions[i], r.bestUci!);
      if (san != null && !out.any((o) => o.fen == positions[i].fen)) {
        out.add(OpeningIssue(g.id, positions[i].fen, g.sans[i], r.bestUci!, san, 'engine', openingName, i));
      }
      break;
    }
  }
  return out;
}
