import 'dart:async';

import 'package:unistream/Models/Assistant.dart';
import 'package:unistream/Services/Features/Recherche/Source_Recherche.dart';
import 'package:unistream/Services/Features/Synchronisation/Api_Unistream.dart';

/// Source jouée sur l'appareil, sans serveur : rejoue des scénarios qui suivent EXACTEMENT le contrat
/// `POST /v1/recherches` (§ 6 : évènements, champs, ordre garanti). Pour construire et tester l'écran
/// avant la mise en service de la route. Les vraies réponses enregistrées le 16/12 sont rejouées dans
/// `recherches_reelles_test.dart` ; ce faux flux garde les cas qu'elles ne montrent pas (injoignable, 429…).
///
/// Par défaut, Anime-sama trouve deux fiches, VoirDrama rien, JustStream une fiche. Mots-clés dans la
/// saisie pour les cas difficiles : `#rien` · `#injoignable` (JustStream ne répond pas) · `#limite` (429) ·
/// `#lent` (JustStream coupé, fin limite_duree) · `#coupe` (flux fermé sans `fin`) · `#muet` (aucun
/// évènement : abandon après 15 s de silence) · `#inconnu` (évènements et champs que l'appli ignore).
class FauxFluxRecherche implements SourceRecherche {
  /// Pause entre deux évènements (zéro dans les tests).
  final Duration pas;
  FauxFluxRecherche({this.pas = const Duration(milliseconds: 600)});

  // Identifiants de sites tels que le serveur les envoie (relevés dans les vraies réponses du 16/12).
  static const animeSama = ('JPMNDUBXQIVP', 'Anime-sama');
  static const voirDrama = ('ODPSHHKKCOVG', 'VoirDrama');
  static const justStream = ('KOHJMRARYVNC', 'JustStream');

  static String titreDe(String q) {
    final t = q.replaceAll(RegExp(r'#\w+'), '').trim();
    if (t.isEmpty) return 'Œuvre';
    return t.split(RegExp(r'\s+')).map((m) => m[0].toUpperCase() + m.substring(1)).join(' ');
  }

  @override
  Future<Stream<EvenementSse>> chercher(String q) async {
    final s = q.toLowerCase();
    await Future<void>.delayed(pas);
    if (s.contains('#limite')) {
      throw ApiUnistreamException('Limite de recherches atteinte : 20 par heure',
          statut: 429, reessayerDans: const Duration(minutes: 12));
    }
    if (s.contains('#muet')) return StreamController<EvenementSse>().stream; // ne se ferme jamais
    return _jouer(scenario(q));
  }

  /// Les évènements d'un scénario, sans les pauses (les tests les rejouent directement).
  static List<EvenementSse> scenario(String q) {
    final s = q.toLowerCase();
    final titre = titreDe(q);
    final cle = 'tmdb:tv:${titre.hashCode.abs() % 100000}';
    final sites = [animeSama, voirDrama, justStream];
    final evs = <EvenementSse>[
      const EvenementSse('debut', {'id': 'faux-recherche', 'cache': false}),
      for (final (id, nom) in sites) EvenementSse('site', {'id_site': id, 'nom': nom, 'statut': 'en_cours', 'cache': false}),
      EvenementSse('catalogue', {
        'oeuvres': [
          {'cle_catalogue': cle, 'titre': titre, 'titres_alternatifs': const [], 'annee': 2024, 'famille': 'Anime', 'nature': 'Série', 'affiche': null},
        ],
        'complet': true,
      }),
    ];
    if (s.contains('#inconnu')) {
      evs.add(const EvenementSse('statistiques', {'requetes': 7}));
    }
    if (s.contains('#rien')) {
      for (final (id, nom) in sites) {
        evs.add(EvenementSse('site', {'id_site': id, 'nom': nom, 'statut': 'rien', 'cache': false, 'duree_ms': 900}));
      }
      evs.add(const EvenementSse('fin', {'raison': 'termine'}));
      return evs;
    }
    evs
      ..add(EvenementSse('oeuvres', {
        'oeuvres': [
          _fiche(animeSama, titre, 'VOSTFR', 1, cle, inconnu: s.contains('#inconnu')),
          _fiche(animeSama, titre, 'VF', 2, cle),
        ]
      }))
      ..add(EvenementSse('site', {'id_site': animeSama.$1, 'nom': animeSama.$2, 'statut': 'trouve', 'cache': false, 'duree_ms': 1200}))
      ..add(EvenementSse('site', {'id_site': voirDrama.$1, 'nom': voirDrama.$2, 'statut': 'rien', 'cache': false, 'duree_ms': 800}));
    if (s.contains('#lent')) {
      // contrat : un site coupé par la limite de durée reçoit un état final (injoignable) avant fin
      evs
        ..add(EvenementSse('site', {'id_site': justStream.$1, 'nom': justStream.$2, 'statut': 'injoignable', 'cache': false}))
        ..add(const EvenementSse('fin', {'raison': 'limite_duree'}));
      return evs;
    }
    if (s.contains('#coupe')) return evs; // le flux se ferme sans fin
    if (s.contains('#injoignable')) {
      evs.add(EvenementSse('site', {'id_site': justStream.$1, 'nom': justStream.$2, 'statut': 'injoignable', 'cache': false}));
    } else {
      evs
        ..add(EvenementSse('oeuvres', {'oeuvres': [_fiche(justStream, titre, 'VF', 3, cle)]}))
        ..add(EvenementSse('site', {'id_site': justStream.$1, 'nom': justStream.$2, 'statut': 'trouve', 'cache': false, 'duree_ms': 2600}));
    }
    evs.add(const EvenementSse('fin', {'raison': 'termine'}));
    return evs;
  }

  /// Même format que /v1/rechercher, plus `cle_catalogue`. Identifiants d'œuvre fictifs (hors index réel).
  static Map<String, dynamic> _fiche((String, String) site, String titre, String langue, int n, String cleCatalogue,
      {bool inconnu = false}) {
    final chemin = '/catalogue/${titre.toLowerCase().replaceAll(' ', '-')}/${langue.toLowerCase()}';
    return {
      'cle': '${site.$1}|$chemin',
      'id_site': site.$1,
      'site': site.$2,
      'url_fiche': 'https://exemple.invalid$chemin',
      'titre': langue == 'VF' ? '$titre (VF)' : titre,
      'titre_oeuvre': titre,
      'oeuvre_id': 900000 + n,
      'famille': 'Anime',
      'categorie': 'Serie',
      'langues': [langue],
      'url_poster': null,
      'score': 100,
      'correspondance': 'mot',
      'nature': 'Série',
      'cle_catalogue': cleCatalogue,
      if (inconnu) 'champ_futur': {'a': 1},
    };
  }

  Stream<EvenementSse> _jouer(List<EvenementSse> evs) async* {
    for (final e in evs) {
      if (pas > Duration.zero) await Future<void>.delayed(pas);
      yield e;
    }
  }
}
