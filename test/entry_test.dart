import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:linha_do_tempo/net/link.dart';

class _FakeLink implements PlayerLink {
  final controller = StreamController<Map<String, dynamic>>();
  @override
  Stream<Map<String, dynamic>> get messages => controller.stream;
  @override
  void send(Map<String, Object?> msg) {}
  @override
  Future<void> close() async {}
}

void main() {
  test('a resposta de entrada não se perde para a tela do jogo', () async {
    final link = _FakeLink();
    link.controller.add({'type': 'ready_state'});
    final (session, answer) = await waitEntry(Session(link: link));
    expect(answer['type'], 'ready_state');
    expect((await session.link.messages.first)['type'], 'ready_state');
    await session.close();
  });
}
