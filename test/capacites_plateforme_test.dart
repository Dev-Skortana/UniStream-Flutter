import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unistream/Services/Features/Plateforme/Capacites_Plateforme.dart';

void main() {
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  test('Android : recherche sur l\'appareil et onglet intégré, pas de fenêtre', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    expect(CapacitesPlateforme.mobile, isTrue);
    expect(CapacitesPlateforme.rechercheAppareil, isTrue);
    expect(CapacitesPlateforme.ongletNavigateur, isTrue);
    expect(CapacitesPlateforme.fenetre, isFalse);
    expect(CapacitesPlateforme.bloqueursContenu, isTrue);
  });

  for (final p in [TargetPlatform.windows, TargetPlatform.linux]) {
    test('$p : serveur seul, navigateur du système, plein écran de fenêtre', () {
      debugDefaultTargetPlatformOverride = p;
      expect(CapacitesPlateforme.bureau, isTrue);
      expect(CapacitesPlateforme.rechercheAppareil, isFalse);
      expect(CapacitesPlateforme.ongletNavigateur, isFalse);
      expect(CapacitesPlateforme.fenetre, isTrue);
      expect(CapacitesPlateforme.bloqueursContenu, isFalse);
    });
  }
}
