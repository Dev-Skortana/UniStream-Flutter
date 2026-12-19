import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:unistream/Models/Recherche_Sites.dart';
import 'package:unistream/Services/Features/Assistant/Lecteur_Sse.dart';
import 'package:unistream/Services/Features/Recherche/Assembleur_Recherche.dart';

/// Vraies réponses de `POST /v1/recherches`, enregistrées sur le Pi le 16/12 (mise en service).
/// Si l'un de ces tests casse après une évolution du serveur, c'est que l'appli et le serveur ne disent
/// plus la même chose : à régler avant de toucher l'écran. Les scénarios difficiles (site injoignable,
/// 429, coupure) restent couverts par le faux flux.
Future<EtatRecherche> rejouerFichier(String nom, String saisie) async {
  final ignores = <String>[];
  final lignes = File('test/donnees/recherches/$nom.sse').readAsLinesSync();
  final evs = await LecteurSse.depuisLignes(Stream.fromIterable(lignes), ignore: ignores.add).toList();
  expect(ignores, isEmpty, reason: 'données SSE illisibles : $ignores');
  var e = EtatRecherche(saisie: saisie);
  for (final ev in evs) {
    e = AssembleurRecherche.appliquer(e, ev, trace: (m) => fail('évènement ou fiche refusé : $m'));
  }
  return e;
}

List<String> statuts(EtatRecherche e) => [for (final s in e.sites) '${s.nom}:${s.statut.name}'];

void main() {
  test('dandadan : catalogue de 3 œuvres, une fiche Anime-sama, deux sites « rien »', () async {
    final e = await rejouerFichier('recherche_dandadan', 'dandadan');
    expect(e.terminee, isTrue);
    expect(e.raisonFin, 'termine');
    expect(e.cache, isFalse);
    // ordre d'apparition (les « en_cours » juste après debut), pas l'ordre des réponses
    expect(statuts(e), ['Anime-sama:trouve', 'VoirDrama:rien', 'JustStream:rien']);
    expect(e.catalogue.map((o) => o.titre), ['DAN DA DAN', 'DAN DA DAN: Evil Eye', 'DAN DA DAN: First Encounter']);
    final f = e.fiches.single;
    expect(f.cle, 'JPMNDUBXQIVP|/catalogue/dandadan');
    expect(f.idOeuvre, 3747);
    expect(f.langues, ['vostfr']);
    expect(e.fichesDe('tmdb:tv:240411').single.cle, f.cle);
    expect(e.fichesDe(null), isEmpty);
    expect(e.injoignables, 0);
    // les deux films du catalogue n'ont aucune fiche
    expect(e.sansFiche.map((o) => o.nature), ['Film', 'Film']);
  });

  test('la même saisie relancée : servie par le cache, mêmes résultats', () async {
    final e = await rejouerFichier('recherche_cache', 'dandadan');
    expect(e.cache, isTrue);
    expect(e.sites.every((s) => s.cache), isTrue);
    expect(statuts(e), ['Anime-sama:trouve', 'VoirDrama:rien', 'JustStream:rien']);
    expect(e.fiches.single.cle, 'JPMNDUBXQIVP|/catalogue/dandadan');
  });

  test('lupin zero : l\'œuvre existe au catalogue, aucun site ne l\'a', () async {
    final e = await rejouerFichier('recherche_catalogue_seul', 'lupin zero');
    expect(e.fiches, isEmpty);
    expect(e.sansFiche.single.titre, 'Lupin Zero');
    expect(e.injoignables, 0, reason: 'tous ont répondu : « Pas trouvé », pas « Réessayer »');
    expect(statuts(e), ['Anime-sama:rien', 'VoirDrama:rien', 'JustStream:rien']);
  });

  test('saisie sans œuvre connue : catalogue vide, trois « rien »', () async {
    final e = await rejouerFichier('recherche_rien', 'zqxwv kjhgf');
    expect(e.catalogueRecu, isTrue);
    expect(e.catalogue, isEmpty);
    expect(e.fiches, isEmpty);
    expect(e.sansFiche, isEmpty);
    expect(e.avancement, 1.0);
  });
}
