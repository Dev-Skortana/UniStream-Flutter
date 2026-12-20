import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:unistream/Models/Assistant.dart';
import 'package:unistream/Models/Recherche_Sites.dart';
import 'package:unistream/Services/Features/Recherche/Assembleur_Recherche.dart';
import 'package:unistream/Services/Features/Recherche/Faux_Flux_Recherche.dart';
import 'package:unistream/Services/Features/Recherche/Regle_Saisie.dart';
import 'package:unistream/Services/Features/Recherche/Source_Recherche.dart';
import 'package:unistream/Services/Features/Synchronisation/Api_Unistream.dart';
import 'package:unistream/ViewModels/ViewModel_Recherche_Sites.dart';

/// Source pilotée à la main : chaque recherche ouvre un flux que le test remplit.
class SourceManuelle implements SourceRecherche {
  final saisies = <String>[];
  StreamController<EvenementSse>? flux;
  Object? refus;
  @override
  Future<Stream<EvenementSse>> chercher(String q) async {
    saisies.add(q);
    if (refus != null) throw refus!;
    flux = StreamController<EvenementSse>();
    return flux!.stream;
  }
}

Future<void> laisserPasser() => Future<void>.delayed(const Duration(milliseconds: 5));

Map<String, dynamic> fiche(String cle, {String? catalogue, int oeuvre = 1}) => {
      'cle': cle,
      'id_site': cle.split('|').first,
      'site': 'Site',
      'url_fiche': 'https://x.invalid/$cle',
      'titre': 'Titre',
      'oeuvre_id': oeuvre,
      'famille': 'Anime',
      'langues': ['VF'],
      'score': 100,
      'cle_catalogue': catalogue,
    };

