import 'package:flutter_test/flutter_test.dart';
import 'package:linha_do_tempo/cards.dart';
import 'package:linha_do_tempo/game/room.dart';

void main() {
  test('ordem correta vale 6 pontos e encerra quando todos respondem', () {
    final last = <String, Map<String, Object?>>{};
    final room = GameRoom(rounds: 3, send: (id, msg) => last[id] = msg);
    room.onMessage('a', {'type': 'join', 'name': 'Ana'});
    room.next();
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
    expect(last['a']!['type'], 'result');
    expect(last['a']!['points'], 6);
    room.dispose();
  });
}
