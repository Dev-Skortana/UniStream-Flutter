import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:unistream/Services/Features/Synchronisation/Api_Unistream.dart';
import 'package:unistream/ViewModels/ViewModel_Assistant.dart';

ApiUnistream api(http.Response Function() reponse) =>
    ApiUnistream(url: 'http://serveur', cle: 'k', client: MockClient((_) async => reponse()));

void main() {
  test('/v1/sante : le champ assistant décide ; absent = non ; serveur en erreur = on ne sait pas', () async {
    expect(await api(() => http.Response(jsonEncode({'status': 'ok', 'assistant': true}), 200)).assistantDisponible(), isTrue);
    expect(await api(() => http.Response(jsonEncode({'status': 'ok'}), 200)).assistantDisponible(), isFalse);
    expect(await api(() => http.Response('panne', 500)).assistantDisponible(), isNull);
  });

  test('verifier : « non » masque l\'entrée, un serveur muet garde la dernière réponse', () async {
    DisponibiliteAssistant.disponible.value = true;
    await DisponibiliteAssistant.verifier(api(() => http.Response('panne', 500)));
    expect(DisponibiliteAssistant.disponible.value, isTrue);
    await DisponibiliteAssistant.verifier(api(() => http.Response(jsonEncode({'status': 'ok', 'assistant': false}), 200)));
    expect(DisponibiliteAssistant.disponible.value, isFalse);
  });
}
