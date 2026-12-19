import 'dart:async';

import 'package:unistream/Models/Assistant.dart';
import 'package:unistream/Services/Features/Assistant/Source_Assistant.dart';
import 'package:unistream/Services/Features/Synchronisation/Api_Unistream.dart';

/// Source jouée sur le téléphone, sans serveur : rejoue des scénarios qui suivent le contrat
/// `/v1/assistant`, pour construire et tester l'écran avant que la route existe.
///
/// « cherche naruto », « trouve … », « où regarder … » : VRAIE recherche dans l'index (`/v1/rechercher`)
/// quand le serveur est configuré. Le texte autour reste écrit d'avance : sans modèle, rien ne comprend
/// la question ; seule la recherche est réelle.
///
/// Mots-clés dans la question pour voir les cas difficiles :
/// `#limite` (429) · `#panne` (503) · `#muet` (aucun évènement : 15 s puis abandon) ·
/// `#coupe` (fin limite_duree) · `#erreur` (évènement erreur) · `#inconnu` (évènements que l'appli ignore).
class FauxFluxAssistant implements SourceAssistant {
  /// Pause entre deux évènements (raccourcie dans les tests).
  final Duration pas;
  final ApiUnistream? _api;
  FauxFluxAssistant({this.pas = const Duration(milliseconds: 220), ApiUnistream? api}) : _api = api;

  /// « cherche naruto », « trouve Frieren ? », « où regarder dr stone » → le titre cherché.
  static final _demandeRecherche =
      RegExp(r"^\s*(?:cherche|recherche|trouve|o[uù] (?:regarder|voir))\s+(?:la suite d(?:e |')|)(.+?)(?:\s+en\s+(?:vf|vostfr))?\s*\??\s*$",
          caseSensitive: false);

  static String? titreCherche(String question) => _demandeRecherche.firstMatch(question)?.group(1);

  @override
  Future<Stream<EvenementSse>> demander(Map<String, dynamic> corps) async {
    final messages = (corps['messages'] as List).cast<Map>();
    final q = '${messages.last['content']}'.toLowerCase();
    await Future<void>.delayed(pas);
    if (q.contains('#limite')) {
      throw ApiUnistreamException('Limite de questions atteinte : 30 par heure',
          statut: 429, reessayerDans: const Duration(minutes: 18));
    }
    if (q.contains('#panne')) {
      throw ApiUnistreamException('Erreur du serveur UniStream (HTTP 503) : aucun modèle disponible', statut: 503);
    }
    if (q.contains('#muet')) return StreamController<EvenementSse>().stream; // ne se ferme jamais
    final titre = titreCherche('${messages.last['content']}');
    if (titre != null && _api != null) return _jouer(await _recherche(titre)); // refus du serveur : levé ici
    return _jouer(_scenario(q));
  }

  /// Une fiche par œuvre (la mieux classée), 6 au plus : le format des cartes est celui de /v1/rechercher.
  Future<List<EvenementSse>> _recherche(String titre) async {
    final r = await _api!.rechercher(titre, limite: 60);
    final parOeuvre = <Object?, Map<String, dynamic>>{};
    for (final x in r.resultats) {
      final m = (x as Map).cast<String, dynamic>();
      parOeuvre.putIfAbsent(m['oeuvre_id'], () => m);
    }
    final cartes = parOeuvre.values.take(6).toList();
    return [
      const EvenementSse('debut', {'id': 'faux-recherche'}),
      EvenementSse('etape', {'outil': 'recherche', 'libelle': 'Je cherche « $titre » dans l\'index…'}),
      if (cartes.isEmpty)
        ..._texte('Rien pour « $titre » dans l\'index. Essaie un autre titre, ou son nom japonais ou anglais.')
      else ...[
        ..._texte(parOeuvre.length > cartes.length
            ? 'Pour « $titre », l\'index donne ${parOeuvre.length} œuvres. Les ${cartes.length} plus proches :'
            : 'Pour « $titre », voici ce que l\'index connaît :'),
        EvenementSse('oeuvres', {'oeuvres': cartes}),
        ..._texte('(Démo : la recherche est réelle, mais aucun modèle ne lit encore ta question.)'),
        EvenementSse('action', {'type': 'ajouter', 'cle': cartes.first['cle']}),
      ],
      const EvenementSse('fin', {'raison': 'termine'}),
    ];
  }

