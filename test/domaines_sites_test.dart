import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:gathering_datas_videos_from_web/gathering_datas_videos_from_web.dart'
    show ManipulateJsonFileRegister;
import 'package:gathering_urls_videos_from_web/gathering_urls_videos_from_web.dart'
    show AccesOfPageOnJuststream, AccesOfPageOnVostfree, ManipulateJsonFileRedirect;
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:unistream/Services/Features/Synchronisation/Api_Unistream.dart';
import 'package:unistream/Services/Features/Synchronisation/Domaines_Sites.dart';

/// Domaines des sites lus sur le serveur (`GET /v1/sites`, contrat du 29/12).

const _neuf = 'https://juststreami.exemple';

String _reponse(Map<String, String> sites) => jsonEncode({
      'export': '2026-12-28T22:04:27Z',
      'sites': [
        for (final e in sites.entries) {'nom': e.key, 'url': e.value, 'anciennes': []},
      ],
    });

ApiUnistream _api(String corps, {int statut = 200, void Function(http.Request)? vu}) => ApiUnistream(
    url: 'http://serveur',
    cle: 'cle-de-test',
    client: MockClient((r) async {
      vu?.call(r);
      return http.Response(corps, statut);
    }));

Future<Map<String, dynamic>> _fiche(String nom) async =>
    (await ManipulateJsonFileRegister.getDataFromJson()).firstWhere((l) => l['Name'] == nom);
