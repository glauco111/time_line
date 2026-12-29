import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:linha_do_tempo/ui.dart';

void main() {
  testWidgets('pódio e confete cabem numa tela pequena', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    for (var players = 2; players <= 4; players++) {
      await tester.pumpWidget(MaterialApp(
        home: Celebration(
          child: Screen(children: [
            Podium(ranking: [
              for (var i = 0; i < players; i++)
                {'name': 'Nome bem comprido $i', 'score': 60 - i},
            ]),
          ]),
        ),
      ));
      await tester.pump(const Duration(seconds: 2));
      expect(tester.takeException(), isNull);
    }
    await tester.pumpWidget(const SizedBox());
  });
}
