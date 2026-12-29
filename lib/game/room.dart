import 'dart:async';
import 'dart:math';

import '../cards.dart';

typedef Send = void Function(String playerId, Map<String, Object?> msg);

class _Player {
  _Player(this.id, this.name);
  final String id;
  final String name;
  int score = 0;

  /// Soma do tempo de resposta, para desempate.
  int timeMs = 0;
  int? answerMs;
  List<int>? answer;
  bool ready = false;
}

/// Regras do jogo, sem saber nada de rede. Roda no aparelho do anfitrião.
class GameRoom {
  GameRoom(
      {required int rounds,
      required this.send,
      this.broadcast,
      this.roundSeconds = 60})
      : rounds = rounds.clamp(3, 10);

  final int rounds;
  final int roundSeconds;
  final Send send;

  /// Envio único para a sala toda, quando o transporte permite.
  final void Function(Map<String, Object?> msg)? broadcast;
  final List<_Player> _players = [];
  final List<List<Fact>> _deck = [...cards]..shuffle(Random());
  List<Fact> _current = [];
  int _round = 0;
  bool _playing = false;
  Timer? _timer;
  final _clock = Stopwatch();

  void onMessage(String id, Map<String, dynamic> msg) {
    switch (msg['type']) {
      case 'join':
        if (_find(id) != null) return;
        if (_round > 0) {
          send(id, {'type': 'error', 'message': 'A partida já começou.'});
          return;
        }
        final name = '${msg['name']}'.trim();
        if (_players.any((p) => _same(p.name, name))) {
          send(id, {
            'type': 'error',
            'field': 'name',
            'message': 'Já tem um "$name" na sala. Escolha outro apelido.',
          });
          return;
        }
        _players.add(_Player(id, name));
        // Com envio único, quem entra ainda precisa de uma resposta só sua.
        if (broadcast != null) send(id, _readyState());
        _broadcastReady();
      case 'ready':
        final p = _find(id);
        if (p == null || _playing || _round >= rounds) return;
        p.ready = true;
        _broadcastReady();
        _startIfAllReady();
      case 'answer':
        final p = _find(id);
        final raw = msg['order'];
        if (!_playing || p == null || p.answer != null || raw is! List) return;
        final order = raw.whereType<int>().toList();
        if (order.length != _current.length ||
            order.toSet().length != _current.length ||
            order.any((i) => i < 0 || i >= _current.length)) {
          return;
        }
        p.answer = order;
        // O tempo medido no aparelho do jogador não sofre com a internet
        // lenta. Sem ele, vale o tempo visto pelo anfitrião.
        final ms = msg['ms'];
        p.answerMs = (ms is int ? ms : _clock.elapsedMilliseconds)
            .clamp(0, roundSeconds * 1000);
        _finishIfAllAnswered();
      case 'leave':
        final p = _find(id);
        if (p == null) return;
        _players.remove(p);
        if (_players.isEmpty) return;
        if (_playing) {
          _finishIfAllAnswered();
        } else {
          _broadcastReady();
          _startIfAllReady();
        }
    }
  }

  /// O anfitrião encerra a partida depois da última rodada.
  void next() {
    if (_playing || _round < rounds) return;
    _broadcast({'type': 'end', 'ranking': _ranking()});
  }

  /// A carta só aparece quando pelo menos dois jogadores e todos estão prontos.
  void _startIfAllReady() {
    if (_playing || _round >= rounds) return;
    if (_players.length >= 2 && _players.every((p) => p.ready)) _startRound();
  }

  void _startRound() {
    _current = [..._deck[_round]]..shuffle(Random());
    _round++;
    _playing = true;
    for (final p in _players) {
      p.answer = null;
      p.answerMs = null;
      p.ready = false;
    }
    _broadcast({
      'type': 'round',
      'round': _round,
      'rounds': rounds,
      'seconds': roundSeconds,
      'facts': [
        for (var i = 0; i < _current.length; i++)
          {'id': i, 'text': _current[i].text},
      ],
    });
    _clock
      ..reset()
      ..start();
    _timer = Timer(Duration(seconds: roundSeconds), _finishRound);
  }

  void dispose() => _timer?.cancel();

  /// Ignora maiúsculas e espaços repetidos: "Ana Maria" = "ana  maria".
  bool _same(String a, String b) {
    String key(String v) =>
        v.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
    return key(a) == key(b);
  }

  _Player? _find(String id) {
    for (final p in _players) {
      if (p.id == id) return p;
    }
    return null;
  }

  void _finishIfAllAnswered() {
    if (_playing && _players.every((p) => p.answer != null)) _finishRound();
  }

  void _finishRound() {
    if (!_playing) return;
    _playing = false;
    _timer?.cancel();
    final correct = List<int>.generate(_current.length, (i) => i)
      ..sort((a, b) => _current[a].year.compareTo(_current[b].year));
    final points = <String, int>{};
    for (final p in _players) {
      var hits = 0;
      final answer = p.answer;
      if (answer != null) {
        for (var i = 0; i < correct.length; i++) {
          if (answer[i] == correct[i]) hits++;
        }
      }
      points[p.id] = hits;
      p.score += hits;
      // Quem não respondeu leva o tempo cheio.
      p.timeMs += p.answerMs ?? roundSeconds * 1000;
    }
    for (final p in _players) {
      send(p.id, {
        'type': 'result',
        'last': _round >= rounds,
        'points': points[p.id],
        'correct': [
          for (final i in correct)
            {'text': _current[i].text, 'year': _current[i].year},
        ],
        'ranking': _ranking(),
      });
    }
  }

  List<Map<String, Object>> _ranking() {
    // Mais pontos primeiro; no empate, menos tempo total.
    final list = [..._players]
      ..sort((a, b) => a.score != b.score
          ? b.score.compareTo(a.score)
          : a.timeMs.compareTo(b.timeMs));
    return [
      for (final p in list)
        {'name': p.name, 'score': p.score, 'time': p.timeMs},
    ];
  }

  void _broadcastReady() => _broadcast(_readyState());

  Map<String, Object?> _readyState() => {
        'type': 'ready_state',
        'players': [
          for (final p in _players) {'name': p.name, 'ready': p.ready},
        ],
      };

  void _broadcast(Map<String, Object?> msg) {
    if (broadcast != null) return broadcast!(msg);
    for (final p in [..._players]) {
      send(p.id, msg);
    }
  }
}
