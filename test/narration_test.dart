import 'package:flutter_test/flutter_test.dart';
import 'package:unistream/Models/Assistant.dart';
import 'package:unistream/Services/Features/Assistant/Narration.dart';

ReponseAssistant rep(List<Segment> s, {bool fini = false}) =>
    ReponseAssistant(segments: s, fin: fini ? FinReponse.termine : FinReponse.enCours);

void main() {
  test('quand lire : selon le réglage et la façon dont la question a été posée', () {
    expect(Narration.doitLire(LectureReponses.quandJeParle, SaisieAssistant.voix), isTrue);
    expect(Narration.doitLire(LectureReponses.quandJeParle, SaisieAssistant.texte), isFalse);
    expect(Narration.doitLire(LectureReponses.toujours, SaisieAssistant.texte), isTrue);
    expect(Narration.doitLire(LectureReponses.jamais, SaisieAssistant.voix), isFalse);
  });

  test('seul le texte se lit, segments séparés par un espace', () {
    final r = rep([const SegmentEtape('recherche', 'Je cherche…'), const SegmentTexte('Deux idées :'), const SegmentTexte(' Bon film.')]);
    expect(Narration.texteALire(r), 'Deux idées : Bon film.');
  });

  test('nettoyage : Markdown, adresses, émojis, épisode en clair', () {
    expect(Narration.nettoyer('**Frieren** 🎬 : https://x.example/a'), 'Frieren :');
    expect(Narration.nettoyer('Reprendre S1 · É4'), 'Reprendre saison 1, épisode 4');
  });

  group('découpeur', () {
    test('rend les phrases complètes dès qu\'elles le sont, jamais une moitié', () {
      final d = DecoupeurPhrases();
      expect(d.avancer('Bonjour. Je che'), ['Bonjour.']);
      expect(d.avancer('Bonjour. Je cherche'), isEmpty);
      expect(d.avancer('Bonjour. Je cherche ! Voici'), ['Je cherche !']);
      expect(d.terminer('Bonjour. Je cherche ! Voici la fin'), ['Voici la fin']);
    });

    test('« 1.5 » et une ponctuation en toute fin ne coupent pas avant la suite', () {
      final d = DecoupeurPhrases();
      expect(d.avancer('Saison 1.5 disponible'), isEmpty);
      expect(d.avancer('Deux idées :'), isEmpty); // ponctuation en toute fin : on attend la suite
      expect(d.avancer('Deux idées : la première'), ['Deux idées :']);
    });
  });

  test('narrateur : suit la réponse qui s\'écrit, finit le reste, ne relit jamais', () {
    final dit = <String>[];
    final n = NarrateurReponse(dit.add);
    n.suivre(rep([const SegmentTexte('Tu aimes les animes posés. Une sé')]));
    n.suivre(rep([const SegmentTexte('Tu aimes les animes posés. Une série courte')]));
    n.suivre(rep([const SegmentTexte('Tu aimes les animes posés. Une série courte')], fini: true));
    n.suivre(rep([const SegmentTexte('Tu aimes les animes posés. Une série courte')], fini: true));
    expect(dit, ['Tu aimes les animes posés.', 'Une série courte']);
    n.reinitialiser();
    n.suivre(rep([const SegmentTexte('Autre réponse.')], fini: true));
    expect(dit.last, 'Autre réponse.');
  });

  test('bouton haut-parleur : toute la réponse en phrases', () {
    expect(NarrateurReponse.phrasesDe(rep([const SegmentTexte('Un. Deux ! Trois')], fini: true)), ['Un.', 'Deux !', 'Trois']);
  });
}
