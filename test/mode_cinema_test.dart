import 'package:flutter_test/flutter_test.dart';
import 'package:unistream/Services/Features/Lecture/Mode_Cinema.dart';
import 'package:unistream/Services/Features/Lecture/Navigation_Lecture.dart';

void main() {
  group('EtatCinema.depuisMessage', () {
    test('lecteur trouvé avec ses boutons', () {
      final e = EtatCinema.depuisMessage(
          '{"trouve":true,"chemin":"heuristique","largeur":390,"hauteur":219,"ms":2100,'
          '"lecteurs":[{"index":0,"libelle":" Lecteur 1 ","actif":true},{"index":1,"libelle":"Uqload"}]}');
      expect(e.trouve, isTrue);
      expect(e.lecteurs.map((l) => l.libelle), ['Lecteur 1', 'Uqload']);
      expect(e.lecteurs.first.actif, isTrue);
      expect(e.resume, 'heuristique · lecteur 390×219 · 2 lecteurs · 2,1 s');
    });

    test('rien trouvé, et message illisible = rien trouvé', () {
      expect(EtatCinema.depuisMessage('{"trouve":false,"ms":6015}').resume, 'rien trouvé · 6,0 s');
      expect(EtatCinema.depuisMessage('pas du json').trouve, isFalse);
      expect(EtatCinema.depuisMessage(null).trouve, isFalse);
    });

    test('boutons sans libellé ignorés', () {
      final e = EtatCinema.depuisMessage(
          '{"trouve":true,"lecteurs":[{"index":0,"libelle":"  "},{"index":1,"libelle":"Vidoza"}]}');
      expect(e.lecteurs.single.index, 1);
    });
  });

  group('lecteurSuivant', () {
    LecteurSite l(int i, {bool actif = false}) => LecteurSite(index: i, libelle: 'L$i', actif: actif);

    test('le suivant de l\'actif, en boucle', () {
      expect(lecteurSuivant([l(0), l(1, actif: true), l(2)]), 2);
      expect(lecteurSuivant([l(0), l(1), l(2, actif: true)]), 0);
    });
    test('aucun actif connu : le premier', () => expect(lecteurSuivant([l(0), l(1)]), 0));
    test('un seul lecteur : rien à essayer', () => expect(lecteurSuivant([l(0, actif: true)]), isNull));
  });

  group('sélecteurs du serveur', () {
    test('champ « lecture » lu, vide ignoré', () {
      final s = SelecteursLecture.depuisJson({'iframe': ' iframe#player ', 'boutons': ''});
      expect(s.lecteur, 'iframe#player');
      expect(s.boutons, isNull);
      expect(SelecteursLecture.depuisJson(null).lecteur, isNull);
    });

    test('emplacement facultatif (bloc du bouton ▶ avant le lecteur)', () {
      final s = SelecteursLecture.depuisJson(
          {'iframe': '#c iframe', 'emplacement': ' #episode-player-container '});
      expect(s.emplacement, '#episode-player-container');
      expect(s.vide, isFalse);
      expect(s.versJson()['emplacement'], '#episode-player-container');
      expect(SelecteursLecture.depuisJson({'iframe': ''}).vide, isTrue);
    });

    test('portés par la source, et gardés quand deux domaines fusionnent', () {
      Map<String, dynamic> src(String page) => {
            'site': 'JustStream',
            'statut': 'trouve',
            'page': page,
            'cible': 'episode',
            'langues': ['VF'],
            'lecture': {'iframe': 'iframe#player', 'boutons': '.players li'},
          };
      final (s, _) = NavigationLecture.depuisServeur({
        'sources': [src('https://juststreami.boats/e.html'), src('https://juststreami.lol/e.html')]
      });
      expect(s.single.selecteurs.lecteur, 'iframe#player');
      expect(s.single.selecteurs.boutons, '.players li');
    });
  });

  test('le script de fin embarque les sélecteurs en JSON (pas d\'injection)', () {
    final js = ScriptsCinema.fin(const SelecteursLecture(lecteur: 'iframe[title="a\'b"]'));
    expect(js, contains(r'"iframe":"iframe[title=\"a'));
    expect(js, contains("callHandler('cinema'"));
  });

  test('un <video> nu reçoit les commandes du navigateur en mode cinéma, rendues en page complète', () {
    final js = ScriptsCinema.fin(const SelecteursLecture());
    // posées partout où un lecteur est retenu…
    expect(RegExp(r"setAttribute\('data-us-lecteur', '1'\);\s*rendreCommandes\(lecteur\)").allMatches(js).length, 2);
    // …et retirées en page complète (le site y a ses propres commandes)
    expect(js, contains("html.classList.remove('us-cinema', 'us-attente');\n      retirerCommandes();"));
  });

  group('lecteur retenu par site', () {
    LecteurSite l(int i, String nom, {bool actif = false}) =>
        LecteurSite(index: i, libelle: nom, actif: actif);

    test('clé sans casse ni ponctuation', () {
      expect(cleLecteur('LECTEUR  Moon'), cleLecteur('lecteur moon'));
      expect(cleLecteur('Lecteur 2 · Sendvid (HS)'), 'lecteur2sendvidhs');
      // JustStream : la date d'ajout change d'un épisode à l'autre
      expect(cleLecteur('Lien 1 : voe Add: 26-11-2026 11:34 HDTV'),
          cleLecteur('Lien 1 : voe Add: 06-12-2026 00:20 HDTV'));
      expect(cleLecteur('Lien 1 : voe Add: 26-11-2026 11:34 HDTV'), 'lien1voehdtv');
    });

    test('le retenu est choisi s\'il est dans la page et pas déjà actif', () {
      final lecteurs = [l(0, 'LECTEUR myTV', actif: true), l(1, 'LECTEUR MOON')];
      expect(lecteurARetenir(lecteurs, cleLecteur('Lecteur Moon')), 1);
      expect(lecteurARetenir(lecteurs, cleLecteur('LECTEUR myTV')), isNull); // déjà actif
      expect(lecteurARetenir(lecteurs, cleLecteur('Uqload')), isNull); // absent de la page
      expect(lecteurARetenir(lecteurs, null), isNull);
    });
  });
}
