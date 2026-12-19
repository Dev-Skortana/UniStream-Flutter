/// Clavier à l'écran de l'appli sur TV, en logique pure : disposition des
/// touches et édition du texte.
///
/// Pourquoi un clavier à nous : sur Android TV, le clavier du système
/// s'ouvre mais Flutter garde le focus, les flèches de la télécommande ne lui
/// parviennent jamais (issue Flutter 154924). Une grille de touches Flutter se
/// parcourt au D-pad comme les affiches.
///
/// L'édition se fait toujours en fin de texte : sur TV, pas de curseur à
/// déplacer (comme les claviers de Netflix ou YouTube).
class ClavierTv {
  ClavierTv._();

  static const List<List<String>> lettres = [
    ['a', 'b', 'c', 'd', 'e', 'f', 'g', 'h', 'i', 'j'],
    ['k', 'l', 'm', 'n', 'o', 'p', 'q', 'r', 's', 't'],
    ['u', 'v', 'w', 'x', 'y', 'z', "'", '-', '.', '?'],
    ['1', '2', '3', '4', '5', '6', '7', '8', '9', '0'],
  ];

  /// Même forme que [lettres] : une touche garde sa place (et le focus)
  /// quand on bascule d'une page à l'autre.
  static const List<List<String>> accents = [
    ['é', 'è', 'ê', 'ë', 'à', 'â', 'ç', 'ù', 'û', 'ü'],
    ['î', 'ï', 'ô', 'œ', 'æ', '!', ',', ':', ';', '&'],
    ['(', ')', '"', '/', '+', '=', '#', '@', '%', '*'],
    ['1', '2', '3', '4', '5', '6', '7', '8', '9', '0'],
  ];

  /// Les touches de la page demandée, en majuscules si [majuscules].
  static List<List<String>> page({required bool accents, required bool majuscules}) {
    final List<List<String>> p = accents ? ClavierTv.accents : lettres;
    if (!majuscules) return p;
    return [for (final ligne in p) [for (final t in ligne) majuscule(t)]];
  }

  /// `œ` → `Œ`, `ç` → `Ç` ; les signes restent tels quels.
  static String majuscule(String touche) => touche.toUpperCase();

  static String ajouter(String texte, String touche) => texte + touche;

  /// Ajoute une espace, sauf en tête ou après une autre espace.
  static String espace(String texte) =>
      texte.isEmpty || texte.endsWith(' ') ? texte : '$texte ';

  /// Retire le dernier caractère, emoji compris (deux unités UTF-16).
  static String effacer(String texte) {
    if (texte.isEmpty) return texte;
    final int n = texte.length;
    final int dernier = texte.codeUnitAt(n - 1);
    if (n >= 2 && dernier >= 0xDC00 && dernier <= 0xDFFF) {
      final int avant = texte.codeUnitAt(n - 2);
      if (avant >= 0xD800 && avant <= 0xDBFF) return texte.substring(0, n - 2);
    }
    return texte.substring(0, n - 1);
  }

  /// Caractère tapé sur un vrai clavier branché à la TV, ou null s'il ne
  /// s'écrit pas (flèches, OK, touches de commande).
  static String? caractereImprimable(String? caractere) {
    if (caractere == null || caractere.isEmpty) return null;
    final int c = caractere.runes.first;
    if (c < 0x20 || c == 0x7F) return null;
    // Zone d'usage privé : touches de fonction de certains claviers.
    if (c >= 0xE000 && c <= 0xF8FF) return null;
    return caractere;
  }
}
