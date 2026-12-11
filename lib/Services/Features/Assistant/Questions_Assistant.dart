/// Questions préparées par les écrans d'où l'on ouvre l'assistant (logique pure, testée).
///
/// Une question préparée est ÉCRITE dans le champ, jamais envoyée : l'utilisateur la relit, la complète,
/// et une erreur de toucher ne coûte pas une des 30 questions de l'heure.
class QuestionsAssistant {
  /// Détail d'une œuvre : un début de question à compléter, et deux questions toutes prêtes.
  static ({String debut, List<String> pretes}) pourOeuvre(String titre, {required bool estSerie}) {
    final t = titre.trim();
    return (
      debut: 'À propos de $t : ',
      pretes: estSerie
          ? ['Où regarder la suite de $t ?', 'Des œuvres dans le même genre que $t']
          : ['Où regarder $t en VF ?', 'Des films dans le même genre que $t'],
    );
  }

  /// Bibliothèque, recherche sans résultat : le texte tapé devient la question.
  static String pourRecherche(String recherche) => 'Où regarder ${recherche.trim()} ?';

  /// Tuile de l'Accueil, en fin de rangées.
  static const List<String> pourAccueil = ['Un anime court pour ce soir', 'Quoi de neuf cette semaine ?'];
}
