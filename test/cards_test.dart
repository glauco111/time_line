import 'package:flutter_test/flutter_test.dart';
import 'package:linha_do_tempo/cards.dart';

void main() {
  test('cada carta tem 6 fatos com anos diferentes', () {
    for (final (i, card) in cards.indexed) {
      expect(card, hasLength(6), reason: 'carta $i');
      expect({for (final f in card) f.year}, hasLength(6), reason: 'carta $i');
    }
  });

  test('nenhum fato se repete', () {
    final texts = [
      for (final card in cards)
        for (final f in card) f.text,
    ];
    expect(texts.toSet(), hasLength(texts.length));
  });
}
