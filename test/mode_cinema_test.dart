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

  group('FRAnime : liste à ouvrir, lancer, éviter, débloquer (contrat du 21/12)', () {
    const lecture = {
      'iframe': '#margin-player iframe',
      'emplacement': '#margin-player',
      'ouvrir': 'button[id^="headlessui-listbox-button"]',
      'boutons': '[role="listbox"] [role="option"]',
      'lancer': '#margin-player button.video-fill',
      'eviter': ['uqload'],
      'debloquer': 'Désactiver la protection',
    };

    test('les quatre clés sont lues', () {
      final s = SelecteursLecture.depuisJson(lecture);
      expect(s.ouvrir, 'button[id^="headlessui-listbox-button"]');
      expect(s.lancer, '#margin-player button.video-fill');
      expect(s.eviter, ['uqload']);
      expect(s.debloquer, 'Désactiver la protection');
      expect(SelecteursLecture.depuisJson({'debloquer': ' x '}).vide, isFalse);
      expect(SelecteursLecture.depuisJson({'eviter': ['uqload']}).vide, isFalse);
    });

    test('« eviter » : clés normalisées, 4 caractères au moins, texte seul accepté', () {
      expect(SelecteursLecture.depuisJson({'eviter': ['UQ-Load', 'vk', '', 3]}).eviter, ['uqload']);
      expect(SelecteursLecture.depuisJson({'eviter': 'Uqload'}).eviter, ['uqload']);
      expect(SelecteursLecture.depuisJson({'eviter': {'a': 1}}).eviter, isEmpty);
    });

    test('le script reçoit ouvrir et lancer, pas eviter ni debloquer (décidés côté appli)', () {
      final j = SelecteursLecture.depuisJson(lecture).versJson();
      expect(j['ouvrir'], isNotNull);
      expect(j['lancer'], isNotNull);
      expect(j.containsKey('eviter'), isFalse);
      expect(j.containsKey('debloquer'), isFalse);
    });

    test('trace lisible', () {
      expect(SelecteursLecture.depuisJson(lecture).trace,
          contains('eviter=uqload debloquer=« Désactiver la protection »'));
      expect(const SelecteursLecture(lecteur: 'x').trace, 'iframe=x boutons=- emplacement=-');
    });

    group('choix d\'office', () {
      LecteurSite l(int i, String nom, {bool actif = false}) =>
          LecteurSite(index: i, libelle: nom, actif: actif);
      const ev = ['uqload'];

      test('le lecteur actif à éviter est remplacé par le premier autre', () {
        final c = choixDOffice([l(0, 'Lecteur UQLOAD', actif: true), l(1, 'Lecteur VIDMOLY'), l(2, 'Lecteur SIBNET')], null, ev);
        expect(c?.index, 1);
        expect(c?.retenu, isFalse);
      });
      test('le retenu passe avant, même s\'il est à éviter (choix de l\'utilisateur)', () {
        final ls = [l(0, 'Lecteur VIDMOLY', actif: true), l(1, 'Lecteur UQLOAD')];
        expect(choixDOffice(ls, cleLecteur('Lecteur UQLOAD'), ev)?.index, 1);
        expect(choixDOffice(ls, cleLecteur('Lecteur UQLOAD'), ev)?.retenu, isTrue);
        expect(choixDOffice(ls, cleLecteur('Lecteur VIDMOLY'), ev), isNull); // déjà actif
      });
      test('rien à faire : actif non évité, tous évités, ou actif inconnu', () {
        expect(choixDOffice([l(0, 'Lecteur VIDMOLY', actif: true), l(1, 'Lecteur UQLOAD')], null, ev), isNull);
        expect(choixDOffice([l(0, 'Lecteur UQLOAD', actif: true), l(1, 'UQLOAD 2')], null, ev), isNull);
        expect(choixDOffice([l(0, 'Lecteur UQLOAD'), l(1, 'Lecteur VIDMOLY')], null, ev), isNull);
        expect(choixDOffice([l(0, 'Lecteur UQLOAD', actif: true), l(1, 'Lecteur VIDMOLY')], null, const []), isNull);
      });
      test('lecteurEvite compare sans casse ni ponctuation, par inclusion', () {
        expect(lecteurEvite('Lecteur UQ-LOAD (HD)', ev), isTrue);
        expect(lecteurEvite('Lecteur VIDMOLY', ev), isFalse);
      });
    });

    test('script : emplacement du serveur avant l\'heuristique, actif jamais rappuyé, protection par l\'avertissement', () {
      final js = ScriptsCinema.fin(SelecteursLecture.depuisJson(lecture));
      // la pub plein écran de FRAnime n'est plus prise pour le lecteur
      expect(js, contains('var place = placeDuServeur();'));
      expect(js, contains('lecteurReel(placeDuServeur() ? lecteur : null)'));
      // l'option active n'est jamais recliquée (elle rechargerait le lecteur)
      expect(js, contains('if (estActif(g.el)) { rendreCompte('));
      expect(js, contains("if (estActif(b[k])) { rendreCompte({ choix: g.libelle, resultat: 'déjà actif'"));
      // deux lecteurs de même nom (SMOOTHPRE) : retrouvés par leur rang
      expect(js, contains('groupe[h].libelle === g.libelle'));
      expect(js, contains('vus++ < rang'));
      // le stick met plusieurs secondes à réagir : 8 s pour retrouver l'option, 25 s pour relancer
      expect(js, contains('limite = depart + 8000'));
      expect(js, contains('limite = depart + 25000'));
      // ▶ recliqué si le lecteur n'arrive pas ou ne reste pas ; le résultat est toujours tracé
      expect(js, contains('clics < 3 && t - dernierClic >= 4000'));
      expect(js, contains("conclure('lecteur chargé')"));
      expect(js, contains("'▶ sans effet' : '▶ introuvable'"));
      // retrait de la protection : deux boutons de même texte, comptes rendus sur leur canal
      expect(js, contains("callHandler('cinema_action'"));
      expect(js, contains('premiers.indexOf(b) < 0'));
      expect(js, isNot(contains('checkbox')));
    });
  });
}
