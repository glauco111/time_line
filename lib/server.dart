import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'cards.dart';

const int gamePort = 4040;

class _Player {
  _Player(this.socket);
  final Socket socket;
  String? name;
  int score = 0;
  List<int>? answer;
}

/// Roda no aparelho do anfitrião. As regras e os anos ficam só aqui,
/// então os outros jogadores não têm como espiar pela rede.
class GameServer {
  GameServer({required int rounds, this.roundSeconds = 90})
      : rounds = rounds.clamp(3, 10);

  final int rounds;
  final int roundSeconds;
  ServerSocket? _server;
  final List<_Player> _players = [];
  final List<List<Fact>> _deck = [...cards]..shuffle(Random());
  List<Fact> _current = [];
  int _round = 0;
  bool _playing = false;
  Timer? _timer;

  Future<void> start({int port = gamePort}) async {
    _server = await ServerSocket.bind(InternetAddress.anyIPv4, port);
    _server!.listen(_onConnect);
  }

  void _onConnect(Socket socket) {
    final player = _Player(socket);
    socket.done.catchError((_) {});
    socket
        .cast<List<int>>()
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen(
          (line) => _onMessage(player, line),
          onDone: () => _remove(player),
          onError: (_) => _remove(player),
        );
  }

  void _onMessage(_Player p, String line) {
    try {
      final msg = jsonDecode(line) as Map<String, dynamic>;
      switch (msg['type']) {
        case 'join':
          if (p.name != null) return;
          if (_round > 0) {
            _send(p, {'type': 'error', 'message': 'A partida já começou.'});
            return;
          }
          p.name = '${msg['name']}';
          _players.add(p);
          _broadcastLobby();
        case 'answer':
          if (!_playing || p.answer != null || !_players.contains(p)) return;
          final order = List<int>.from(msg['order'] as List);
          if (order.length != _current.length ||
              order.toSet().length != _current.length ||
              order.any((i) => i < 0 || i >= _current.length)) {
            return;
          }
          p.answer = order;
          _finishIfAllAnswered();
      }
    } catch (_) {
      // Mensagem inválida é ignorada.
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

  void _finishIfAllAnswered() {
    if (_playing && _players.every((p) => p.answer != null)) _finishRound();
  }

  void _finishRound() {
    if (!_playing) return;
    _playing = false;
    _timer?.cancel();
    final correct = List<int>.generate(_current.length, (i) => i)
      ..sort((a, b) => _current[a].year.compareTo(_current[b].year));
    final points = <_Player, int>{};
    for (final p in _players) {
      var hits = 0;
      final answer = p.answer;
      if (answer != null) {
        for (var i = 0; i < correct.length; i++) {
          if (answer[i] == correct[i]) hits++;
        }
      }
      points[p] = hits;
      p.score += hits;
    }
    for (final p in _players) {
      _send(p, {
        'type': 'result',
        'last': _round >= rounds,
        'points': points[p],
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
      for (final p in list) {'name': p.name!, 'score': p.score},
    ];
  }

  void _remove(_Player p) {
    if (_players.remove(p)) {
      if (_round == 0) _broadcastLobby();
      if (_players.isNotEmpty) _finishIfAllAnswered();
    }
    p.socket.destroy();
  }

  void _broadcastLobby() => _broadcast({
        'type': 'lobby',
        'rounds': rounds,
        'players': [for (final p in _players) p.name],
      });

  void _broadcast(Map<String, Object?> msg) {
    for (final p in [..._players]) {
      _send(p, msg);
    }
  }

  void _send(_Player p, Map<String, Object?> msg) {
    try {
      p.socket.writeln(jsonEncode(msg));
    } catch (_) {}
  }

  Future<void> stop() async {
    _timer?.cancel();
    for (final p in [..._players]) {
      p.socket.destroy();
    }
    _players.clear();
    await _server?.close();
  }
}
