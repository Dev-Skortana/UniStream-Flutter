/// Règles de déclenchement de la recherche sur les sites (contrat du 15/12) et de la saisie modifiée
/// pendant une recherche (décidé le 15/12 après simulations). Logique pure, testée.
///
/// Principe : on décide à la VALIDATION, jamais pendant la frappe. Taper n'annule rien.
class RegleSaisie {
  /// Score de /v1/rechercher, de 0 à 100 : sous ce seuil, l'index est jugé pauvre.
  /// Repères du serveur : 100 titre exact, 80 titre qui commence par la saisie (ou l'inverse).
  static const int seuilScore = 79;

  /// Faut-il chercher sur les sites après la recherche dans l'index ? [meilleurScore] null : aucun résultat.
  static bool chercherSurSites(int? meilleurScore) => meilleurScore == null || meilleurScore < seuilScore;

  static const _sansAccent = {
    'à': 'a', 'â': 'a', 'ä': 'a', 'á': 'a', 'ã': 'a', 'å': 'a',
    'ç': 'c',
    'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e',
    'î': 'i', 'ï': 'i', 'í': 'i', 'ì': 'i',
    'ô': 'o', 'ö': 'o', 'ó': 'o', 'ò': 'o', 'õ': 'o',
    'ù': 'u', 'û': 'u', 'ü': 'u', 'ú': 'u',
    'ÿ': 'y', 'ý': 'y', 'ñ': 'n',
    'œ': 'oe', 'æ': 'ae',
  };

  /// Comme la clé de cache du serveur : minuscules, sans accents ; plus les espaces réduits.
  static String normaliser(String s) {
    final b = StringBuffer();
    for (final r in s.trim().toLowerCase().runes) {
      final c = String.fromCharCode(r);
      b.write(_sansAccent[c] ?? c);
    }
    return b.toString().replaceAll(RegExp(r'\s+'), ' ');
  }

  /// La saisie est-elle valable pour le serveur ?
  static bool valable(String s) => motifRefus(s) == null;

  /// Pourquoi la saisie ne partira pas au serveur, ou `null` si elle est valable :
  /// 2 à 100 caractères (espaces de bord retirés), dont au moins une lettre ou un
  /// chiffre, quelle que soit l'écriture (« ルパンゼロ » passe, « ??? » non : le
  /// serveur la refuserait en `422`).
  static String? motifRefus(String s) {
    final t = s.trim();
    if (t.length < 2) return 'Saisis au moins 2 caractères.';
    if (t.length > 100) return 'Saisis au plus 100 caractères.';
    if (!_lettreOuChiffre.hasMatch(t)) return 'Saisis un titre : au moins une lettre ou un chiffre.';
    return null;
  }

  static final _lettreOuChiffre = RegExp(r'[\p{L}\p{N}]', unicode: true);

  /// Validation d'une saisie : que faire de la recherche affichée ?
  static DecisionSaisie decider({required String? saisieValidee, required String saisie}) {
    if (saisie.trim().isEmpty) return DecisionSaisie.vider;
    if (saisieValidee != null && normaliser(saisieValidee) == normaliser(saisie)) return DecisionSaisie.garder;
    return DecisionSaisie.relancer;
  }
}

enum DecisionSaisie {
  /// Même saisie (normalisée) : rien ne repart, aucun quota consommé.
  garder,
  /// Autre saisie : arrêt de la recherche en cours, liste remplacée.
  relancer,
  /// Champ vidé : arrêt et liste vide.
  vider,
}
