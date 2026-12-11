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
    expect(CapacitesPlateforme.filtrePub, ModeFiltrePub.parRequete);
    expect(CapacitesPlateforme.cadreNavigationFiable, isTrue);
  });

  test('Linux : la WebView ne distingue pas page principale et iframes', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    expect(CapacitesPlateforme.cadreNavigationFiable, isFalse);
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    expect(CapacitesPlateforme.cadreNavigationFiable, isTrue);
  });

  for (final p in [TargetPlatform.windows, TargetPlatform.linux]) {
    test('$p : serveur seul, navigateur du système, plein écran de fenêtre', () {
      debugDefaultTargetPlatformOverride = p;
      expect(CapacitesPlateforme.bureau, isTrue);
      expect(CapacitesPlateforme.rechercheAppareil, isFalse);
      expect(CapacitesPlateforme.ongletNavigateur, isFalse);
      expect(CapacitesPlateforme.fenetre, isTrue);
    });
  }

  test('Filtre de pub : par requête sur Android et Windows, natif sur WebKit', () {
    final attendu = {
      TargetPlatform.android: ModeFiltrePub.parRequete,
      TargetPlatform.windows: ModeFiltrePub.parRequete,
      TargetPlatform.linux: ModeFiltrePub.natif,
      TargetPlatform.iOS: ModeFiltrePub.natif,
      TargetPlatform.macOS: ModeFiltrePub.natif,
    };
    attendu.forEach((p, mode) {
      debugDefaultTargetPlatformOverride = p;
      expect(CapacitesPlateforme.filtrePub, mode, reason: '$p');
    });
  });

  test('Voix : partout sauf Linux ; raccourci d\'icône sur mobile seulement', () {
    final attendu = {
      TargetPlatform.android: (true, true),
      TargetPlatform.iOS: (true, true),
      TargetPlatform.windows: (true, false),
      TargetPlatform.macOS: (true, false),
      TargetPlatform.linux: (false, false),
    };
    attendu.forEach((p, a) {
      debugDefaultTargetPlatformOverride = p;
      expect((CapacitesPlateforme.voixEntree, CapacitesPlateforme.raccourcisIcone), a, reason: '$p');
      expect(CapacitesPlateforme.voixSortie, CapacitesPlateforme.voixEntree, reason: '$p');
    });
  });
}
