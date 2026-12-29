import 'dart:async';
import 'dart:math';

import '../cards.dart';

typedef Send = void Function(String playerId, Map<String, Object?> msg);

class _Player {
  _Player(this.id, this.name);
  final String id;
  final String name;
  int score = 0;
  List<int>? answer;
}

/// Regras do jogo, sem saber nada de rede. Roda no aparelho do anfitrião.
class GameRoom {
  GameRoom({required int rounds, required this.send, this.roundSeconds = 90})
      : rounds = rounds.clamp(3, 10);

  final int rounds;
  final int roundSeconds;
  final Send send;
  final List<_Player> _players = [];
  final List<List<Fact>> _deck = [...cards]..shuffle(Random());
  List<Fact> _current = [];
  int _round = 0;
  bool _playing = false;
  Timer? _timer;

  void onMessage(String id, Map<String, dynamic> msg) {
    switch (msg['type']) {
      case 'join':
        if (_find(id) != null) return;
        if (_round > 0) {
          send(id, {'type': 'error', 'message': 'A partida já começou.'});
          return;
        }
        _players.add(_Player(id, '${msg['name']}'));
        _broadcastLobby();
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
        _finishIfAllAnswered();
      case 'leave':
        final p = _find(id);
        if (p == null) return;
        _players.remove(p);
        if (_round == 0) _broadcastLobby();
        if (_players.isNotEmpty) _finishIfAllAnswered();
    }
  }

  /// Chamado pelo anfitrião para começar ou avançar.
  void next() {
    if (_playing || _players.isEmpty) return;
    if (_round >= rounds) {
      _broadcast({'type': 'end', 'ranking': _ranking()});
      return;
    }
    _current = [..._deck[_round]]..shuffle(Random());
    _round++;
    _playing = true;
    for (final p in _players) {
      p.answer = null;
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
    _timer = Timer(Duration(seconds: roundSeconds), _finishRound);
  }

  void dispose() => _timer?.cancel();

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
    final list = [..._players]..sort((a, b) => b.score.compareTo(a.score));
    return [
      for (final p in list) {'name': p.name, 'score': p.score},
    ];
  }

  void _broadcastLobby() => _broadcast({
        'type': 'lobby',
        'rounds': rounds,
        'players': [for (final p in _players) p.name],
      });

  void _broadcast(Map<String, Object?> msg) {
    for (final p in [..._players]) {
      send(p.id, msg);
    }
  }
}
