import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:unistream/Models/Assistant.dart';
import 'package:unistream/Services/Features/Assistant/Assembleur_Reponse.dart';
import 'package:unistream/Services/Features/Assistant/Faux_Flux_Assistant.dart';
import 'package:unistream/Services/Features/Synchronisation/Api_Unistream.dart';

Map<String, dynamic> corps(String q) => {
      'messages': [
        {'role': 'user', 'content': q}
      ]
    };

Map<String, dynamic> fiche(int oeuvre, String cle, String titre) => {
      'cle': cle,
      'id_site': 's',
      'url_fiche': 'https://s.example$cle',
      'titre': titre,
      'oeuvre_id': oeuvre,
      'famille': 'Anime',
      'score': 100,
    };

void main() {
  test('demandes de recherche reconnues, le titre extrait', () {
    expect(FauxFluxAssistant.titreCherche('cherche naruto'), 'naruto');
    expect(FauxFluxAssistant.titreCherche('Trouve Frieren ?'), 'Frieren');
    expect(FauxFluxAssistant.titreCherche('où regarder dr stone'), 'dr stone');
    expect(FauxFluxAssistant.titreCherche('ou voir Bleach'), 'Bleach');
    expect(FauxFluxAssistant.titreCherche('un anime court pour ce soir'), isNull);
  });

  test('« cherche naruto » : vraie recherche, une carte par œuvre, bouton sur la première', () async {
    String? demande;
    final api = ApiUnistream(
      url: 'http://serveur',
      cle: 'k',
      client: MockClient((req) async {
        demande = req.url.queryParameters['q'];
        return http.Response(
            jsonEncode({
              'resultats': [
                fiche(1, '|/naruto-vf', 'Naruto (VF)'),
                fiche(1, '|/naruto-vostfr', 'Naruto (VOSTFR)'), // même œuvre : une seule carte
                fiche(2, '|/shippuden', 'Naruto Shippuden'),
              ],
              'total': 3,
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'});
      }),
    );
    final flux = await FauxFluxAssistant(pas: Duration.zero, api: api).demander(corps('cherche naruto'));
    final r = await flux.fold(const ReponseAssistant(), AssembleurReponse.appliquer);
    expect(demande, 'naruto');
    expect(r.fin, FinReponse.termine);
    expect(r.clesOeuvres, ['|/naruto-vf', '|/shippuden']);
    expect(r.segments.whereType<SegmentAction>().single.action.cle, '|/naruto-vf');
  });

  test('rien trouvé : une phrase, ni carte ni bouton', () async {
    final api = ApiUnistream(
        url: 'http://serveur',
        cle: 'k',
        client: MockClient((_) async => http.Response(jsonEncode({'resultats': [], 'total': 0}), 200)));
    final flux = await FauxFluxAssistant(pas: Duration.zero, api: api).demander(corps('cherche zzz'));
    final r = await flux.fold(const ReponseAssistant(), AssembleurReponse.appliquer);
    expect(r.clesOeuvres, isEmpty);
    expect(r.texte, contains('Rien pour « zzz »'));
  });

  test('sans serveur configuré : le scénario écrit d\'avance', () async {
    final flux = await FauxFluxAssistant(pas: Duration.zero).demander(corps('cherche naruto'));
    final r = await flux.fold(const ReponseAssistant(), AssembleurReponse.appliquer);
    expect(r.clesOeuvres, contains('anime_sama|/catalogue/frieren'));
  });
}