Future<Map<String, dynamic>> _lien(String nom) async =>
    (await ManipulateJsonFileRedirect.getDataFromJson()).firstWhere((l) => l['Name'] == nom);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late List<Map<String, dynamic>> registre;
  late String embarquee; // l'adresse de JustStream livrée avec l'appli

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    ManipulateJsonFileRegister.oublierDomainesPourTest();
    ManipulateJsonFileRedirect.oublierDomainesPourTest();
    registre = await ManipulateJsonFileRegister.getRegistreEmbarque();
    embarquee = registre.firstWhere((l) => l['Name'] == 'juststream')['Url_Reference'];
  });

  group('contrôle d\'une adresse', () {
    test('seule l\'extension change : acceptée', () {
      expect(DomainesSites.motifRefus('https://juststreami.life', 'https://juststreami.sbs'), isNull);
      expect(DomainesSites.motifRefus('https://juststreami.life/', 'https://juststreami.sbs'), isNull);
      expect(DomainesSites.motifRefus('https://voir-anime.to', 'https://voiranime.cx'), isNull);
      expect(DomainesSites.motifRefus('https://vostfree.ws', 'https://ipv4.vostfree.ws'), isNull);
    });

    test('autre site, autre chemin, HTTP ou adresse étrange : refusée', () {
      const a = 'https://juststreami.sbs';
      expect(DomainesSites.motifRefus('https://autre-site.life', a), 'autre nom de site');
      expect(DomainesSites.motifRefus('https://juststreami.autre.com', a), 'autre nom de site');
      expect(DomainesSites.motifRefus('http://juststreami.life', a), 'pas en HTTPS');
      expect(DomainesSites.motifRefus('https://juststreami.life/films', a), 'autre chemin');
      expect(DomainesSites.motifRefus('https://www.anime-ultime.net', 'https://www.anime-ultime.net/series-0-1/drama'),
          'autre chemin');
      expect(DomainesSites.motifRefus('https://juststreami.life:8443', a), isNotNull);
      expect(DomainesSites.motifRefus('https://x@juststreami.life', a), isNotNull);
      expect(DomainesSites.motifRefus('', a), isNotNull);
    });
  });

  group('réponse du serveur', () {
    test('site refusé ou inconnu écarté, les autres gardés', () {
      expect(
          DomainesSites.accepter(registre, jsonDecode(_reponse({
            'juststream': _neuf, 'voirdrama': 'https://pirate.exemple', 'inconnu': 'https://inconnu.exemple',
          }))),
          {'juststream': _neuf});
    });

    test('forme inattendue : null, à ne pas confondre avec « aucun site »', () {
      expect(DomainesSites.accepter(registre, null), isNull);
      expect(DomainesSites.accepter(registre, ['juststream']), isNull);
      expect(DomainesSites.accepter(registre, {'sites': 'x'}), isNull);
      expect(DomainesSites.accepter(registre, {'sites': [null, {'nom': 'juststream'}]}), isEmpty);
    });
  });

  group('au démarrage', () {
    test('adresse reçue : appliquée aux deux registres, catalogue compris, et gardée', () async {
      http.Request? requete;
      await DomainesSites.demarrer(api: _api(_reponse({'juststream': _neuf}), vu: (r) => requete = r));
      expect(requete!.url.path, '/v1/sites');
      expect(requete!.headers['Authorization'], 'Bearer cle-de-test');
      expect((await _lien('juststream'))['Url_Reference'], _neuf);
      final fiche = await _fiche('juststream');
      expect(fiche['Url_Reference'], _neuf);
      expect(fiche['Categories']['Video_Film']['Url'], startsWith('$_neuf/'));
      expect(fiche['Categories']['Video_Film']['Pagination']['Format'], startsWith('$_neuf/'));
      expect(fiche['Anciennes_Url_Reference'], contains(embarquee));
      expect(await _fiche('voirdrama'), registre.firstWhere((l) => l['Name'] == 'voirdrama'));
      final prefs = await SharedPreferences.getInstance();
      expect(jsonDecode(prefs.getString(DomainesSites.cleMemoire)!), {'juststream': _neuf});
    });

    test('503, réponse illisible ou adresse refusée : la dernière adresse gardée sert', () async {
      for (final api in [
        _api('{"detail": "aucun export"}', statut: 503),
        _api('<html>'),
        _api('{}'),
        _api(_reponse({'juststream': 'https://pirate.exemple'})),
      ]) {
        SharedPreferences.setMockInitialValues({DomainesSites.cleMemoire: jsonEncode({'juststream': _neuf})});
        ManipulateJsonFileRegister.oublierDomainesPourTest();
        ManipulateJsonFileRedirect.oublierDomainesPourTest();
        await DomainesSites.demarrer(api: api);
        expect((await _lien('juststream'))['Url_Reference'], _neuf);
        expect((await _fiche('juststream'))['Url_Reference'], _neuf);
        final prefs = await SharedPreferences.getInstance();
        expect(jsonDecode(prefs.getString(DomainesSites.cleMemoire)!), {'juststream': _neuf});
      }
    });

    test('mémoire illisible et serveur en panne : registre de l\'appli', () async {
      SharedPreferences.setMockInitialValues({DomainesSites.cleMemoire: 'pas du JSON'});
      await DomainesSites.demarrer(api: _api('', statut: 503));
      expect((await _lien('juststream'))['Url_Reference'], embarquee);
    });

    test('recherche déjà commencée : rien ne change en route, gardé pour le prochain lancement', () async {
      await _lien('juststream');
      await _fiche('juststream');
      await DomainesSites.demarrer(api: _api(_reponse({'juststream': _neuf})));
      expect((await _lien('juststream'))['Url_Reference'], embarquee);
      expect((await _fiche('juststream'))['Url_Reference'], embarquee);
      final prefs = await SharedPreferences.getInstance();
      expect(jsonDecode(prefs.getString(DomainesSites.cleMemoire)!), {'juststream': _neuf});
    });
  });

  test('appli mise à jour : une adresse gardée que son registre dit ancienne est oubliée', () {
    const lignes = [
      {'Name': 'juststream', 'Url_Reference': 'https://juststreami.c', 'Anciennes_Url_Reference': ['https://juststreami.a']},
      // Vostfree a figuré dans ses propres anciennes adresses (registre du 28/12).
      {'Name': 'vostfree', 'Url_Reference': 'https://vostfree.ws', 'Anciennes_Url_Reference': ['https://vostfree.ws']},
    ];
    expect(DomainesSites.encoreValables(lignes, {'juststream': 'https://juststreami.a'}), isEmpty);
    expect(DomainesSites.encoreValables(lignes, {'juststream': 'https://juststreami.d'}),
        {'juststream': 'https://juststreami.d'});
    expect(DomainesSites.encoreValables(lignes, {'vostfree': 'https://vostfree.ws'}),
        {'vostfree': 'https://vostfree.ws'});
  });

  test('les deux registres livrés nomment les mêmes sites, aux mêmes adresses', () async {
    String resume(List<Map<String, dynamic>> r) =>
        (r.map((l) => '${l['Name']} ${l['Url_Reference']}').toList()..sort()).join('\n');
    expect(resume(await ManipulateJsonFileRedirect.getRegistreEmbarque()), resume(registre));
  });

  test('la recherche directe part sur l\'adresse du registre, plus sur un domaine en dur', () {
    expect(AccesOfPageOnJuststream().getRequeteRecherche('the boys', _neuf).url, '$_neuf/index.php?do=search');
    expect(AccesOfPageOnVostfree().getRequeteRecherche('naruto', 'https://vostfree.exemple').url,
        'https://vostfree.exemple/index.php?do=search');
  });
}
