import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:unistream/Services/Features/Assistant/Lecteur_Sse.dart';

/// Chaque évènement devient une LISTE [type, données], pas un record : `expect` compare en profondeur les
/// listes et les maps, alors qu'un record se compare avec ==, et deux maps égales ne sont pas == en Dart.
Future<List<List<Object>>> lire(List<String> lignes, {List<String>? ignores}) async => [
      for (final e in await LecteurSse.depuisLignes(Stream.fromIterable(lignes), ignore: ignores?.add).toList())
        [e.type, e.donnees]
    ];

void main() {
  test('un évènement par bloc, dans l\'ordre', () async {
    expect(await lire(['event: debut', 'data: {"id":"a1"}', '', 'event: texte', 'data: {"delta":"Salut"}', '']), [
      ['debut', {'id': 'a1'}],
      ['texte', {'delta': 'Salut'}],
    ]);
  });

  test('plusieurs lignes data: sont jointes par un saut de ligne', () async {
    expect(await lire(['event: oeuvres', 'data: {"oeuvres":', 'data: []}', '']), [
      ['oeuvres', {'oeuvres': []}],
    ]);
  });

  test('sans event:, le type est « message » ; sans espace après les deux-points, ça passe aussi', () async {
    expect(await lire(['data:{"x":1}', '']), [['message', {'x': 1}]]);
  });

  test('commentaires, id:, retry: et blocs sans data: ne produisent rien', () async {
    expect(await lire([': battement', '', 'id: 7', 'retry: 3000', '', 'event: fin', 'data: {"raison":"termine"}', '']), [
      ['fin', {'raison': 'termine'}],
    ]);
  });

  test('type inconnu : transmis tel quel (c\'est l\'assembleur qui l\'ignore)', () async {
    expect(await lire(['event: suggestion', 'data: {"texte":"x"}', '']), [['suggestion', {'texte': 'x'}]]);
  });

  test('données illisibles : ignorées, signalées, la suite continue', () async {
    final ignores = <String>[];
    expect(
      await lire(['event: texte', 'data: {pas du json', '', 'event: fin', 'data: {"raison":"termine"}', ''],
          ignores: ignores),
      [['fin', {'raison': 'termine'}]],
    );
    expect(ignores, hasLength(1));
  });

  test('JSON qui n\'est pas un objet : rangé sous « valeur »', () async {
    expect(await lire(['event: x', 'data: [1,2]', '']), [['x', {'valeur': [1, 2]}]]);
  });

  test('dernier bloc sans ligne vide finale : rendu quand même', () async {
    expect(await lire(['event: fin', 'data: {"raison":"termine"}']), [['fin', {'raison': 'termine'}]]);
  });

  test('octets : UTF-8 coupé au milieu d\'un caractère et fins de ligne CRLF', () async {
    final octets = utf8.encode('event: texte\r\ndata: {"delta":"épisode"}\r\n\r\n');
    final morceaux = [octets.sublist(0, 31), octets.sublist(31)]; // « é » = octets 30 et 31 : coupé en deux
    final evs = await LecteurSse.depuisOctets(Stream.fromIterable(morceaux)).toList();
    expect(evs.single.type, 'texte');
    expect(evs.single.donnees['delta'], 'épisode');
  });
}
