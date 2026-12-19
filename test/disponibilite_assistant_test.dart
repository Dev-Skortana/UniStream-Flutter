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

  final oui = () => http.Response(jsonEncode({'status': 'ok', 'assistant': true}), 200);
  final non = () => http.Response(jsonEncode({'status': 'ok', 'assistant': false}), 200);
  final panne = () => http.Response('panne', 500);

  tearDown(DisponibiliteAssistant.arreterRelances);

  test('trois états : oui visible, muet visible, non masqué', () async {
    await DisponibiliteAssistant.verifier(api(oui), false);
    expect(DisponibiliteAssistant.etat.value, EtatAssistant.oui);
    expect(DisponibiliteAssistant.disponible.value, isTrue);

    await DisponibiliteAssistant.verifier(api(panne), false);
    expect(DisponibiliteAssistant.etat.value, EtatAssistant.muet);
    expect(DisponibiliteAssistant.disponible.value, isTrue, reason: 'serveur muet : l\'entrée reste, l\'écran le dit');

    await DisponibiliteAssistant.verifier(api(non), false);
    expect(DisponibiliteAssistant.etat.value, EtatAssistant.non);
    expect(DisponibiliteAssistant.disponible.value, isFalse);
  });

  test('serveur muet après un « non » : on reste sur « non » (pas de clignotement)', () async {
    await DisponibiliteAssistant.verifier(api(non), false);
    await DisponibiliteAssistant.verifier(api(panne), false);
    expect(DisponibiliteAssistant.etat.value, EtatAssistant.non);
    expect(DisponibiliteAssistant.disponible.value, isFalse);
  });

  test('serveur muet : un nouvel essai est programmé, une réponse l\'annule', () async {
    await DisponibiliteAssistant.verifier(api(oui), false);
    await DisponibiliteAssistant.verifier(api(panne));
    expect(DisponibiliteAssistant.relanceProgrammee, isTrue);
    await DisponibiliteAssistant.verifier(api(oui));
    expect(DisponibiliteAssistant.relanceProgrammee, isFalse);
    expect(DisponibiliteAssistant.etat.value, EtatAssistant.oui);
  });

  test('délais de relance : 15 s, 30 s, 1 min, puis 2 min au plus', () {
    expect([for (var i = 0; i < 6; i++) DisponibiliteAssistant.delaiRelance(i).inSeconds], [15, 30, 60, 120, 120, 120]);
  });
}
