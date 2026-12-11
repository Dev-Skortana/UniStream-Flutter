import 'package:flutter_test/flutter_test.dart';
import 'package:unistream/Models/Ajout_Oeuvre.dart';
import 'package:unistream/Models/Assistant.dart';
import 'package:unistream/Services/Features/Assistant/Requete_Assistant.dart';
import 'package:unistream/Services/Features/Bibliotheque/Filtre_Bibliotheque.dart';
import 'package:unistream/Services/Features/Historique/Suivi_Visionnage.dart';

EchangeAssistant echange(String q, String reponse) => EchangeAssistant(q, SaisieAssistant.texte,
    ReponseAssistant(segments: [if (reponse.isNotEmpty) SegmentTexte(reponse)], fin: FinReponse.termine));

void main() {
  group('messages', () {
    test('historique puis la question, rôles alternés', () {
      final m = RequeteAssistant.messages([echange('q1', 'r1')], 'q2');
      expect(m.map((x) => (x['role'], x['content'])), [('user', 'q1'), ('assistant', 'r1'), ('user', 'q2')]);
    });

    test('au plus 10 messages, le premier venant de l\'utilisateur, le dernier aussi', () {
      final h = [for (var i = 0; i < 8; i++) echange('q$i', 'r$i')]; // 16 messages + 1
      final m = RequeteAssistant.messages(h, 'fin');
      expect(m.length, lessThanOrEqualTo(10));
      expect(m.first['role'], 'user');
      expect(m.last['content'], 'fin');
    });

    test('une réponse vide (panne) est retirée avec sa question', () {
      final m = RequeteAssistant.messages([echange('q1', ''), echange('q2', 'r2')], 'q3');
      expect(m.map((x) => x['content']), ['q2', 'r2', 'q3']);
    });

    test('les clés des cartes affichées partent avec la réponse ; pas de champ sans cartes', () {
      final carte = VersionTrouvee.depuisJson(
          {'cle': 'x|/a', 'id_site': 'x', 'url_fiche': 'u', 'titre': 'A', 'oeuvre_id': 1, 'famille': 'Anime'});
      final avec = ReponseAssistant(
          segments: [const SegmentTexte('voici'), SegmentOeuvres([carte])], fin: FinReponse.termine);
      const sans = ReponseAssistant(segments: [SegmentTexte('rien')], fin: FinReponse.termine);
      final m = RequeteAssistant.messages(
          [EchangeAssistant('q', SaisieAssistant.voix, avec), EchangeAssistant('q2', SaisieAssistant.texte, sans)], 'q3');
      expect(m[1]['oeuvres'], ['x|/a']);
      expect(m[3].containsKey('oeuvres'), isFalse);
    });
  });

  test('corps : contexte avec plateforme et saisie, bibliothèque seulement si fournie', () {
    final c = RequeteAssistant.corps(historique: const [], question: 'q', saisie: SaisieAssistant.voix, plateforme: 'tv');
    expect(c['contexte'], {'plateforme': 'tv', 'saisie': 'voix'});
  });

  group('résumé de la bibliothèque', () {
    final oeuvres = <OeuvreResumee>[
      (titre: 'A', famille: FamilleOeuvre.anime, cle: 'x|/a'),
      (titre: 'B', famille: FamilleOeuvre.live, cle: null),
      (titre: 'C', famille: FamilleOeuvre.drama, cle: 'y|/c'),
    ];
    final suivis = {
      'C': SuiviOeuvre(titre: 'C', derniereLecture: DateTime(2026, 12, 10), dernierLu: (2, 5)),
      'B': SuiviOeuvre(titre: 'B', derniereLecture: DateTime(2026, 12, 7)), // film
    };

    test('regardées d\'abord (la plus récente en tête), puis les autres dans l\'ordre reçu', () {
      final r = RequeteAssistant.resumeBibliotheque(oeuvres, suivis);
      expect((r['oeuvres'] as List).map((o) => o['titre']), ['C', 'B', 'A']);
    });

    test('famille vide pour le live action, clé null pour un titre non relié', () {
      final r = RequeteAssistant.resumeBibliotheque(oeuvres, const {});
      expect(r['oeuvres'], [
        {'titre': 'A', 'cle': 'x|/a', 'famille': 'Anime'},
        {'titre': 'B', 'cle': null, 'famille': ''},
        {'titre': 'C', 'cle': 'y|/c', 'famille': 'Drama'},
      ]);
    });

    test('en cours : saison et épisode pour une série, rien pour un film, date au jour', () {
      final r = RequeteAssistant.resumeBibliotheque(oeuvres, suivis);
      expect(r['en_cours'], [
        {'titre': 'C', 'saison': 2, 'episode': 5, 'vu_le': '2026-12-10'},
        {'titre': 'B', 'vu_le': '2026-12-07'},
      ]);
    });

    test('plafonds : 200 œuvres, 20 en cours', () {
      final beaucoup = [for (var i = 0; i < 250; i++) (titre: 't$i', famille: FamilleOeuvre.anime, cle: null)];
      final s = {for (var i = 0; i < 30; i++) 't$i': SuiviOeuvre(titre: 't$i', derniereLecture: DateTime(2026, 1, i + 1))};
      final r = RequeteAssistant.resumeBibliotheque(beaucoup, s);
      expect((r['oeuvres'] as List).length, 200);
      expect((r['en_cours'] as List).length, 20);
      expect((r['en_cours'] as List).first['titre'], 't29');
    });
  });
}
