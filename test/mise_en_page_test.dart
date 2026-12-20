import 'package:flutter_test/flutter_test.dart';
import 'package:unistream/Views/Helpers/Mise_En_Page.dart';

void main() {
  test('téléphone en portrait : barre du bas', () {
    expect(MiseEnPage.navigationLaterale(390), isFalse);
    expect(MiseEnPage.navigationLaterale(599), isFalse);
  });

  test('tablette, PC, téléviseur : rail latéral', () {
    expect(MiseEnPage.navigationLaterale(600), isTrue); // tablette en portrait
    expect(MiseEnPage.navigationLaterale(1280), isTrue); // PC
    expect(MiseEnPage.navigationLaterale(960), isTrue); // Android TV (1080p)
  });

  test('rail étendu (libellés à côté) seulement très large', () {
    expect(MiseEnPage.railEtendu(1024), isFalse);
    expect(MiseEnPage.railEtendu(1440), isTrue);
  });

  test('page en une colonne : 16 sur téléphone, centrée au-delà de 840', () {
    expect(MiseEnPage.marge(390), 16);
    expect(MiseEnPage.marge(860), 16);
    expect(MiseEnPage.marge(1572), 366); // fenêtre de PC : il reste 840 au contenu
  });
}
