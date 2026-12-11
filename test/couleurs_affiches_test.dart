import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unistream/Views/Helpers/Couleurs_Affiches.dart';

Uint8List image(List<(Color, int)> zones) {
  final b = BytesBuilder();
  for (final (c, n) in zones) {
    for (var i = 0; i < n; i++) {
      b.add([(c.r * 255).round(), (c.g * 255).round(), (c.b * 255).round(), (c.a * 255).round()]);
    }
  }
  return b.toBytes();
}

void main() {
  test('la teinte la plus présente l\'emporte, même face à beaucoup de gris', () {
    final c = CouleursAffiches.couleurDominante(image([
      (const Color(0xFF808080), 500), // gris : ne vote pas
      (const Color(0xFF2050D0), 200), // bleu
      (const Color(0xFFD03020), 80), // rouge
    ]))!;
    expect(HSVColor.fromColor(c).hue, closeTo(HSVColor.fromColor(const Color(0xFF2050D0)).hue, 15));
  });

  test('noir et blanc, ou pixels transparents seulement : pas de couleur', () {
    expect(CouleursAffiches.couleurDominante(image([(Colors.black, 50), (Colors.white, 50)])), isNull);
    expect(CouleursAffiches.couleurDominante(image([(const Color(0x002050D0), 50)])), isNull);
  });
}
