import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unistream/Services/Features/Lecture/Filtre_Pub.dart';

WebResourceRequest _requete(String url) => WebResourceRequest(url: WebUri(url));

void main() {
  group('FiltrePub.estPub', () {
    test('régies connues', () {
      for (final url in [
        'https://securepubads.g.doubleclick.net/tag/js/gpt.js',
        'https://pagead2.googlesyndication.com/pagead/show_ads.js',
        'https://cdn.acscdn.com/script/aclib.js',
        'https://xyz.cfd/pop?id=3',
        'https://abc.cyou/a.js',
        'https://go.greentrafsa.com/smartpop/123',
        'HTTPS://AD.DOUBLECLICK.NET/X',
      ]) {
        expect(FiltrePub.estPub(url), isTrue, reason: url);
      }
    });

    test('sites et lecteurs : jamais bloqués', () {
      for (final url in [
        'https://anime-sama.to/catalogue/frieren/saison1/vostfr/',
        'https://juststreami.quest/series-en-stream/1234-frieren.html',
        'https://uqload.net/embed-abc.html',
        'https://voe.sx/e/abc',
        'https://cdn.jsdelivr.net/npm/hls.js',
        'https://www.cfd-formation.fr/', // « cfd » sans être le domaine .cfd
        'https://example.com/cyou.html',
      ]) {
        expect(FiltrePub.estPub(url), isFalse, reason: url);
      }
    });

    test('motifs compatibles avec les règles WebKit (ni | ni {n})', () {
      for (final m in FiltrePub.motifs) {
        expect(m.contains('|'), isFalse, reason: m);
        expect(RegExp(r'\{\d').hasMatch(m), isFalse, reason: m);
        expect(() => RegExp(m), returnsNormally, reason: m);
      }
    });
  });

  group('FiltrePub.intercepter', () {
    test('pub : réponse vide 204, comptée', () {
      final f = FiltrePub();
      final r = f.intercepter(_requete('https://ad.doubleclick.net/x'));
      expect(r, isNotNull);
      expect(r!.statusCode, 204);
      expect(r.data, isEmpty);
      expect(f.bloquees, 1);
    });

    test('autre ressource : null (chargée normalement), non comptée', () {
      final f = FiltrePub();
      expect(f.intercepter(_requete('https://voe.sx/e/abc')), isNull);
      expect(f.bloquees, 0);
    });
  });
}
