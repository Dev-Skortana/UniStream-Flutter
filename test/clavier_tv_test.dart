import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unistream/Services/Features/Plateforme/Capacites_Plateforme.dart';
import 'package:unistream/Services/Features/Plateforme/Clavier_Tv.dart';
import 'package:unistream/Views/Templates/Saisie_Tv.dart';

void main() {
  group('ClavierTv (logique)', () {
    test('les deux pages ont la même forme', () {
      expect(ClavierTv.accents.length, ClavierTv.lettres.length);
      for (int l = 0; l < ClavierTv.lettres.length; l++) {
        expect(ClavierTv.accents[l].length, ClavierTv.lettres[l].length);
      }
    });

    test('majuscules : lettres et accents, signes inchangés', () {
      final p = ClavierTv.page(accents: true, majuscules: true);
      expect(p[0][0], 'É');
      expect(p[0][6], 'Ç');
      expect(p[1][3], 'Œ');
      expect(p[1][5], '!');
      expect(ClavierTv.page(accents: false, majuscules: true)[0][0], 'A');
    });

    test('espace : jamais en tête ni doublée', () {
      expect(ClavierTv.espace(''), '');
      expect(ClavierTv.espace('one'), 'one ');
      expect(ClavierTv.espace('one '), 'one ');
    });

    test('effacer : un caractère, un emoji entier, rien sur vide', () {
      expect(ClavierTv.effacer('abc'), 'ab');
      expect(ClavierTv.effacer('é'), '');
      expect(ClavierTv.effacer('a😀'), 'a');
      expect(ClavierTv.effacer(''), '');
    });

    test('clavier physique : seulement ce qui s\'écrit', () {
      expect(ClavierTv.caractereImprimable('a'), 'a');
      expect(ClavierTv.caractereImprimable('é'), 'é');
      expect(ClavierTv.caractereImprimable(null), isNull);
      expect(ClavierTv.caractereImprimable('\n'), isNull);
      expect(ClavierTv.caractereImprimable('\u{F700}'), isNull);
    });
  });

  group('SaisieTv', () {
    tearDown(() => CapacitesPlateforme.tvPourLesTests = false);

    Widget appli(TextEditingController c, {ValueChanged<String>? valider, ValueChanged<String>? change}) =>
        MaterialApp(
          home: Scaffold(
            body: SaisieTv(
              controleur: c,
              titre: 'Recherche',
              onValider: valider,
              onChanged: change,
              champ: TextField(controller: c),
            ),
          ),
        );

    testWidgets('hors TV : le champ tel quel', (tester) async {
      final c = TextEditingController();
      await tester.pumpWidget(appli(c));
      await tester.tap(find.byType(TextField));
      await tester.pumpAndSettle();
      expect(find.byType(ClavierTvFeuille), findsNothing);
    });

    testWidgets('sur TV : le clavier de l\'appli écrit dans le champ', (tester) async {
      CapacitesPlateforme.tvPourLesTests = true;
      final c = TextEditingController();
      String? valide;
      final List<String> changements = [];
      await tester.pumpWidget(appli(c, valider: (t) => valide = t, change: changements.add));

      await tester.tap(find.byType(SaisieTv));
      await tester.pumpAndSettle();
      expect(find.byType(ClavierTvFeuille), findsOneWidget);

      await tester.tap(find.text('a'));
      await tester.tap(find.text('b'));
      await tester.tap(find.text('Effacer'));
      await tester.tap(find.text('c'));
      await tester.pump();
      expect(c.text, 'ac');
      // L'écran du dessous n'est prévenu qu'une fois la frappe arrêtée.
      expect(changements, isEmpty);
      await tester.pump(const Duration(milliseconds: 400));
      expect(changements, ['ac']);

      await tester.tap(find.text('Valider'));
      await tester.pumpAndSettle();
      expect(find.byType(ClavierTvFeuille), findsNothing);
      expect(valide, 'ac');
    });
    testWidgets('sur TV : les flèches restent sur les touches', (tester) async {
      CapacitesPlateforme.tvPourLesTests = true;
      final c = TextEditingController();
      await tester.pumpWidget(appli(c));
      await tester.tap(find.byType(SaisieTv));
      await tester.pumpAndSettle();

      // De « a » vers la droite, jusqu'au milieu de la rangée : le focus ne
      // doit jamais se poser sur la feuille elle-même (défaut du 12/12).
      for (int i = 0; i < 5; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        await tester.pumpAndSettle();
      }
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pump();
      expect(c.text, 'f');

      // Retour ferme la feuille.
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(ClavierTvFeuille), findsNothing);
    });
  });
}