void main() {
  group('RegleSaisie', () {
    test('seuil : sous 79 sur 100, ou aucun résultat, on cherche sur les sites', () {
      expect(RegleSaisie.chercherSurSites(null), isTrue);
      expect(RegleSaisie.chercherSurSites(78), isTrue);
      expect(RegleSaisie.chercherSurSites(79), isFalse);
      expect(RegleSaisie.chercherSurSites(100), isFalse);
    });

    test('normaliser : minuscules, sans accents, espaces réduits', () {
      expect(RegleSaisie.normaliser('  Kimi wa  KANATA '), 'kimi wa kanata');
      expect(RegleSaisie.normaliser('Pokémon Œuvre Ça'), 'pokemon oeuvre ca');
    });

    test('décider à la validation : même saisie, autre saisie, champ vide', () {
      expect(RegleSaisie.decider(saisieValidee: 'Dandadan', saisie: 'dandadan '), DecisionSaisie.garder);
      expect(RegleSaisie.decider(saisieValidee: 'dandadan', saisie: 'frieren'), DecisionSaisie.relancer);
      expect(RegleSaisie.decider(saisieValidee: null, saisie: 'frieren'), DecisionSaisie.relancer);
      expect(RegleSaisie.decider(saisieValidee: 'dandadan', saisie: '  '), DecisionSaisie.vider);
    });

    test('saisie valable : 2 à 100 caractères', () {
      expect(RegleSaisie.valable('a'), isFalse);
      expect(RegleSaisie.valable(' ab '), isTrue);
      expect(RegleSaisie.valable('x' * 101), isFalse);
    });

    test('saisie sans lettre ni chiffre refusée avant le serveur, toutes écritures acceptées', () {
      expect(RegleSaisie.motifRefus('???'), contains('lettre'));
      expect(RegleSaisie.motifRefus(' -- '), contains('lettre'));
      expect(RegleSaisie.motifRefus('ルパンゼロ'), isNull);
      expect(RegleSaisie.motifRefus('86'), isNull);
      expect(RegleSaisie.motifRefus('a'), 'Saisis au moins 2 caractères.');
      expect(RegleSaisie.valable('ダンダダン'), isTrue);
    });

    test('422 du serveur : message de saisie, pas « ne répond pas »', () {
      final m = ViewmodelRechercheSites.messageRefus(ApiUnistreamException('saisie', statut: 422));
      expect(m, contains('lettres'));
      expect(m, isNot(contains('ne répond pas')));
    });
  });

  group('AssembleurRecherche', () {
    test('scénario complet du faux flux : sites, catalogue, fiches, fin', () {
      final e = AssembleurRecherche.rejouer('dandadan', FauxFluxRecherche.scenario('dandadan'));
      expect(e.terminee, isTrue);
      expect(e.raisonFin, 'termine');
      expect([for (final s in e.sites) s.statut],
          [StatutSite.trouve, StatutSite.rien, StatutSite.trouve]);
      expect(e.catalogue.single.titre, 'Dandadan');
      expect(e.fiches, hasLength(3));
      expect(e.fichesDe(e.catalogue.single.cle), hasLength(3));
      expect(e.sansFiche, isEmpty);
      expect(e.injoignables, 0);
    });

    test('une fiche n\'est jamais ajoutée deux fois', () {
      final e = AssembleurRecherche.rejouer('x', [
        EvenementSse('oeuvres', {'oeuvres': [fiche('A|/1'), fiche('A|/1'), fiche('B|/2')]}),
        EvenementSse('oeuvres', {'oeuvres': [fiche('A|/1')]}),
      ]);
      expect([for (final f in e.fiches) f.cle], ['A|/1', 'B|/2']);
    });

    test('tolérant : évènement inconnu, fiche illisible, site sans statut connu sont ignorés', () {
      final e = AssembleurRecherche.rejouer('x', [
        const EvenementSse('statistiques', {'n': 1}),
        const EvenementSse('site', {'id_site': 'A', 'statut': 'bizarre'}),
        EvenementSse('oeuvres', {
          'oeuvres': [
            {'cle': 'sans oeuvre_id'},
            'pas une fiche',
            fiche('A|/1'),
          ]
        }),
      ]);
      expect(e.sites, isEmpty);
      expect(e.fiches.single.cle, 'A|/1');
    });

    test('fiche dont le groupe est inconnu ou null : « Autres résultats »', () {
      final e = AssembleurRecherche.rejouer('x', [
        const EvenementSse('catalogue', {
          'oeuvres': [{'cle_catalogue': 'tmdb:tv:1', 'titre': 'Un'}],
          'complet': false,
        }),
        EvenementSse('oeuvres', {
          'oeuvres': [fiche('A|/1', catalogue: 'tmdb:tv:1'), fiche('A|/2'), fiche('A|/3', catalogue: 'anilist:9')]
        }),
      ]);
      expect(e.catalogueComplet, isFalse);
      expect([for (final f in e.fichesDe('tmdb:tv:1')) f.cle], ['A|/1']);
      expect([for (final f in e.fichesDe(null)) f.cle], ['A|/2', 'A|/3']);
    });

    test('fin : un site encore en cours devient injoignable ; rien n\'est pris après la fin', () {
      final e = AssembleurRecherche.rejouer('x', [
        const EvenementSse('site', {'id_site': 'A', 'nom': 'A', 'statut': 'en_cours'}),
        const EvenementSse('catalogue', {'oeuvres': [{'cle_catalogue': 'tmdb:tv:1', 'titre': 'Un'}]}),
        const EvenementSse('fin', {'raison': 'limite_duree'}),
        EvenementSse('oeuvres', {'oeuvres': [fiche('A|/1')]}),
      ]);
      expect(e.sites.single.statut, StatutSite.injoignable);
      expect(e.injoignables, 1);
      expect(e.fiches, isEmpty);
      expect(e.sansFiche.single.titre, 'Un');
    });

    test('scénarios du faux flux : rien, injoignable, lent, inconnu', () {
      final rien = AssembleurRecherche.rejouer('q', FauxFluxRecherche.scenario('q #rien'));
      expect(rien.fiches, isEmpty);
      expect(rien.sansFiche, hasLength(1));
      expect(rien.injoignables, 0);

      final inj = AssembleurRecherche.rejouer('q', FauxFluxRecherche.scenario('q #injoignable'));
      expect(inj.injoignables, 1);
      expect(inj.fiches, hasLength(2));

      final lent = AssembleurRecherche.rejouer('q', FauxFluxRecherche.scenario('q #lent'));
      expect(lent.raisonFin, 'limite_duree');
      expect(lent.injoignables, 1);

      final inc = AssembleurRecherche.rejouer('q', FauxFluxRecherche.scenario('q #inconnu'));
      expect(inc.fiches, hasLength(3));
    });
  });

  group('ViewmodelRechercheSites', () {
    late SourceManuelle source;
    late DateTime horloge;
    late ViewmodelRechercheSites vm;

    setUp(() {
      source = SourceManuelle();
      horloge = DateTime(2026, 12, 15, 20);
      vm = ViewmodelRechercheSites(source: source, maintenant: () => horloge);
    });
    tearDown(() => vm.dispose());

    test('les évènements remplissent l\'état ; la fin arrête la recherche', () async {
      await vm.chercher('dandadan');
      expect(vm.enCours, isTrue);
      for (final ev in FauxFluxRecherche.scenario('dandadan')) {
        source.flux!.add(ev);
      }
      await laisserPasser();
      expect(vm.enCours, isFalse);
      expect(vm.etat.value!.fiches, hasLength(3));
      expect(vm.reessaiPropose, isFalse);
    });

    test('même saisie revalidée : rien ne repart (aucun quota)', () async {
      await vm.chercher('Dandadan');
      expect(await vm.chercher('dandadan '), DecisionSaisie.garder);
      expect(source.saisies, ['Dandadan']);
    });

    test('autre saisie : la recherche en cours s\'arrête, ses évènements tardifs ne comptent plus', () async {
      await vm.chercher('dandadan');
      final ancien = source.flux!;
      expect(await vm.chercher('frieren'), DecisionSaisie.relancer);
      ancien.add(EvenementSse('oeuvres', {'oeuvres': [fiche('A|/ancien')]}));
      await laisserPasser();
      expect(vm.saisieValidee.value, 'frieren');
      expect(vm.etat.value!.saisie, 'frieren');
      expect(vm.etat.value!.fiches, isEmpty);
      expect(source.saisies, ['dandadan', 'frieren']);
    });

    test('libellé « Résultats pour… » : le champ diffère de la recherche affichée', () async {
      await vm.chercher('dandadan');
      expect(vm.saisieModifiee('Dandadan'), isFalse);
      expect(vm.saisieModifiee('frie'), isTrue);
    });

    test('effacer (×) : arrêt et liste vide', () async {
      await vm.chercher('dandadan');
      vm.effacer();
      expect(vm.etat.value, isNull);
      expect(vm.saisieValidee.value, isNull);
      expect(await vm.chercher(''), DecisionSaisie.vider);
    });

    test('annuler : ce qui est trouvé reste ; revalider la même saisie relance', () async {
      await vm.chercher('dandadan');
      source.flux!.add(EvenementSse('oeuvres', {'oeuvres': [fiche('A|/1')]}));
      await laisserPasser();
      vm.annuler();
      expect(vm.etat.value!.raisonFin, 'annulee');
      expect(vm.etat.value!.fiches, hasLength(1));
      await vm.chercher('dandadan');
      expect(source.saisies, ['dandadan', 'dandadan']);
    });

    test('site injoignable : « Réessayer » proposé, grisé 30 s, puis la même saisie repart', () async {
      await vm.chercher('kimi wa kanata');
      for (final ev in FauxFluxRecherche.scenario('q #injoignable')) {
        source.flux!.add(ev);
      }
      await laisserPasser();
      expect(vm.reessaiPropose, isTrue);
      expect(vm.peutReessayer, isFalse);
      expect(await vm.reessayer(), isFalse);
      horloge = horloge.add(const Duration(seconds: 31));
      expect(vm.peutReessayer, isTrue);
      expect(await vm.reessayer(), isTrue);
      expect(source.saisies, ['kimi wa kanata', 'kimi wa kanata']);
    });

    test('flux fermé sans « fin » : terminée (coupure), sites en cours injoignables', () async {
      await vm.chercher('kimi wa kanata');
      for (final ev in FauxFluxRecherche.scenario('q #coupe')) {
        source.flux!.add(ev);
      }
      await source.flux!.close();
      await laisserPasser();
      expect(vm.etat.value!.raisonFin, 'coupure');
      expect(vm.etat.value!.injoignables, 1);
    });

    test('429 : pas de liste, message avec le délai du serveur ; la même saisie ne relance pas', () async {
      source.refus = ApiUnistreamException('limite', statut: 429, reessayerDans: const Duration(minutes: 12));
      await vm.chercher('kimi wa kanata');
      expect(vm.etat.value, isNull);
      expect(vm.refus.value, contains('12 min'));
      await vm.chercher('kimi wa kanata');
      expect(source.saisies, ['kimi wa kanata']);
    });

    test('saisie trop courte : pas d\'appel au serveur', () async {
      await vm.chercher('a');
      expect(source.saisies, isEmpty);
      expect(vm.refus.value, isNotNull);
    });

    test('silence de 15 s : abandon, sites en cours injoignables', () async {
      final vmCourt = ViewmodelRechercheSites(source: source, silenceMax: const Duration(milliseconds: 20));
      await vmCourt.chercher('kimi wa kanata');
      source.flux!.add(const EvenementSse('site', {'id_site': 'A', 'nom': 'A', 'statut': 'en_cours'}));
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(vmCourt.etat.value!.raisonFin, 'silence');
      expect(vmCourt.etat.value!.injoignables, 1);
      vmCourt.dispose();
    });
  });

  group('DisponibiliteRecherche', () {
    ApiUnistream api(http.Response Function() r) =>
        ApiUnistream(url: 'http://serveur', cle: 'k', client: MockClient((_) async => r()));

    test('champ recherches de /v1/sante : absent ou false masque, true montre, muet garde', () async {
      DisponibiliteRecherche.depuisSante(await api(() => http.Response(jsonEncode({'status': 'ok', 'recherches': true}), 200)).santeDetaillee());
      expect(DisponibiliteRecherche.disponible.value, isTrue);
      DisponibiliteRecherche.depuisSante(await api(() => http.Response('panne', 500)).santeDetaillee());
      expect(DisponibiliteRecherche.disponible.value, isTrue, reason: 'serveur muet : on garde');
      DisponibiliteRecherche.depuisSante(await api(() => http.Response(jsonEncode({'status': 'ok'}), 200)).santeDetaillee());
      expect(DisponibiliteRecherche.disponible.value, isFalse);
    });
  });
}
