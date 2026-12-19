import 'package:flutter_test/flutter_test.dart';
import 'package:unistream/Services/Features/Assistant/Faux_Flux_Assistant.dart';
import 'package:unistream/Services/Features/Assistant/Questions_Assistant.dart';

void main() {
  test('Détail d\'une série : un début à compléter, la suite et le même genre', () {
    final q = QuestionsAssistant.pourOeuvre(' Dr Stone ', estSerie: true);
    expect(q.debut, 'À propos de Dr Stone : ');
    expect(q.pretes, ['Où regarder la suite de Dr Stone ?', 'Des œuvres dans le même genre que Dr Stone']);
  });

  test('Détail d\'un film : la VF plutôt que la suite', () {
    expect(QuestionsAssistant.pourOeuvre('Your Name', estSerie: false).pretes.first, 'Où regarder Your Name en VF ?');
  });

  test('recherche sans résultat : le texte tapé devient la question', () {
    expect(QuestionsAssistant.pourRecherche('  solo leveling '), 'Où regarder solo leveling ?');
  });

  test('la démo reconnaît les questions préparées et en tire le titre', () {
    expect(FauxFluxAssistant.titreCherche('Où regarder la suite de Dr Stone ?'), 'Dr Stone');
    expect(FauxFluxAssistant.titreCherche('Où regarder Your Name en VF ?'), 'Your Name');
    expect(FauxFluxAssistant.titreCherche("Où regarder la suite d'Overlord ?"), 'Overlord');
    expect(FauxFluxAssistant.titreCherche('Où regarder solo leveling ?'), 'solo leveling');
  });
}
