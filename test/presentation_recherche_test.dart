import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:unistream/Models/Ajout_Oeuvre.dart';
import 'package:unistream/Models/Assistant.dart';
import 'package:unistream/Models/Recherche_Sites.dart';
import 'package:unistream/Services/Features/Ajout_Oeuvre/Convertisseur_Ajout.dart';
import 'package:unistream/Services/Features/Assistant/Lecteur_Sse.dart';
import 'package:unistream/Services/Features/Recherche/Assembleur_Recherche.dart';
import 'package:unistream/Services/Features/Recherche/Faux_Flux_Recherche.dart';
import 'package:unistream/Services/Features/Recherche/Presentation_Recherche.dart';
import 'package:unistream/Services/Features/Recherche/Source_Recherche.dart';
import 'package:unistream/Services/Features/Synchronisation/Api_Unistream.dart';
import 'package:unistream/ViewModels/ViewModel_Ajout_Oeuvre.dart';
import 'package:unistream/ViewModels/ViewModel_Recherche_Sites.dart';
import 'package:unistream/Views/Templates/Recherche_Sites_Widgets.dart';

Map<String, dynamic> fiche(String cle, int oeuvre, {String titre = 'T', int score = 70, String site = 's', String langue = 'VF'}) => {
      'cle': cle, 'id_site': site, 'site': site, 'url_fiche': 'u', 'titre': titre, 'titre_oeuvre': titre,
      'oeuvre_id': oeuvre, 'famille': 'Anime', 'langues': [langue], 'score': score,
    };

List<GroupeOeuvre> index(List<Map<String, dynamic>> f) =>
    ConvertisseurAjout.regrouper([for (final x in f) VersionTrouvee.depuisJson(x)]);

EtatRecherche etat(List<(Map<String, dynamic>, String?)> fiches,
        {List<OeuvreCatalogue> catalogue = const [], List<EtatSite> sites = const [], String? fin}) =>
    EtatRecherche(
      saisie: 'x',
      catalogue: catalogue,
      fiches: [for (final (f, _) in fiches) VersionTrouvee.depuisJson(f)],
      groupeDe: {for (final (f, c) in fiches) f['cle'] as String: c},
      sites: sites,
      terminee: fin != null,
      raisonFin: fin,
    );

/// Compte les recherches envoyées aux sites, puis rejoue le faux flux sans pause.
class SourceComptee implements SourceRecherche {
  final demandes = <String>[];
  final _faux = FauxFluxRecherche(pas: Duration.zero);
  @override
  Future<Stream<EvenementSse>> chercher(String q) {
    demandes.add(q);
    return _faux.chercher(q);
  }
}

Future<EtatRecherche> rejouer(String nom, String saisie) async {
  final lignes = File('test/donnees/recherches/$nom.sse').readAsLinesSync();
  return AssembleurRecherche.rejouer(saisie, await LecteurSse.depuisLignes(Stream.fromIterable(lignes)).toList());
}

