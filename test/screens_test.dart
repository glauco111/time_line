import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:linha_do_tempo/main.dart';
import 'package:linha_do_tempo/net/link.dart';
import 'package:linha_do_tempo/ui.dart';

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
  testWidgets('todas as telas cabem em um celular pequeno', (tester) async {
    tester.view.physicalSize = const Size(360, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final link = _FakeLink();
    await tester.pumpWidget(MaterialApp(
      home: GamePage(
        session:
            Session(link: link, invite: 'Código da sala: AB2CD', next: () {}),
      ),
    ));

    Future<void> show(Map<String, dynamic> msg) async {
      link.controller.add(msg);
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));
      expect(tester.takeException(), isNull, reason: '${msg['type']}');
    }

    const name = 'Um apelido bem grande';
    final ranking = [
      for (var i = 0; i < 4; i++) {'name': name, 'score': 12 - i, 'time': 59900},
    ];
    final facts = [
      for (var i = 0; i < 6; i++)
        {'id': i, 'text': 'Um acontecimento histórico com nome longo $i'},
    ];
    await show({
      'type': 'ready_state',
      'players': [
        {'name': name, 'ready': true},
      ],
    });
    await show(
        {'type': 'round', 'round': 1, 'rounds': 3, 'seconds': 60, 'facts': facts});
    await show({
      'type': 'result',
      'last': true,
      'points': 6,
      'correct': [
        for (final f in facts) {'text': f['text'], 'year': -776},
      ],
      'ranking': ranking,
    });
    // Abre na ordem correta e permite ver as próprias respostas.
    var tabs = tester.widget<SegmentedButton<bool>>(
        find.byType(SegmentedButton<bool>));
    expect(tabs.selected, {false});
    await tester.tap(find.text('Minhas Respostas'));
    await tester.pump(const Duration(seconds: 2));
    tabs = tester.widget(find.byType(SegmentedButton<bool>));
    expect(tabs.selected, {true});
    expect(tester.takeException(), isNull);
    await show({'type': 'end', 'ranking': ranking});
    expect(find.byType(Podium), findsOneWidget);
    expect(find.byType(Confetti), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  // Larguras e alturas úteis de celulares, já sem as barras do navegador.
  for (final size in const [
    Size(320, 480),
    Size(375, 550),
    Size(390, 660),
    Size(412, 800),
  ]) {
    testWidgets('os 6 fatos aparecem sem rolar em $size', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final link = _FakeLink();
      await tester.pumpWidget(MaterialApp(
        theme: appTheme,
        home: GamePage(session: Session(link: link)),
      ));
      link.controller.add({
        'type': 'round',
        'round': 1,
        'rounds': 3,
        'seconds': 60,
        'facts': [
          for (var i = 0; i < 6; i++)
            {'id': i, 'text': 'Um acontecimento histórico com nome longo $i'},
        ],
      });
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(tester.takeException(), isNull);
      expect(find.byType(FactCard), findsNWidgets(6));
      final button = tester.getTopLeft(find.text('Confirmar')).dy;
      for (final card in find.byType(FactCard).evaluate()) {
        final box = card.renderObject! as RenderBox;
        final bottom = box.localToGlobal(Offset(0, box.size.height)).dy;
        expect(bottom, lessThanOrEqualTo(button));
      }
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('ajuda abre na tela inicial', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: HomePage()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Como jogar'));
    await tester.pumpAndSettle();
    expect(find.text('Entendi!'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
