import 'package:unistream/Models/Assistant.dart';

/// Quand l'assistant lit ses réponses tout seul (réglage dans Outils).
enum LectureReponses {
  /// Question dictée → réponse lue ; question tapée → réponse écrite (par défaut).
  quandJeParle,
  toujours,
  /// Seul le bouton haut-parleur d'une réponse la lit.
  jamais,
}

/// Lecture à voix haute des réponses (logique pure, testée dans test/narration_test.dart).
class Narration {
  static bool doitLire(LectureReponses mode, SaisieAssistant saisie) => switch (mode) {
        LectureReponses.toujours => true,
        LectureReponses.jamais => false,
        LectureReponses.quandJeParle => saisie == SaisieAssistant.voix,
      };

  /// Le texte d'une réponse tel qu'il se lit : ses segments texte, séparés par un espace (les cartes
  /// et les boutons ne se lisent pas ; les lignes « Je cherche… » non plus).
  static String texteALire(ReponseAssistant r) => r.segments
      .whereType<SegmentTexte>()
      .map((s) => s.texte.trim())
      .where((t) => t.isNotEmpty)
      .join(' ');

  static final _url = RegExp(r'https?://\S+');
  static final _balises = RegExp(r'[*_#`>~|]');
  static final _emojis = RegExp(r'[\u{1F000}-\u{1FAFF}\u{2600}-\u{27BF}\u{FE0F}]', unicode: true);
  static final _episode = RegExp(r'\bS(\d+)\s*·\s*É(\d+)\b');
  static final _espaces = RegExp(r'\s+');

  /// Ce qu'une voix ne doit pas prononcer : Markdown, adresses, émojis ; « S1 · É4 » se dit en clair.
  static String nettoyer(String t) => t
      .replaceAll(_url, '')
      .replaceAllMapped(_episode, (m) => 'saison ${m[1]}, épisode ${m[2]}')
      .replaceAll(_balises, '')
      .replaceAll(_emojis, '')
      .replaceAll(' · ', ', ')
      .replaceAll(_espaces, ' ')
      .trim();
}

/// Découpe un texte qui S'ALLONGE (réponse en cours) en phrases complètes, dès qu'elles le sont : la
/// voix commence pendant que la réponse s'écrit, sans couper une phrase au milieu.
class DecoupeurPhrases {
  int _lu = 0;

  /// Fin de phrase : . ! ? … : suivis d'une espace, ou un saut de ligne.
  /// « 1.5 » ou « Dr. » collé à la suite ne coupent pas (pas d'espace après le point).
  static final _fin = RegExp(r'[.!?…:](?=\s)|\n');

  /// Les phrases complètes apparues depuis le dernier appel.
  List<String> avancer(String texte) {
    if (texte.length < _lu) _lu = 0; // texte remplacé (nouvelle réponse) : on repart du début
    final reste = texte.substring(_lu);
    final fins = _fin.allMatches(reste).toList();
    if (fins.isEmpty) return const [];
    final coupe = fins.last.end;
    _lu += coupe;
    return _phrases(reste.substring(0, coupe));
  }

  /// Réponse terminée : ce qui restait, même sans ponctuation finale.
  List<String> terminer(String texte) {
    final phrases = [...avancer(texte), ..._phrases(texte.substring(_lu))];
    _lu = texte.length;
    return phrases;
  }

  void reinitialiser() => _lu = 0;

  static List<String> _phrases(String bloc) {
    final out = <String>[];
    var debut = 0;
    for (final m in _fin.allMatches(bloc)) {
      out.add(bloc.substring(debut, m.end));
      debut = m.end;
    }
    out.add(bloc.substring(debut));
    return [for (final p in out.map(Narration.nettoyer)) if (p.isNotEmpty) p];
  }
}

/// Fait lire une réponse au fil de son arrivée : chaque mise à jour donne les phrases nouvelles à [dire].
class NarrateurReponse {
  final void Function(String phrase) dire;
  final DecoupeurPhrases _decoupeur = DecoupeurPhrases();
  bool _fini = false;

  NarrateurReponse(this.dire);

  /// Nouvelle question : on oublie la réponse précédente.
  void reinitialiser() {
    _decoupeur.reinitialiser();
    _fini = false;
  }

  void suivre(ReponseAssistant r) {
    if (_fini) return;
    final texte = Narration.texteALire(r);
    final phrases = r.terminee ? _decoupeur.terminer(texte) : _decoupeur.avancer(texte);
    phrases.forEach(dire);
    if (r.terminee) _fini = true;
  }

  /// Bouton haut-parleur : toute la réponse, d'un coup.
  static List<String> phrasesDe(ReponseAssistant r) => DecoupeurPhrases().terminer(Narration.texteALire(r));
}
