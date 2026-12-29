@Tags(['online'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:linha_do_tempo/net/online.dart';

/// Partida real pelo broker: anfitrião, convidado, uma rodada.
void main() {
  test('dois jogadores completam uma rodada online', () async {
    final host = await hostOnline(3, 'Anfitriao');
    final code = host.invite!.split(': ').last;
    final guest = await joinOnline(code, 'Convidado');

    final events = <String>[];
    final done = Future.wait([
      for (final session in [host, guest])
        session.link.messages.firstWhere((msg) {
          events.add('${msg['type']}');
          if (msg['type'] == 'error') throw Exception(msg['message']);
          if (msg['type'] == 'round') {
            session.link.send({
              'type': 'answer',
              'order': [0, 1, 2, 3, 4, 5],
            });
          }
          return msg['type'] == 'result';
        }),
    ]);

    await Future<void>.delayed(const Duration(seconds: 3));
    host.link.send({'type': 'ready'});
    guest.link.send({'type': 'ready'});
    await done.timeout(const Duration(seconds: 20),
        onTimeout: () => throw Exception('parou em: $events'));
    await guest.close();
    await host.close();
  }, timeout: const Timeout(Duration(seconds: 90)));

  test('convidado e anfitrião caem no meio da rodada e voltam', () async {
    final host = await hostOnline(3, 'Anfitriao');
    final code = host.invite!.split(': ').last;
    final guest = await joinOnline(code, 'Convidado');
    final seen = <String, List<Map<String, dynamic>>>{'h': [], 'g': []};
    host.link.messages.listen(seen['h']!.add);
    guest.link.messages.listen(seen['g']!.add);

    Future<void> wait(String who, String type) async {
      for (var i = 0; i < 100; i++) {
        if (seen[who]!.any((m) => m['type'] == type)) return;
        await Future<void>.delayed(const Duration(milliseconds: 300));
      }
      throw Exception('$who não recebeu $type: ${seen[who]}');
    }

    await Future<void>.delayed(const Duration(seconds: 3));
    host.link.send({'type': 'ready'});
    guest.link.send({'type': 'ready'});
    await wait('g', 'round');

    seen['g']!.clear();
    debugDropPlayer(guest);
    await wait('g', 'round'); // a sala reenvia a rodada

    seen['g']!.clear();
    seen['h']!.clear();
    debugDropHost(host);
    await wait('g', 'round');

    const answer = {
      'type': 'answer',
      'order': [0, 1, 2, 3, 4, 5],
    };
    host.link.send(answer);
    guest.link.send(answer);
    await wait('h', 'result');
    await wait('g', 'result');
    await guest.close();
    await host.close();
  }, timeout: const Timeout(Duration(seconds: 120)));
}
