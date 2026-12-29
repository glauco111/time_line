import 'package:flutter_test/flutter_test.dart';
import 'package:linha_do_tempo/cards.dart';
import 'package:linha_do_tempo/game/room.dart';

void main() {
  test('ordem correta vale 6 pontos e encerra quando todos respondem', () {
    final last = <String, Map<String, Object?>>{};
    final room = GameRoom(rounds: 3, send: (id, msg) => last[id] = msg);
    room.onMessage('a', {'type': 'join', 'name': 'Ana'});
    room.onMessage('a', {'type': 'ready'});
    expect(last['a']!['type'], 'ready_state'); // sozinho não começa
    room.onMessage('b', {'type': 'join', 'name': 'Bia'});
    room.onMessage('b', {'type': 'ready'});
    final facts = last['a']!['facts'] as List;
    final years = {
      for (final card in cards)
        for (final f in card) f.text: f.year,
    };
    final order = [...facts]
      ..sort((x, y) => years[x['text']]!.compareTo(years[y['text']]!));
    room.onMessage('a', {
      'type': 'answer',
      'order': [for (final f in order) f['id'] as int],
    });
    expect(last['a']!['type'], 'round'); // ainda falta a Bia
    room.onMessage('b', {'type': 'answer', 'order': [0, 1, 2, 3, 4, 5]});
    expect(last['a']!['type'], 'result');
    expect(last['a']!['points'], 6);
    room.dispose();
  });

  test('apelido repetido é recusado', () {
    final last = <String, Map<String, Object?>>{};
    final room = GameRoom(rounds: 3, send: (id, msg) => last[id] = msg);
    room.onMessage('a', {'type': 'join', 'name': 'Glauco'});
    room.onMessage('b', {'type': 'join', 'name': ' glauco '});
    expect(last['b']!['type'], 'error');
    expect(last['a']!['players'], hasLength(1));
    room.dispose();
  });

  test('no empate de pontos, menos tempo fica na frente', () {
    final last = <String, Map<String, Object?>>{};
    final room = GameRoom(rounds: 3, send: (id, msg) => last[id] = msg);
    for (final id in ['lento', 'rapido']) {
      room.onMessage(id, {'type': 'join', 'name': id});
    }
    for (final id in ['lento', 'rapido']) {
      room.onMessage(id, {'type': 'ready'});
    }
    const order = [0, 1, 2, 3, 4, 5];
    room.onMessage('lento', {'type': 'answer', 'order': order, 'ms': 30000});
    room.onMessage('rapido', {'type': 'answer', 'order': order, 'ms': 5000});
    final ranking = last['lento']!['ranking'] as List;
    expect(ranking.first['name'], 'rapido');
    expect(ranking.first['time'], 5000);
    room.dispose();
  });

  test('quem cai e volta continua na sala e recebe a rodada', () async {
    final last = <String, Map<String, Object?>>{};
    final room = GameRoom(
        rounds: 3, graceSeconds: 0, send: (id, msg) => last[id] = msg);
    for (final id in ['a', 'b']) {
      room.onMessage(id, {'type': 'join', 'name': id});
    }
    for (final id in ['a', 'b']) {
      room.onMessage(id, {'type': 'ready'});
    }
    room.onMessage('b', {'type': 'lost', 'conn': 1});
    room.onMessage('b', {'type': 'rejoin', 'conn': 2});
    expect(last['b']!['type'], 'round');
    expect(last['b']!['answered'], false);
    // Aviso atrasado da conexão antiga não remove ninguém.
    room.onMessage('b', {'type': 'lost', 'conn': 1});
    await Future<void>.delayed(const Duration(milliseconds: 20));
    const order = [0, 1, 2, 3, 4, 5];
    room.onMessage('a', {'type': 'answer', 'order': order});
    room.onMessage('b', {'type': 'answer', 'order': order});
    expect(last['b']!['type'], 'result');
    // Desta vez não volta a tempo.
    room.onMessage('b', {'type': 'lost', 'conn': 2});
    await Future<void>.delayed(const Duration(milliseconds: 20));
    room.onMessage('b', {'type': 'rejoin', 'conn': 3});
    expect(last['b']!['type'], 'error');
    room.dispose();
  });
}