void main() {
  group('fusion en une seule liste', () {
    test('sans recherche sur les sites : l\'index tel quel', () {
      final i = index([fiche('a', 1)]);
      expect(identical(PresentationRecherche.fusionner(i, null), i), isTrue);
    });

    test('les œuvres trouvées passent devant, étiquetées ; l\'index garde son ordre', () {
      final i = index([fiche('a', 1), fiche('b', 2, score: 60)]);
      final r = PresentationRecherche.fusionner(i, etat([(fiche('c', 3), null)]));
      expect(r.map((g) => g.idOeuvre), [3, 1, 2]);
      expect(r.map((g) => g.trouveeSurSites), [true, false, false]);
    });

    test('œuvre déjà dans l\'index : elle reste à sa place et gagne ses nouvelles versions, sans doublon', () {
      final i = index([fiche('a', 1), fiche('b', 2, score: 60)]);
      final r = PresentationRecherche.fusionner(i, etat([(fiche('b', 2), null), (fiche('b2', 2), null)]));
      expect(r.map((g) => g.idOeuvre), [1, 2]);
      expect(r.last.versions.map((v) => v.cle), ['b', 'b2']);
      expect(r.last.trouveeSurSites, isFalse);
    });

    test('même entrée du catalogue : une carte, chaque version garde son œuvre', () {
      const c = OeuvreCatalogue(cle: 'tmdb:tv:1', titre: 'Œuvre', annee: 2024);
      final r = PresentationRecherche.fusionner(
          const [], etat([(fiche('a', 1), c.cle), (fiche('b', 2), c.cle), (fiche('d', 4), null)], catalogue: [c]));
      expect(r.length, 2);
      expect(r.first.versions.map((v) => v.idOeuvre), [1, 2]);
      expect(r.first.annee, 2024);
      expect(r.last.annee, isNull);
    });

    test('vraie réponse « dandadan » : une œuvre, son année ; les films sans fiche ne sont pas listés', () async {
      final e = await rejouer('recherche_dandadan', 'dandadan');
      final g = PresentationRecherche.fusionner(const [], e).single;
      expect((g.idOeuvre, g.annee, g.trouveeSurSites), (3747, 2024, true));
      expect(PresentationRecherche.resume(e), ('1 œuvre trouvée sur les sites', ' · 3 interrogés'));
    });
  });

  group('résumé et introuvable', () {
    const muet = EtatSite('j', 'JustStream', StatutSite.injoignable);
    const rien = EtatSite('a', 'Anime-sama', StatutSite.rien);

    test('introuvable seulement si l\'index est pauvre et la recherche allée au bout', () {
      final e = etat(const [], sites: const [rien], fin: 'termine');
      expect(PresentationRecherche.introuvable(e, null), isTrue);
      expect(PresentationRecherche.introuvable(e, 70), isTrue);
      expect(PresentationRecherche.introuvable(e, 100), isFalse, reason: 'recherche lancée par le lien');
      expect(PresentationRecherche.introuvable(etat(const [], fin: 'annulee'), null), isFalse);
      expect(PresentationRecherche.introuvable(etat(const []), null), isFalse, reason: 'en cours');
    });

    test('un site muet est nommé, jamais confondu avec « rien »', () {
      final e = etat(const [], sites: const [rien, muet], fin: 'termine');
      expect(PresentationRecherche.resume(e), ('Rien de plus sur les sites', ' · 2 interrogés · 1 sans réponse'));
      expect(PresentationRecherche.libelleReessai(e), 'Réessayer JustStream');
    });

    test('autre titre à essayer : latin de préférence, jamais la saisie elle-même', () async {
      const o = OeuvreCatalogue(cle: 'c', titre: 'Les Carnets', titresAlternatifs: ['薬屋', 'Kusuriya']);
      expect(PresentationRecherche.titreAEssayer(o, 'les carnets'), 'Kusuriya');
      expect(PresentationRecherche.titreAEssayer(const OeuvreCatalogue(cle: 'c', titre: 'Été'), 'ete'), isNull);
      final lupin = (await rejouer('recherche_catalogue_seul', 'lupin zero')).sansFiche.single;
      expect(PresentationRecherche.titreAEssayer(lupin, 'lupin zero'), 'ルパンゼロ');
    });
  });

  group('frappe et validation (ViewModel de l\'ajout)', () {
    late SourceComptee source;
    late List<String> requetes;

    ViewmodelAjoutOeuvre creer(int score) {
      source = SourceComptee();
      requetes = [];
      final api = ApiUnistream(
          url: 'http://serveur',
          cle: 'k',
          client: MockClient((r) async {
            requetes.add('${r.url.path} ${r.url.queryParameters['q'] ?? ''}'.trim());
            return http.Response(
                jsonEncode({'resultats': score == 0 ? [] : [fiche('i', 1, score: score)], 'total': score == 0 ? 0 : 1}),
                200,
                headers: {'content-type': 'application/json; charset=utf-8'});
          }));
      final vm = ViewmodelAjoutOeuvre.pourLesTests(api, ViewmodelRechercheSites(source: source));
      addTearDown(vm.dispose);
      return vm;
    }

    setUp(() => DisponibiliteRecherche.disponible.value = true);
    tearDown(() => DisponibiliteRecherche.disponible.value = false);
    Future<void> laisserFinir() => Future<void>.delayed(const Duration(milliseconds: 50));

    test('index riche : les sites ne sont pas interrogés, le lien est proposé', () async {
      final vm = creer(100);
      await vm.valider('frieren');
      expect(source.demandes, isEmpty);
      expect(vm.proposerSites, isTrue);
      await vm.chercherSurLesSites();
      expect(source.demandes, ['frieren']);
      expect(vm.proposerSites, isFalse);
    });

    test('index pauvre : la validation cherche sur les sites, la frappe non', () async {
      final vm = creer(70);
      await vm.rechercher('dandadan'); // ce que fait la frappe, après 300 ms
      expect(source.demandes, isEmpty);
      await vm.valider('dandadan');
      await laisserFinir();
      expect(source.demandes, ['dandadan']);
      expect(vm.resultats.first.trouveeSurSites, isTrue);
      expect(vm.resultats.last.idOeuvre, 1, reason: 'la suggestion de l\'index reste dessous');
    });

    test('serveur sans la route : ni recherche d\'office, ni lien', () async {
      DisponibiliteRecherche.disponible.value = false;
      final vm = creer(0);
      await vm.valider('dandadan');
      expect(source.demandes, isEmpty);
      expect(vm.proposerSites, isFalse);
    });

    test('taper pendant une recherche affichée ne change rien ; même saisie revalidée : aucun quota', () async {
      final vm = creer(0);
      await vm.valider('dandadan');
      await laisserFinir();
      final avant = requetes.length;
      vm.saisir('frier');
      await Future<void>.delayed(ViewmodelAjoutOeuvre.delaiSaisie * 2);
      expect(requetes.length, avant, reason: 'la liste affichée reste celle de « dandadan »');
      await vm.valider(' Dandadan ');
      expect(requetes.length, avant);
      expect(source.demandes, ['dandadan']);
    });

    test('autre saisie validée : index d\'abord, puis les sites', () async {
      final vm = creer(0);
      await vm.valider('dandadan');
      await vm.valider('frieren');
      await laisserFinir();
      expect(requetes, ['/v1/rechercher dandadan', '/v1/rechercher frieren']);
      expect(source.demandes, ['dandadan', 'frieren']);
      expect(vm.sites.etat.value!.saisie, 'frieren');
    });

    test('champ vidé : la recherche sur les sites s\'efface', () async {
      final vm = creer(0);
      await vm.valider('dandadan');
      vm.saisir('');
      expect(vm.sites.saisieValidee.value, isNull);
      expect(vm.sites.etat.value, isNull);
      await laisserFinir();
      expect(vm.saisieIndex.value, isNull, reason: 'retour aux nouveautés');
    });
  });

  group('blocs de l\'écran, à 390 px', () {
    Future<void> poser(WidgetTester t, Widget w) async {
      t.view.physicalSize = const Size(390, 844);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(MaterialApp(
          home: Scaffold(body: ListView(padding: const EdgeInsets.all(16), children: [w]))));
    }

    testWidgets('progression : chaque site, Annuler', (t) async {
      var annule = 0;
      await poser(
          t,
          ProgressionSites(
            etat: etat([(fiche('a', 1, site: 'a'), null)], sites: const [
              EtatSite('a', 'Anime-sama', StatutSite.trouve),
              EtatSite('v', 'VoirDrama', StatutSite.rien),
              EtatSite('j', 'JustStream', StatutSite.enCours),
            ]),
            saisieModifiee: false,
            onAnnuler: () => annule++,
          ));
      expect(find.text('Recherche sur les sites…'), findsOneWidget);
      for (final nom in ['Anime-sama', 'VoirDrama', 'JustStream']) {
        expect(find.text(nom), findsOneWidget);
      }
      await t.tap(find.text('Annuler'));
      expect(annule, 1);
      expect(t.takeException(), isNull);
    });

    testWidgets('introuvable : « rien » et « pas de réponse », autre titre proposé', (t) async {
      String? cherche;
      await poser(
          t,
          IntrouvableSites(
            etat: etat(const [],
                catalogue: const [OeuvreCatalogue(cle: 'c', titre: 'Lupin Zero', annee: 2022, famille: 'Anime', nature: 'Série')],
                sites: const [
                  EtatSite('a', 'Anime-sama', StatutSite.rien),
                  EtatSite('j', 'JustStream', StatutSite.injoignable),
                ],
                fin: 'termine'),
            suggestions: false,
            reessaiPossibleA: null,
            onReessayer: () {},
            onChercher: (x) => cherche = x,
          ));
      expect(find.text('rien'), findsOneWidget);
      expect(find.text('pas de réponse'), findsOneWidget);
      expect(find.text('Réessayer JustStream'), findsOneWidget);
      expect(find.text('Anime · Série · 2022 · existe bien'), findsOneWidget);
      await t.tap(find.text('Chercher « Lupin Zero »'));
      expect(cherche, 'Lupin Zero');
      expect(t.takeException(), isNull);
    });

    testWidgets('« Réessayer » grisé tant que le délai court', (t) async {
      var essais = 0;
      await poser(
          t,
          BoutonReessayer(
              libelle: 'Réessayer',
              possibleA: DateTime.now().add(const Duration(minutes: 1)),
              onPressed: () => essais++));
      await t.tap(find.byType(FilledButton), warnIfMissed: false);
      expect(essais, 0);
      await t.pumpWidget(const SizedBox()); // arrête le minuteur
    });

    test('initiales de l\'affiche manquante', () {
      expect(AfficheOeuvre.initiales('Lupin Zero'), 'LZ');
      expect(AfficheOeuvre.initiales('Frieren'), 'FR');
      expect(AfficheOeuvre.initiales('…'), '?');
    });
  });
}
