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
}
