import 'package:flutter_test/flutter_test.dart';
import 'package:unistream/Models/Ajout_Oeuvre.dart';
import 'package:unistream/Models/Assistant.dart';
import 'package:unistream/Services/Features/Assistant/Presentation_Assistant.dart';

VersionTrouvee carte(String cle, String titre) => VersionTrouvee.depuisJson(
    {'cle': cle, 'id_site': 's', 'url_fiche': 'u', 'titre': titre, 'titre_oeuvre': titre, 'oeuvre_id': 1, 'famille': 'Anime'});

void main() {
  const ajouter = ActionProposee(TypeAction.ajouter, 'b');
  const regarder = ActionProposee(TypeAction.regarder, 'a', saison: 1, episode: 4);

  test('les actions consécutives forment une seule rangée ; un texte entre deux coupe la rangée', () {
    final b = PresentationAssistant.blocs([
      const SegmentTexte('x'),
      const SegmentAction(regarder),
      const SegmentAction(ajouter),
      const SegmentTexte('y'),
      const SegmentAction(ajouter),
    ]);
    expect(b.map((x) => x.runtimeType), [BlocSegment, BlocActions, BlocSegment, BlocActions]);
    expect((b[1] as BlocActions).actions, [regarder, ajouter]);
  });

  test('l\'œuvre d\'une action est cherchée parmi les cartes de la réponse', () {
    final segs = [SegmentOeuvres([carte('a', 'Frieren'), carte('b', 'Mushishi')])];
    expect(PresentationAssistant.oeuvreDe(ajouter, segs)?.titreOeuvre, 'Mushishi');
    expect(PresentationAssistant.oeuvreDe(const ActionProposee(TypeAction.ajouter, 'z'), segs), isNull);
  });

  group('libellés', () {
    final mushishi = carte('b', 'Mushishi');
    test('regarder : épisode si connu', () {
      expect(PresentationAssistant.libelle(regarder, null, possedee: true), 'Reprendre S1 · É4');
      expect(PresentationAssistant.libelle(const ActionProposee(TypeAction.regarder, 'a'), null, possedee: true),
          'Regarder');
    });
    test('ajouter : « Voir » si l\'œuvre est déjà dans la bibliothèque', () {
      expect(PresentationAssistant.libelle(ajouter, mushishi, possedee: false), 'Ajouter Mushishi');
      expect(PresentationAssistant.libelle(ajouter, mushishi, possedee: true), 'Voir Mushishi');
      expect(PresentationAssistant.libelle(ajouter, null, possedee: false), 'Ajouter');
    });
  });

  test('état de fin : rien quand tout va bien, un message sinon', () {
    expect(PresentationAssistant.etatFin(const ReponseAssistant(fin: FinReponse.termine)), isNull);
    expect(PresentationAssistant.etatFin(const ReponseAssistant()), isNull);
    expect(PresentationAssistant.etatFin(const ReponseAssistant(fin: FinReponse.limiteDuree)), contains('interrompue'));
    expect(PresentationAssistant.etatFin(const ReponseAssistant(fin: FinReponse.erreur, erreur: 'Oups')), 'Oups');
  });

  test('heure', () {
    expect(PresentationAssistant.heure(DateTime(2026, 12, 11, 22, 5)), '22 h 05');
  });
}
