import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unistream/Models/Ajout_Oeuvre.dart';
import 'package:unistream/Models/Recherche_Sites.dart';
import 'package:unistream/Services/Features/Ajout_Oeuvre/Convertisseur_Ajout.dart';
import 'package:unistream/Services/Features/Recherche/Presentation_Recherche.dart';
import 'package:unistream/Views/Templates/Recherche_Sites_Widgets.dart';

/// « Chercher partout », lot 3 : marque des versions trouvées à l'instant (variante A, point) et focus sur TV.

Map<String, dynamic> fiche(String cle, int oeuvre, {String site = 's'}) => {
      'cle': cle, 'id_site': site, 'site': site, 'url_fiche': 'u', 'titre': 'T', 'titre_oeuvre': 'T',
      'oeuvre_id': oeuvre, 'famille': 'Anime', 'langues': ['VF'], 'score': 70,
    };

List<GroupeOeuvre> index(List<Map<String, dynamic>> f) =>
    ConvertisseurAjout.regrouper([for (final x in f) VersionTrouvee.depuisJson(x)]);

EtatRecherche etat(List<Map<String, dynamic>> fiches,
        {List<EtatSite> sites = const [], List<OeuvreCatalogue> catalogue = const [], String? fin}) =>
    EtatRecherche(
      saisie: 'x',
      catalogue: catalogue,
      fiches: [for (final f in fiches) VersionTrouvee.depuisJson(f)],
      groupeDe: {for (final f in fiches) f['cle'] as String: null},
      sites: sites,
      terminee: fin != null,
      raisonFin: fin,
    );

