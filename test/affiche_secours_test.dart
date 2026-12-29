import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unistream/Models/Ajout_Oeuvre.dart';
import 'package:unistream/Services/Features/Ajout_Oeuvre/Convertisseur_Ajout.dart';
import 'package:unistream/Services/Features/Download_Picture/Chaine_Affiches.dart';
import 'package:unistream/Services/Features/Download_Picture/Picture_Downloader.dart';
import 'package:unistream/Views/Templates/Image_Repli.dart';
import 'package:unistream/Views/Templates/Recherche_Sites_Widgets.dart';

/// `affiche_secours` (contrat du 22/12) : l'affiche du site, puis l'affiche de secours (TMDB ou AniList), puis les initiales.
/// Cas réels du 21/12 : un 403 de VoirDrama, une fiche JustStream sans affiche.

const _voirdrama = 'https://voirdrama.to/wp-content/uploads/2022/09/thumb_632ec781d6d62-193x278.jpg';
const _tmdb = 'https://image.tmdb.org/t/p/w342/abc.jpg';
const _anilist = 'https://s4.anilist.co/file/anilistcdn/media/anime/cover/medium/bx20-dE6UHbFFg1A5.jpg';

VersionTrouvee _version({String? poster, Object? secours = _tmdb}) => VersionTrouvee.depuisJson({
      'cle': 'juststream|/x', 'id_site': 'juststream', 'url_fiche': 'https://juststream/x', 'titre': 'Terminator 3',
      'oeuvre_id': 1, 'famille': '', 'langues': ['VF'], 'url_poster': poster, 'affiche_secours': secours,
    });

void main() {
  setUp(ChaineAffiches.oublierPourTest);

  group('lecture du champ', () {
    test('adresse complète gardée ; null, vide ou relative ignorée', () {
      expect(_version().afficheSecours, _tmdb);
      expect(_version(secours: null).afficheSecours, isNull);
      expect(_version(secours: '').afficheSecours, isNull);
      expect(_version(secours: '/t/p/w342/abc.jpg').afficheSecours, isNull);
    });

    test('version sans le champ (serveur ancien) : comme avant', () {
      final v = VersionTrouvee.depuisJson({
        'cle': 'k', 'id_site': 's', 'url_fiche': 'u', 'titre': 'T', 'oeuvre_id': 1, 'famille': '', 'langues': [],
      });
      expect(v.afficheSecours, isNull);
    });

    test('changer les langues garde le secours', () {
      expect(_version().avecLangues(['vostfr']).afficheSecours, _tmdb);
    });

    test('aperçu : le secours de la fiche relue passe avant celui de la carte', () {
      const relu = 'https://image.tmdb.org/t/p/w342/relu.jpg';
      final a = ConvertisseurAjout.apercu(_version(), {'champs': {}, 'saisons': [], 'affiche_secours': relu},
          dejaPresent: false);
      expect(a.afficheSecours, relu);
      final b = ConvertisseurAjout.apercu(_version(), {'champs': {}, 'saisons': []}, dejaPresent: false);
      expect(b.afficheSecours, _tmdb);
      expect(b.copier(titre: 'Autre').afficheSecours, _tmdb);
    });
  });

  group('chaîne de repli', () {
    test('ordre site puis secours ; vides et doublons retirés', () {
      expect(ChaineAffiches.aEssayer([_voirdrama, _tmdb]), [_voirdrama, _tmdb]);
      expect(ChaineAffiches.aEssayer([null, _tmdb]), [_tmdb]);
      expect(ChaineAffiches.aEssayer([_tmdb, _tmdb]), [_tmdb]);
      expect(ChaineAffiches.aEssayer([null, null]), isEmpty);
    });

    test('secours AniList (proposition du 23/12) : aucun hôte n\'est filtré, la trace le nomme', () {
      expect(_version(secours: _anilist).afficheSecours, _anilist);
      expect(ChaineAffiches.aEssayer([_voirdrama, _anilist]), [_voirdrama, _anilist]);
      expect(ChaineAffiches.hote(_anilist), 's4.anilist.co');
      expect(ChaineAffiches.hote(_tmdb), 'image.tmdb.org');
      expect(ChaineAffiches.hote('x'), 'hôte inconnu');
    });

    test('téléchargement : Referer de la fiche pour le site, aucun pour le secours', () {
      expect(PictureDownloader.refererAEnvoyer(_voirdrama, 'https://voirdrama.to/x'), 'https://voirdrama.to/x');
      expect(PictureDownloader.refererAEnvoyer(_anilist, ''), isEmpty);
      expect(PictureDownloader.refererAEnvoyer(_anilist, null), 'https://s4.anilist.co/');
    });

    test('une adresse refusée n\'est plus réessayée de la session', () {
      ChaineAffiches.refusee(_voirdrama);
      expect(ChaineAffiches.aEssayer([_voirdrama, _tmdb]), [_tmdb]);
      ChaineAffiches.refusee(_tmdb);
      expect(ChaineAffiches.aEssayer([_voirdrama, _tmdb]), isEmpty);
    });
  });

  group('ImageRepli', () {
    testWidgets('sans aucune adresse : le repli tout de suite', (t) async {
      await t.pumpWidget(const MaterialApp(
          home: ImageRepli(adresseSite: null, adresseSecours: null, cacheWidth: 100, titre: 'T', repli: Text('T3'))));
      expect(find.text('T3'), findsOneWidget);
      expect(find.byType(Image), findsNothing);
    });

    testWidgets('site déjà refusé : on commence par le secours, sans Referer', (t) async {
      ChaineAffiches.refusee(_voirdrama);
      await t.pumpWidget(const MaterialApp(
          home: ImageRepli(
              adresseSite: _voirdrama,
              adresseSecours: _tmdb,
              enTetesSite: {'Referer': 'https://voirdrama.to/x'},
              cacheWidth: 100,
              titre: 'T',
              repli: Text('T3'))));
      final image = t.widget<Image>(find.byType(Image));
      final source = (image.image as ResizeImage).imageProvider as NetworkImage;
      expect(source.url, _tmdb);
      expect(source.headers, isNull, reason: 'le Referer de la fiche ne part jamais vers TMDB');
    });

    testWidgets('carte de l\'ajout : une grande image est décodée à la taille du cadre', (t) async {
      await t.pumpWidget(const MaterialApp(
          home: MediaQuery(
              data: MediaQueryData(devicePixelRatio: 2),
              child: Center(child: AfficheOeuvre(url: null, secours: _tmdb, titre: 'T')))));
      final image = t.widget<Image>(find.byType(Image)).image as ResizeImage;
      expect(image.width, 184, reason: 'hauteur du cadre (92) × densité (2)');
      expect(image.allowUpscaling, isFalse);
    });

    testWidgets('les deux refusées (le réseau des tests répond 400) : initiales, et adresses retenues', (t) async {
      await t.pumpWidget(const MaterialApp(
          home: ImageRepli(adresseSite: _voirdrama, adresseSecours: _tmdb, cacheWidth: 100, titre: 'T', repli: Text('T3'))));
      for (var i = 0; i < 4; i++) {
        await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
        await t.pump();
      }
      expect(find.text('T3'), findsOneWidget);
      expect(ChaineAffiches.estRefusee(_voirdrama), isTrue);
      expect(ChaineAffiches.estRefusee(_tmdb), isTrue);
    });
  });
}
