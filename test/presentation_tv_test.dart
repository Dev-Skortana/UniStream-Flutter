import 'package:flutter_test/flutter_test.dart';
import 'package:unistream/Models/Ajout_Oeuvre.dart';
import 'package:unistream/Models/Assistant.dart';
import 'package:unistream/Services/Features/Assistant/Presentation_Assistant.dart';
import 'package:unistream/Services/Features/Assistant/Presentation_Tv.dart';

VersionTrouvee carte(String cle, String titre) => VersionTrouvee.depuisJson(
    {'cle': cle, 'id_site': 's', 'url_fiche': 'u', 'titre': titre, 'titre_oeuvre': titre, 'oeuvre_id': 1, 'famille': 'Anime'});

EchangeAssistant echange(String q, List<Segment> segs, {FinReponse fin = FinReponse.termine}) =>
    EchangeAssistant(q, SaisieAssistant.texte, ReponseAssistant(segments: segs, fin: fin));

void main() {
  test('aucun échange : rien à afficher (premier contact)', () {
    expect(PresentationTv.derniere([]), isNull);
  });

  test('seul le dernier échange est montré', () {
    final v = PresentationTv.derniere([
      echange('avant', [const SegmentTexte('vieux')]),
      echange('maintenant', [const SegmentTexte('neuf')]),
    ])!;
    expect(v.question, 'maintenant');
    expect(v.texte, 'neuf');
  });

  test('textes réunis, cartes sans doublon, actions gardées', () {
    const regarder = ActionProposee(TypeAction.regarder, 'a', saison: 1, episode: 4);
    final v = PresentationTv.derniere([
      echange('q', [
        const SegmentTexte('Deux séries. '),
        SegmentOeuvres([carte('a', 'Frieren'), carte('b', 'Mushishi')]),
        const SegmentTexte('Frieren est chez toi.'),
        SegmentOeuvres([carte('b', 'Mushishi'), carte('c', 'Aria')]),
        const SegmentAction(regarder),
      ]),
    ])!;
    expect(v.texte, 'Deux séries.\n\nFrieren est chez toi.');
    expect(v.oeuvres.map((o) => o.cle), ['a', 'b', 'c']);
    expect(v.actions, [regarder]);
    expect(v.enCours, isFalse);
    expect(v.attente, isNull);
  });

  test('en cours : la dernière étape sert de ligne d\'attente, sinon « Je réfléchis… »', () {
    final avecEtape = PresentationTv.derniere([
      echange('q', [const SegmentEtape('rechercher', 'Je cherche sur 8 sites…')], fin: FinReponse.enCours),
    ])!;
    expect(avecEtape.enCours, isTrue);
    expect(avecEtape.attente, 'Je cherche sur 8 sites…');

    final sansRien = PresentationTv.derniere([echange('q', [], fin: FinReponse.enCours)])!;
    expect(sansRien.attente, 'Je réfléchis…');
  });

  test('numéros des questions sur deux chiffres', () {
    expect(PresentationTv.rang(0), '01');
    expect(PresentationTv.rang(9), '10');
    expect(PresentationTv.questions, hasLength(4));
    expect(PresentationTv.relances.map((r) => r.$1), ['En VF', 'Autre chose', 'Plus court']);
  });

  test('réponse sans carte : les cartes de l\'échange précédent restent', () {
    final v = PresentationTv.derniere([
      echange('court ?', [SegmentOeuvres([carte('a', 'Dr Stone'), carte('b', 'Dandadan')])]),
      echange('Plutôt en VF', [const SegmentTexte('Les deux existent en VF.')]),
    ])!;
    expect(v.oeuvres.map((o) => o.cle), ['a', 'b']);
  });

  test('pendant la réponse, pas de cartes reprises (elles arrivent peut-être)', () {
    final v = PresentationTv.derniere([
      echange('court ?', [SegmentOeuvres([carte('a', 'Dr Stone')])]),
      echange('Plutôt en VF', [], fin: FinReponse.enCours),
    ])!;
    expect(v.oeuvres, isEmpty);
  });

  group('texte nettoyé (filet : le serveur doit l\'empêcher)', () {
    test('appel d\'outil écrit à la main', () {
      expect(
          PresentationAssistant.nettoyer('Lequel préfères-tu ?\n\n<call:montrer_oeuvres cles=["A|/x.html","B|/y.html"]/>'),
          'Lequel préfères-tu ?');
    });
    test('HTML, bouton et clé', () {
      expect(
          PresentationAssistant.nettoyer(
              'Je te conseille Dandadan.\n\n<br>\n<button>regarder</button> (cle: K|/s/19771-dan-da-dan.html, saison: 1, episode: 6)'),
          'Je te conseille Dandadan.');
    });
    test('un texte normal ne bouge pas', () {
      const t = 'Frieren (VF) : 28 épisodes, < 30 min chacun.';
      expect(PresentationAssistant.nettoyer(t), t);
    });
    test('détecteur : pollue() repère ce que le contrat du 12/12 interdit', () {
      expect(PresentationAssistant.pollue('Frieren (VF) : 28 épisodes, < 30 min chacun.'), isFalse);
      expect(PresentationAssistant.pollue('Voilà.<br>'), isTrue);
      expect(PresentationAssistant.pollue('<call:montrer_oeuvres cles=["A|/x"]/>'), isTrue);
      expect(PresentationAssistant.pollue('Dandadan (cle: K|/s/1.html)'), isTrue);
    });
  });
}