void main() {
  group('versions trouvées à l\'instant', () {
    test('seules les fiches que l\'index ne montrait pas sont marquées', () {
      final i = index([fiche('a', 1), fiche('b', 2)]);
      final e = etat([fiche('b', 2), fiche('b2', 2), fiche('c', 3)]);
      expect(PresentationRecherche.versionsNouvelles(i, e), {'b2', 'c'});
    });

    test('sans recherche sur les sites, ou sans fiche : rien de marqué', () {
      final i = index([fiche('a', 1)]);
      expect(PresentationRecherche.versionsNouvelles(i, null), isEmpty);
      expect(PresentationRecherche.versionsNouvelles(i, etat(const [])), isEmpty);
    });

    test('légende : seulement si le point marque une version d\'une carte de l\'index', () {
      final i = index([fiche('a', 1)]);
      // nouvelle œuvre seule : l'étiquette « trouvé à l'instant » suffit
      final seule = etat([fiche('c', 3)]);
      final affiches1 = PresentationRecherche.fusionner(i, seule);
      expect(PresentationRecherche.legendePoint(affiches1, PresentationRecherche.versionsNouvelles(i, seule)), isFalse);
      // nouvelle version d'une œuvre de l'index : la légende explique le point
      final complement = etat([fiche('a2', 1)]);
      final affiches2 = PresentationRecherche.fusionner(i, complement);
      expect(PresentationRecherche.legendePoint(affiches2, PresentationRecherche.versionsNouvelles(i, complement)),
          isTrue);
    });
  });

  group('résumé : seulement ce que l\'index ne montrait pas', () {
    test('recherche refaite, fiches entrées dans l\'index : « rien de plus » (cas « naruto », 21/12)', () {
      final i = index([fiche('a', 1), fiche('b', 2)]);
      final e = etat([fiche('a', 1), fiche('b', 2)], fin: 'termine');
      expect(PresentationRecherche.resume(e, index: i).$1, 'Rien de plus sur les sites');
    });

    test('1 œuvre et 2 versions', () {
      final i = index([fiche('a', 1)]);
      final e = etat([fiche('a', 1), fiche('a2', 1), fiche('a3', 1), fiche('c', 3)], fin: 'termine');
      expect(PresentationRecherche.resume(e, index: i).$1, '1 œuvre et 2 versions trouvées sur les sites');
    });

    test('une seule version, au singulier', () {
      final i = index([fiche('a', 1)]);
      expect(PresentationRecherche.resume(etat([fiche('a2', 1)], fin: 'termine'), index: i).$1,
          '1 version trouvée sur les sites');
    });
  });

  group('œuvres trouvées sur les sites, en un bloc repliable', () {
    test('ouvert si l\'index n\'avait rien de bon, replié sinon', () {
      expect(PresentationRecherche.trouveesOuvertesParDefaut(null), isTrue);
      expect(PresentationRecherche.trouveesOuvertesParDefaut(52), isTrue);
      expect(PresentationRecherche.trouveesOuvertesParDefaut(79), isFalse);
      expect(PresentationRecherche.trouveesOuvertesParDefaut(100), isFalse);
    });

    testWidgets('en-tête : nombre, « Afficher » ou « Masquer », bascule au toucher et à OK', (t) async {
      var ouverte = false;
      var bascules = 0;
      await t.pumpWidget(MaterialApp(
          home: Scaffold(
              body: StatefulBuilder(
                  builder: (context, setState) => EnTeteTrouvees(
                      nombre: 14,
                      ouverte: ouverte,
                      onBascule: () => setState(() {
                            ouverte = !ouverte;
                            bascules++;
                          }))))));
      expect(find.text('14 œuvres trouvées sur les sites'), findsOneWidget);
      expect(find.text('Afficher'), findsOneWidget);
      await t.tap(find.text('Afficher'));
      await t.pump();
      expect(find.text('Masquer'), findsOneWidget);
      // à la télécommande : le parcours au clavier l'atteint, OK (Entrée) bascule
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.pump();
      await t.sendKeyEvent(LogicalKeyboardKey.enter);
      await t.pump();
      expect(bascules, 2);
      expect(find.text('Afficher'), findsOneWidget);
    });

    testWidgets('une seule œuvre : singulier', (t) async {
      await t.pumpWidget(MaterialApp(
          home: Scaffold(body: EnTeteTrouvees(nombre: 1, ouverte: true, onBascule: () {}))));
      expect(find.text('1 œuvre trouvée sur les sites'), findsOneWidget);
    });
  });

  group('écran, focus à la télécommande', () {
    Future<void> poser(WidgetTester t, Widget w) async {
      await t.pumpWidget(MaterialApp(home: Scaffold(body: ListView(children: [w]))));
    }

    testWidgets('résumé : légende du point affichée sur demande', (t) async {
      final e = etat([fiche('a2', 1)], sites: const [EtatSite('s', 'Anime-sama', StatutSite.trouve)], fin: 'termine');
      await poser(
          t, ResumeSites(etat: e, reessaiPossibleA: null, onReessayer: () {}, onRelancer: () {}, legendePoint: true));
      expect(find.text('= version trouvée à l\'instant'), findsOneWidget);
      expect(find.byType(PointNouveau), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('« Réessayer » grisé garde le focus ; OK n\'agit qu\'une fois le décompte fini', (t) async {
      final noeud = FocusNode();
      addTearDown(noeud.dispose);
      var essais = 0;
      Widget bouton(DateTime? a) => BoutonReessayer(
          libelle: 'Réessayer', possibleA: a, onPressed: () => essais++, focusNode: noeud);

      await poser(t, bouton(DateTime.now().add(const Duration(seconds: 30))));
      noeud.requestFocus();
      await t.pump();
      expect(noeud.hasFocus, isTrue, reason: 'un bouton désactivé ne prendrait pas le focus');
      await t.sendKeyEvent(LogicalKeyboardKey.select);
      expect(essais, 0);

      await poser(t, bouton(null));
      await t.pump();
      expect(noeud.hasFocus, isTrue);
      await t.sendKeyEvent(LogicalKeyboardKey.select);
      expect(essais, 1);
      // le toucher marche toujours
      await t.tap(find.text('Réessayer'));
      expect(essais, 2);
    });

    testWidgets('introuvable : les nœuds de focus atteignent « Réessayer » et l\'autre titre', (t) async {
      final reessai = FocusNode();
      final autre = FocusNode();
      addTearDown(reessai.dispose);
      addTearDown(autre.dispose);
      String? cherche;
      await poser(
          t,
          IntrouvableSites(
            etat: etat(const [],
                catalogue: const [
                  OeuvreCatalogue(cle: 'c', titre: 'Lupin Zero', annee: 2022, famille: 'Anime', nature: 'Série')
                ],
                sites: const [EtatSite('j', 'JustStream', StatutSite.injoignable)],
                fin: 'termine'),
            suggestions: false,
            reessaiPossibleA: null,
            onReessayer: () {},
            onChercher: (s) => cherche = s,
            focusReessai: reessai,
            focusAutreTitre: autre,
          ));
      reessai.requestFocus();
      await t.pump();
      expect(reessai.hasFocus, isTrue);
      autre.requestFocus();
      await t.pump();
      expect(autre.hasFocus, isTrue);
      await t.sendKeyEvent(LogicalKeyboardKey.enter);
      await t.pump();
      expect(cherche, 'Lupin Zero');
      expect(t.takeException(), isNull);
    });
  });
}