  Stream<EvenementSse> _jouer(List<EvenementSse> evenements) async* {
    for (final e in evenements) {
      await Future<void>.delayed(pas);
      yield e;
    }
  }

  static List<EvenementSse> _texte(String phrase) => [
        // découpé en morceaux, comme un vrai flux
        for (final m in RegExp(r'\S+\s*').allMatches(phrase)) EvenementSse('texte', {'delta': m.group(0)!}),
      ];

  static List<EvenementSse> _scenario(String q) {
    final debut = [const EvenementSse('debut', {'id': 'faux-1'})];
    if (q.contains('#coupe')) {
      return [
        ...debut,
        const EvenementSse('etape', {'outil': 'liens', 'libelle': 'Je vérifie les langues de Dr Stone…'}),
        ..._texte('Pour Dr Stone, la saison 4 est sur deux sites. Je vérifie les langues dispo…'),
        const EvenementSse('fin', {'raison': 'limite_duree'}),
      ];
    }
    if (q.contains('#erreur')) {
      return [
        ...debut,
        const EvenementSse('etape', {'outil': 'recherche', 'libelle': 'Je cherche…'}),
        const EvenementSse('erreur', {'code': 'interne', 'message': 'Le modèle a renvoyé une réponse illisible.'}),
        const EvenementSse('fin', {'raison': 'erreur'}),
      ];
    }
    return [
      ...debut,
      if (q.contains('#inconnu')) const EvenementSse('suggestion', {'texte': 'évènement venu du futur'}),
      const EvenementSse('etape', {'outil': 'recherche', 'libelle': 'Je cherche sur 8 sites…'}),
      ..._texte('Tu regardes surtout des animes posés. Une série courte, et une que tu as déjà commencée :'),
      EvenementSse('oeuvres', {'oeuvres': [_frieren, _mushishi]}),
      ..._texte('Frieren est déjà chez toi : tu t\'es arrêté à l\'épisode 3. '
          'Anime-sama n\'a pas répondu, je n\'ai pas pu y chercher.'),
      const EvenementSse('action', {'type': 'regarder', 'cle': 'anime_sama|/catalogue/frieren', 'saison': 1, 'episode': 4}),
      const EvenementSse('action', {'type': 'ajouter', 'cle': 'voiranime|/anime/mushishi'}),
      if (q.contains('#inconnu')) const EvenementSse('action', {'type': 'teleporter', 'cle': 'x|y'}),
      const EvenementSse('fin', {'raison': 'termine'}),
    ];
  }

  static const Map<String, dynamic> _frieren = {
    'cle': 'anime_sama|/catalogue/frieren',
    'id_site': 'anime_sama',
    'site': 'Anime-sama',
    'url_fiche': 'https://anime-sama.example/catalogue/frieren',
    'titre': 'Frieren',
    'titre_oeuvre': 'Frieren',
    'oeuvre_id': 101,
    'famille': 'Anime',
    'categorie': 'Serie',
    'langues': ['VF', 'VOSTFR'],
    'url_poster': null,
    'score': 100,
  };

  static const Map<String, dynamic> _mushishi = {
    'cle': 'voiranime|/anime/mushishi',
    'id_site': 'voiranime',
    'site': 'VoirAnime',
    'url_fiche': 'https://voiranime.example/anime/mushishi',
    'titre': 'Mushishi',
    'titre_oeuvre': 'Mushishi',
    'oeuvre_id': 102,
    'famille': 'Anime',
    'categorie': 'Serie',
    'langues': ['VOSTFR'],
    'url_poster': null,
    'score': 90,
  };
}
