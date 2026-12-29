import 'package:flutter_test/flutter_test.dart';
import 'package:unistream/Services/Features/Download_Picture/Picture_Downloader.dart';

void main() {
  test('adresse relative : lue par rapport à la page d\'origine', () {
    expect(
        PictureDownloader.adresseAbsolue('/uploads/posts/2021-05/1620569456_vblhq.jpg',
            'https://juststreami.boats/films-en-stream/action/8820-lazarus.html'),
        'https://juststreami.boats/uploads/posts/2021-05/1620569456_vblhq.jpg');
  });

  test('adresse complète : inchangée', () {
    const String url = 'https://cdn.exemple.com/a.jpg?w=300';
    expect(PictureDownloader.adresseAbsolue(url, 'https://site.to/fiche'), url);
  });

  test('adresse relative sans page d\'origine : inchangée', () {
    expect(PictureDownloader.adresseAbsolue('/a.jpg', null), '/a.jpg');
  });

  test('nom de fichier : deux affiches Kitsu de même nom ne s\'écrasent pas', () {
    const String base = 'https://media.kitsu.app/anime/poster_images';
    final String a = PictureDownloader.nomFichier('$base/7442/original.jpg');
    final String b = PictureDownloader.nomFichier('$base/1555/original.jpg');
    expect(a, isNot(b));
    expect(a, matches(RegExp(r'^original_[0-9a-f]{8}\.jpg$')));
    expect(PictureDownloader.nomFichier('$base/7442/original.jpg'), a);
  });

  test('nom de fichier : sans query string, sans extension, sans nom', () {
    expect(PictureDownloader.nomFichier('https://x.to/a.jpg?w=300'),
        matches(RegExp(r'^a_[0-9a-f]{8}\.jpg$')));
    expect(PictureDownloader.nomFichier('https://x.to/affiche'),
        matches(RegExp(r'^affiche_[0-9a-f]{8}$')));
    expect(PictureDownloader.nomFichier('https://x.to/images/'),
        matches(RegExp(r'^poster_[0-9a-f]{8}\.jpg$')));
  });
}
