import 'package:flutter_test/flutter_test.dart';
import 'package:gathering_datas_videos_from_web/gathering_datas_videos_from_web.dart';
import 'package:unistream/Models/Ajout_Oeuvre.dart';
import 'package:unistream/Services/Features/Ajout_Oeuvre/Convertisseur_Ajout.dart';

VersionTrouvee version({String famille = 'Anime', String? categorie = 'Serie', int oeuvre = 1, String site = 'Vostfree'}) =>
    VersionTrouvee.depuisJson({
      'cle': 'vostfree|/x',
      'id_site': 'vostfree',
      'site': site,
      'url_fiche': 'https://vostfree.example/x',
      'titre': 'Lazarus (VF)',
      'titre_oeuvre': 'Lazarus',
      'oeuvre_id': oeuvre,
      'famille': famille,
      'categorie': categorie,
      'langues': ['vf'],
      'url_poster': 'https://img.example/p.jpg',
      'score': 100,
    });

void main() {
  group('type complet', () {
    test('famille + catégorie connues', () {
      expect(ConvertisseurAjout.typeComplet(famille: 'Anime', categorie: 'Film', episodesParSaison: {}),
          (EnumerationFulltypeVideo.Film_Anime, true));
      expect(ConvertisseurAjout.typeComplet(famille: 'Drama', categorie: 'Serie', episodesParSaison: {}),
          (EnumerationFulltypeVideo.Serie_Drama, true));
      expect(ConvertisseurAjout.typeComplet(famille: '', categorie: 'Film', episodesParSaison: {}),
          (EnumerationFulltypeVideo.Film_Film, true));
    });
    test('catégorie inconnue : plusieurs épisodes ⇒ série, sinon série à vérifier', () {
      expect(ConvertisseurAjout.typeComplet(famille: 'Anime', categorie: null, episodesParSaison: {1: 12}),
          (EnumerationFulltypeVideo.Serie_Anime, true));
      expect(ConvertisseurAjout.typeComplet(famille: 'Anime', categorie: 'Autre', episodesParSaison: {}),
          (EnumerationFulltypeVideo.Serie_Anime, false));
    });
  });

  test('saison unique rangée en saison 1, saisons illisibles ignorées', () {
    expect(ConvertisseurAjout.episodes([{'numero': 3, 'episodes': 12}]), {1: 12});
    expect(
        ConvertisseurAjout.episodes([
          {'numero': 2, 'episodes': 10},
          {'numero': 1, 'episodes': 24},
          {'numero': 3, 'episodes': null},
        ]),
        {1: 24, 2: 10});
  });

  test('genres : champ liste {valeur} et rubriques du site écartées', () {
    final g = [{'valeur': 'Séries'}, {'valeur': 'Comédie'}, {'valeur': 'Romance'}, {'valeur': 'Séries VOSTFR'}, {'valeur': 'Films'}];
    expect(ConvertisseurAjout.genres(g), ['Comédie', 'Romance']);
    expect(ConvertisseurAjout.liste([{'valeur': 'U.S.A.'}]), ['U.S.A.']);
  });

  test('la langue lue sur la fiche complète la version', () {
    final v = VersionTrouvee.depuisJson({'cle': 'k', 'id_site': 's', 'url_fiche': 'u', 'titre': 'Boomerang (2019)',
      'oeuvre_id': 3, 'langues': []});
    final a = ConvertisseurAjout.apercu(v, {'champs': {}, 'saisons': [], 'langues': ['VOSTFR']}, dejaPresent: false);
    expect(a.version.libelleLangues, 'VOSTFR');
  });

  test('listes : chaîne ou liste, sans doublon ni vide', () {
    expect(ConvertisseurAjout.liste('Action, Comédie, ,action'), ['Action', 'Comédie']);
    expect(ConvertisseurAjout.liste(['Japon']), ['Japon']);
    expect(ConvertisseurAjout.liste(null), isEmpty);
  });

  test('aperçu puis RegisterData : épisodes numérotés à partir de 1', () {
    final a = ConvertisseurAjout.apercu(
        version(),
        {
          'champs': {'synopsis': ' Un monde… ', 'annee': 2025, 'duree': '24', 'genres': ['Action'], 'studios': 'MAPPA'},
          'saisons': [
            {'numero': 1, 'episodes': 3}
          ],
        },
        dejaPresent: false);
    expect((a.titre, a.synopsis, a.dateParution, a.dureeMinutes, a.studio), ('Lazarus (VF)', 'Un monde…', DateTime(2025), 24, 'MAPPA'));
    final r = ConvertisseurAjout.versRegisterData(a, lienAffiche: '/docs/video posters/p.jpg');
    expect(r.fullType_Video, EnumerationFulltypeVideo.Serie_Anime);
    expect(r.dictionnarySaisonWithEpisodeThem, {1: [1, 2, 3]});
    expect((r.duree.hour, r.duree.minute), (0, 24));
    expect(r.lien_Affiche, '/docs/video posters/p.jpg');
  });

  test('un film n\'a pas d\'épisodes même si le site en compte un', () {
    final a = ConvertisseurAjout.apercu(version(categorie: 'Film'), {'champs': {}, 'saisons': [{'numero': 1, 'episodes': 1}]},
        dejaPresent: false);
    expect(ConvertisseurAjout.versRegisterData(a, lienAffiche: '').dictionnarySaisonWithEpisodeThem, isEmpty);
  });

  test('regroupement par œuvre', () {
    final g = ConvertisseurAjout.regrouper([version(oeuvre: 2), version(oeuvre: 1), version(oeuvre: 2, site: 'Anime-sama')]);
    expect({for (final x in g) x.idOeuvre: x.versions.length}, {2: 2, 1: 1});
    expect(g.firstWhere((x) => x.idOeuvre == 2).versions.first.site, 'Anime-sama'); // tri par site
  });

  group('liste et filtres', () {
    VersionTrouvee v(int oeuvre, String cle, List<String> langues, {String famille = 'Anime', String titre = 'X'}) =>
        VersionTrouvee.depuisJson({
          'cle': cle, 'id_site': 's', 'site': 'S', 'url_fiche': 'u', 'titre': titre, 'titre_oeuvre': 'Œ$oeuvre',
          'oeuvre_id': oeuvre, 'famille': famille, 'langues': langues, 'score': 50,
        });
    final groupes = ConvertisseurAjout.regrouper([
      v(1, 'a|vf', ['vf'], titre: 'Lazarus (VF)'),
      v(1, 'b|vo', ['vostfr']),
      v(2, 'c|vo', ['vostfr'], famille: 'Drama'),
      v(3, 'd|?', [], famille: ''),
    ]);
    const bib = EtatBibliotheque(titres: {'Lazarus (VF)'}); // œuvre 1 présente par son titre (pas encore reliée)

    List<GroupeOeuvre> filtrer(List<GroupeOeuvre> g, FiltresAjout f) => ConvertisseurAjout.filtrer(g, f);

    test('une seule liste : l\'œuvre dont j\'ai une version y reste, avec ses autres versions', () {
      final tous = filtrer(groupes, const FiltresAjout());
      expect(tous.map((g) => g.idOeuvre), [1, 2, 3]);
      expect([for (final g in tous) ConvertisseurAjout.dansBibliotheque(g, bib)], [true, false, false]);
      final vo = tous.first.versions.firstWhere((x) => x.cle == 'b|vo');
      expect(ConvertisseurAjout.possedee(vo, bib), isFalse, reason: 'cette version-là reste à ajouter');
    });

    test('un lien Oeuvres_Liens suffit, même si le titre diffère', () {
      const b = EtatBibliotheque(oeuvres: {2});
      expect([for (final g in groupes) if (ConvertisseurAjout.dansBibliotheque(g, b)) g.idOeuvre], [2]);
    });

    test('une langue inconnue n\'est jamais exclue ; famille vide = live action', () {
      final anime = filtrer(groupes, const FiltresAjout(langues: {'vf'}, familles: {'Anime'}));
      // œuvre 1 : seule sa version VF reste ; œuvre 2 (VOSTFR, Drama) exclue ; œuvre 3 (live action) exclue
      expect({for (final g in anime) g.idOeuvre: g.versions.length}, {1: 1});
      final live = filtrer(groupes, const FiltresAjout(familles: {familleLiveAction}));
      expect(live.map((g) => g.idOeuvre), [3]);
      expect(familleAffichee(''), 'Live action');
    });

    test('Séries / Films : catégorie inconnue ou « Autre » gardée', () {
      VersionTrouvee c(int oeuvre, String? categorie) => VersionTrouvee.depuisJson({
            'cle': 'k$oeuvre', 'id_site': 's', 'url_fiche': 'u', 'titre': 'T', 'oeuvre_id': oeuvre,
            'famille': '', 'categorie': categorie, 'langues': [],
          });
      final g = ConvertisseurAjout.regrouper([c(1, 'Film'), c(2, 'Serie'), c(3, null), c(4, 'Autre')]);
      expect(filtrer(g, const FiltresAjout(categories: {'Film'})).map((x) => x.idOeuvre).toSet(), {1, 3, 4});
      expect(filtrer(g, const FiltresAjout(categories: {'Film', 'Serie'})).length, 4);
    });

    test('Séries / Films : catégorie inconnue, la nature décide (cas « Boruto - Naruto Next Generations », 21/12)', () {
      VersionTrouvee c(int oeuvre, String? categorie, String? nature) => VersionTrouvee.depuisJson({
            'cle': 'k$oeuvre', 'id_site': 's', 'url_fiche': 'u', 'titre': 'T', 'oeuvre_id': oeuvre,
            'famille': 'Anime', 'categorie': categorie, 'nature': nature, 'langues': [],
          });
      final g = ConvertisseurAjout.regrouper(
          [c(1, null, 'Série'), c(2, null, 'Film d\'animation'), c(3, null, 'OVA'), c(4, 'Serie', 'Film')]);
      // la catégorie de la fiche passe avant la nature ; OVA reste « inconnue », donc gardée
      expect(filtrer(g, const FiltresAjout(categories: {'Film'})).map((x) => x.idOeuvre).toSet(), {2, 3});
      expect(filtrer(g, const FiltresAjout(categories: {'Serie'})).map((x) => x.idOeuvre).toSet(), {1, 3, 4});
    });

    test('langues du serveur en majuscules : le filtre VF les trouve', () {
      final g = ConvertisseurAjout.regrouper([v(5, 'e', ['VF'])]);
      expect(filtrer(g, const FiltresAjout(langues: {'vf'})).single.versions.single.libelleLangues, 'VF');
    });

    test('groupe partiel seulement si toutes ses versions le sont', () {
      VersionTrouvee c(String cle, String type) => VersionTrouvee.depuisJson({
            'cle': cle, 'id_site': 's', 'url_fiche': 'u', 'titre': 'T', 'oeuvre_id': 7, 'langues': [],
            'correspondance': type,
          });
      expect(ConvertisseurAjout.regrouper([c('a', 'partielle'), c('b', 'debut')]).single.partielle, isFalse);
      expect(ConvertisseurAjout.regrouper([c('a', 'partielle')]).single.partielle, isTrue);
    });

    test('nouveautés : ordre du serveur conservé', () {
      final g = ConvertisseurAjout.regrouper([v(9, 'x', []), v(4, 'y', []), v(9, 'z', [])], trier: false);
      expect(g.map((x) => x.idOeuvre), [9, 4]);
    });
  });

  group('recherche par œuvre (fiches sœurs)', () {
    VersionTrouvee f(String cle, String titre, {bool soeur = false, String site = 'Vostfree'}) =>
        VersionTrouvee.depuisJson({
          'cle': cle, 'id_site': 's', 'site': site, 'url_fiche': 'u', 'titre': titre,
          'titre_oeuvre': 'Shingeki no Kyojin', 'oeuvre_id': 5097, 'famille': 'Anime', 'langues': ['VF'],
          'score': 90, 'correspondance': 'mot', if (soeur) 'par_oeuvre': true,
        });
    final versions = [
      f('a', "L'attaque des Titans Saison 1 FRENCH"),
      f('b', "L'attaque des Titans Saison 2 FRENCH"),
      f('c', 'Shingeki no Kyojin', soeur: true, site: 'Anime-sama'),
    ];
    final g = ConvertisseurAjout.regrouper(versions).single;

    test('une seule œuvre, au titre de l\'œuvre, avec ses trois fiches', () {
      expect(g.titreOeuvre, 'Shingeki no Kyojin');
      expect(g.versions.length, 3);
      expect(g.versions.where((v) => v.parOeuvre).single.site, 'Anime-sama');
      expect(g.partielle, isFalse);
    });

    test('« trouvé : … » seulement si le titre trouvé diffère de celui de l\'œuvre', () {
      expect(ConvertisseurAjout.titreTrouve(g), "L'attaque des Titans Saison 1 FRENCH");
      final direct = ConvertisseurAjout.regrouper([f('c', 'Shingeki no Kyojin (VF)')]).single;
      expect(ConvertisseurAjout.titreTrouve(direct), isNull);
    });

    test('deux puces identiques sont départagées par la saison', () {
      // List.sort n'est pas stable : l'ordre des deux puces Vostfree n'est pas garanti, leurs libellés si
      expect([for (final v in g.versions) ConvertisseurAjout.libelleVersion(v, g.versions)],
          unorderedEquals(['VF · Anime-sama', 'VF · Vostfree · S1', 'VF · Vostfree · S2']));
      final sansSaison = [f('x', 'Truc'), f('y', 'Truc bis')];
      expect([for (final v in sansSaison) ConvertisseurAjout.libelleVersion(v, sansSaison)],
          ['VF · Vostfree · 1', 'VF · Vostfree · 2']);
    });
  });

  test('œuvre trouvée par un autre nom : « trouvé : Attack on Titan »', () {
    final v = VersionTrouvee.depuisJson({
      'cle': 'a', 'id_site': 's', 'site': 'Anime-sama', 'url_fiche': 'u', 'titre': 'Shingeki no Kyojin',
      'titre_oeuvre': 'Shingeki no Kyojin', 'oeuvre_id': 5097, 'famille': 'Anime', 'langues': ['vostfr'],
      'score': 89, 'correspondance': 'mot', 'par_oeuvre': true, 'trouve_par': 'Attack on Titan',
    });
    final g = ConvertisseurAjout.regrouper([v]).single;
    expect(ConvertisseurAjout.titreTrouve(g), 'Attack on Titan');
    expect(v.avecLangues(['vf']).trouvePar, 'Attack on Titan');
  });

  test('nature : « Film d\'animation » au lieu de « Live action », le filtre ne change pas', () {
    expect(libelleFamille('', "Film d'animation"), "Film d'animation");
    expect(libelleFamille('', null), 'Live action');
    expect(libelleFamille('Anime', 'Film'), 'Anime · Film');
    expect(familleAffichee(''), 'Live action');
    final v = VersionTrouvee.depuisJson({
      'cle': 'k', 'id_site': 's', 'site': 'JustStream', 'url_fiche': 'u', 'titre': 'Megamind',
      'titre_oeuvre': 'Megamind', 'oeuvre_id': 1, 'famille': '', 'langues': ['vf'], 'nature': "Film d'animation",
    });
    expect(ConvertisseurAjout.regrouper([v]).single.nature, "Film d'animation");
  });
}
