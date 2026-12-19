import 'package:unistream/Models/Assistant.dart';
import 'package:unistream/Services/Features/Bibliotheque/Filtre_Bibliotheque.dart';
import 'package:unistream/Services/Features/Historique/Suivi_Visionnage.dart';

/// Une œuvre de la bibliothèque du téléphone, réduite à ce que le résumé envoie.
typedef OeuvreResumee = ({String titre, FamilleOeuvre famille, String? cle});

/// Corps de `POST /v1/assistant` (logique pure). Le serveur ne garde rien entre deux requêtes :
/// l'historique et le résumé de la bibliothèque partent avec chaque question.
class RequeteAssistant {
  static const maxMessages = 10;
  static const maxOeuvres = 200;
  static const maxEnCours = 20;

  static Map<String, dynamic> corps({
    required List<EchangeAssistant> historique,
    required String question,
    required SaisieAssistant saisie,
    required String plateforme, // telephone · tablette · tv · pc
    Map<String, dynamic>? bibliotheque,
  }) =>
      {
        'messages': messages(historique, question),
        'contexte': {
          'plateforme': plateforme,
          'saisie': saisie.name,
          if (bibliotheque != null) 'bibliotheque': bibliotheque,
        },
      };

  /// Les [maxMessages] derniers messages, le dernier venant de l'utilisateur.
  /// Une réponse sans texte ni carte (panne, annulation immédiate) n'apprend rien au modèle : elle est
  /// retirée, et sa question avec, pour ne pas envoyer deux questions de suite sans réponse entre elles.
  static List<Map<String, dynamic>> messages(List<EchangeAssistant> historique, String question) {
    final m = <Map<String, dynamic>>[];
    for (final e in historique) {
      final r = e.reponse;
      final cles = r.clesOeuvres;
      if (r.texte.trim().isEmpty && cles.isEmpty) continue;
      m.add({'role': 'user', 'content': e.question});
      m.add({'role': 'assistant', 'content': r.texte, if (cles.isNotEmpty) 'oeuvres': cles});
    }
    m.add({'role': 'user', 'content': question});
    // on coupe par le début ; si la coupe tombe sur une réponse, on retire aussi sa question orpheline
    var debut = m.length > maxMessages ? m.length - maxMessages : 0;
    if (m[debut]['role'] == 'assistant') debut++;
    return m.sublist(debut);
  }

  /// Résumé de la bibliothèque : d'abord les œuvres regardées le plus récemment (ce sont elles qui disent
  /// les goûts), puis les autres dans l'ordre reçu. Famille vide = live action, comme côté serveur.
  static Map<String, dynamic> resumeBibliotheque(
    List<OeuvreResumee> oeuvres,
    Map<String, SuiviOeuvre> suivis,
  ) {
    final recents = suivis.values.toList()..sort((a, b) => b.derniereLecture.compareTo(a.derniereLecture));
    final rang = {for (var i = 0; i < recents.length; i++) recents[i].titre: i};
    // deux listes plutôt qu'un seul tri : List.sort n'est pas stable, l'ordre reçu des autres serait perdu
    final regardees = oeuvres.where((o) => rang.containsKey(o.titre)).toList()
      ..sort((a, b) => rang[a.titre]!.compareTo(rang[b.titre]!));
    final autres = oeuvres.where((o) => !rang.containsKey(o.titre));

    return {
      'oeuvres': [
        for (final o in [...regardees, ...autres].take(maxOeuvres))
          {'titre': o.titre, 'cle': o.cle, 'famille': _famille(o.famille)},
      ],
      'en_cours': [
        for (final s in recents.take(maxEnCours))
          {
            'titre': s.titre,
            if (s.dernierLu case (final saison, final episode)) ...{'saison': saison, 'episode': episode},
            'vu_le': _jour(s.derniereLecture),
          },
      ],
    };
  }

  static String _famille(FamilleOeuvre f) => switch (f) {
        FamilleOeuvre.anime => 'Anime',
        FamilleOeuvre.drama => 'Drama',
        FamilleOeuvre.live => '',
      };

  static String _jour(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}
