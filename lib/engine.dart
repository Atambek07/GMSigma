import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

/// Одна линия анализа. Оценка — с точки зрения стороны, которая ходит в позиции.
class EngineLine {
  final int? cp;
  final int? mate;
  final List<String> pv;
  final int depth;
  const EngineLine({this.cp, this.mate, required this.pv, required this.depth});

  /// Оценка в сантипешках, мат приводится к ±(10000 - ходы).
  int get score => mate != null ? (mate! > 0 ? 10000 - mate! : -10000 - mate!) : (cp ?? 0);
}

class EngineResult {
  final String? bestMove; // UCI, null если ходов нет
  final List<EngineLine> lines;
  const EngineResult(this.bestMove, this.lines);
  EngineLine? get top => lines.isEmpty ? null : lines.first;
}

/// Настройки силы для одного поиска.
class SearchLimits {
  final int? depth;
  final int? movetimeMs;
  final int skill; // 0..20
  final int? elo; // UCI_Elo, null — без ограничения
  final int multiPv;
  const SearchLimits({this.depth, this.movetimeMs, this.skill = 20, this.elo, this.multiPv = 1});
}

/// Stockfish 11 как отдельный процесс: бинарник лежит в jniLibs как libstockfish.so.
class Stockfish {
  Stockfish._();
  static final Stockfish instance = Stockfish._();
  static const _channel = MethodChannel('gmsigma/engine');

  Process? _proc;
  Future<void>? _starting;
  final _out = StreamController<String>.broadcast();
  Future<void> _queue = Future.value();

  /// Путь к бинарнику можно подменить (тесты на ПК).
  static String? overridePath;

  Future<String> _path() async {
    if (overridePath != null) return overridePath!;
    if (Platform.isAndroid) {
      final dir = await _channel.invokeMethod<String>('nativeLibraryDir');
      if (dir == null) throw StateError('nativeLibraryDir недоступен');
      return '$dir/libstockfish.so';
    }
    return Platform.environment['STOCKFISH_PATH'] ?? 'stockfish';
  }

  Future<void> _ensure() {
    if (_proc != null) return Future.value();
    return _starting ??= _start().whenComplete(() => _starting = null);
  }

  Future<void> _start() async {
    final p = await Process.start(await _path(), const []);
    _proc = p;
    p.stdout.transform(utf8.decoder).transform(const LineSplitter()).listen(_out.add);
    p.stderr.drain<void>();
    unawaited(p.exitCode.then((_) => _proc = null));
    await _request('uci', 'uciok');
    _send('setoption name Hash value 32');
    await _request('isready', 'readyok');
  }

  void _send(String cmd) => _proc?.stdin.writeln(cmd);

  Future<String> _request(String cmd, String waitPrefix, {Duration timeout = const Duration(seconds: 20)}) {
    final f = _out.stream.firstWhere((l) => l.startsWith(waitPrefix)).timeout(timeout);
    _send(cmd);
    return f;
  }

  /// Запросы к движку выполняются строго по одному.
  Future<T> _locked<T>(Future<T> Function() job) {
    final result = _queue.then((_) => job());
    _queue = result.then<void>((_) {}, onError: (_) {});
    return result;
  }

  Future<EngineResult> search(String fen, SearchLimits lim) => _locked(() async {
        await _ensure();
        _send('setoption name MultiPV value ${lim.multiPv}');
        _send('setoption name Skill Level value ${lim.skill}');
        _send('setoption name UCI_LimitStrength value ${lim.elo != null}');
        if (lim.elo != null) _send('setoption name UCI_Elo value ${lim.elo!.clamp(1350, 2850)}');
        await _request('isready', 'readyok');

        final lines = <int, EngineLine>{};
        final done = Completer<String?>();
        final sub = _out.stream.listen((l) {
          if (l.startsWith('info') && l.contains(' pv ')) {
            final parsed = parseInfo(l);
            if (parsed != null) lines[parsed.$1] = parsed.$2;
          } else if (l.startsWith('bestmove')) {
            final parts = l.split(' ');
            final mv = parts.length > 1 ? parts[1] : null;
            if (!done.isCompleted) done.complete(mv == '(none)' ? null : mv);
          }
        });
        _send('position fen $fen');
        final go = StringBuffer('go');
        if (lim.depth != null) go.write(' depth ${lim.depth}');
        if (lim.movetimeMs != null) go.write(' movetime ${lim.movetimeMs}');
        _send(go.toString());
        String? best;
        try {
          best = await done.future.timeout(const Duration(seconds: 30), onTimeout: () {
            _send('stop');
            return done.future.timeout(const Duration(seconds: 5), onTimeout: () => null);
          });
        } finally {
          await sub.cancel();
        }
        final sorted = lines.keys.toList()..sort();
        return EngineResult(best, [for (final k in sorted) lines[k]!]);
      });

  static (int, EngineLine)? parseInfo(String l) {
    final t = l.split(' ');
    int depth = 0, multipv = 1;
    int? cp, mate;
    List<String> pv = const [];
    for (var i = 0; i < t.length - 1; i++) {
      switch (t[i]) {
        case 'depth':
          depth = int.tryParse(t[i + 1]) ?? 0;
        case 'multipv':
          multipv = int.tryParse(t[i + 1]) ?? 1;
        case 'score':
          if (i + 2 < t.length && t[i + 1] == 'cp') cp = int.tryParse(t[i + 2]);
          if (i + 2 < t.length && t[i + 1] == 'mate') mate = int.tryParse(t[i + 2]);
        case 'pv':
          pv = t.sublist(i + 1);
          i = t.length;
      }
    }
    if (pv.isEmpty || (cp == null && mate == null)) return null;
    return (multipv, EngineLine(cp: cp, mate: mate, pv: pv, depth: depth));
  }
}
