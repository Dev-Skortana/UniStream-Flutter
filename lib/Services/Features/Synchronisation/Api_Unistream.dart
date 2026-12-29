import 'package:flutter/foundation.dart';
import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'Resolveur_Serveur.dart';

/// Réglages de l'API UniStream, lus à la compilation depuis config.json
/// (`flutter run --dart-define-from-file=config.json`), comme le jeton TMDB :
///   `"UNISTREAM_API_URL": "http://192.168.1.80:8090",`                 (réseau de la maison)
///   `"UNISTREAM_API_URL_DISTANT": "https://pi5.taile328eb.ts.net:8444",` (via Tailscale)
///   `"UNISTREAM_API_CLE": "(contenu de serveur/api_cle.txt sur le Pi)"`
class ApiUnistreamConfig {
  static const String url = String.fromEnvironment('UNISTREAM_API_URL');
  static const String urlDistant = String.fromEnvironment('UNISTREAM_API_URL_DISTANT');
  static const String cle = String.fromEnvironment('UNISTREAM_API_CLE');

  /// Adresses à essayer, par ordre de priorité : la locale d'abord.
  static List<String> get candidats => [url, urlDistant].where((u) => u.isNotEmpty).toList();

  static bool get configuree => candidats.isNotEmpty && cle.isNotEmpty;

  /// Ligne lisible pour la trace [Config] du démarrage. La clé n'est jamais
  /// écrite, seulement sa présence.
  static String resume({
    String url = ApiUnistreamConfig.url,
    String urlDistant = ApiUnistreamConfig.urlDistant,
    String cle = ApiUnistreamConfig.cle,
  }) {
    if (url.isEmpty && urlDistant.isEmpty && cle.isEmpty) {
      return "serveur NON configuré : lancé sans --dart-define-from-file=config.json ? "
          "Liens et ajout passeront par le téléphone (lent, sans cache).";
    }
    if (url.isEmpty && urlDistant.isEmpty) {
      return "serveur NON configuré : UNISTREAM_API_URL et UNISTREAM_API_URL_DISTANT manquent dans config.json.";
    }
    if (cle.isEmpty) return "serveur NON configuré : UNISTREAM_API_CLE manque dans config.json.";
    final adresses = [
      if (url.isNotEmpty) 'local $url',
      if (urlDistant.isNotEmpty) 'Tailscale $urlDistant',
    ].join(', puis ');
    return "serveur $adresses (clé présente)";
  }
}

/// Erreur lisible par l'utilisateur : « je n'ai pas pu répondre » (réseau, clé, serveur),
/// à distinguer d'une réponse vide.
class ApiUnistreamException implements Exception {
  final String message;
  final int? statut;
  /// En-tête Retry-After d'un 429 (limite de requêtes de l'assistant).
  final Duration? reessayerDans;
  ApiUnistreamException(this.message, {this.statut, this.reessayerDans});
  @override
  String toString() => message;
}

/// Client de l'API de l'index (routes /v1). Aucune écriture dans la base de l'appli ici.
class ApiUnistream {
  /// Partagé par toutes les instances : une seule résolution, un seul cache.
  static final ResolveurServeur _resolveurPartage =
      ResolveurServeur(candidats: ApiUnistreamConfig.candidats);

  final http.Client _client;
  final String? _urlFixe;
  final ResolveurServeur _resolveur;
  final String _cle;
  static const Duration _delai = Duration(seconds: 30);

  /// [url] : adresse fixe, sans résolution (tests). [resolveur] : à injecter dans les tests.
  ApiUnistream({http.Client? client, String? url, String? cle, ResolveurServeur? resolveur})
      : _client = client ?? http.Client(),
        _urlFixe = url?.replaceAll(RegExp(r'/+$'), ''),
        _resolveur = resolveur ?? _resolveurPartage,
        _cle = cle ?? ApiUnistreamConfig.cle;

  Map<String, String> get _entetes => {
        'Authorization': 'Bearer $_cle',
        'Content-Type': 'application/json; charset=utf-8',
        'Accept': 'application/json',
      };

  /// Adresse du serveur, ou une erreur lisible (non configuré, injoignable).
  Future<String> _base() async {
    if (_cle.isEmpty || (_urlFixe == null && _resolveur.candidats.isEmpty)) {
      throw ApiUnistreamException(
          "API UniStream non configurée (UNISTREAM_API_URL / UNISTREAM_API_CLE dans config.json)");
    }
    final base = _urlFixe ?? await _resolveur.url();
    if (base == null) {
      throw ApiUnistreamException(
          "Serveur UniStream injoignable : ni le réseau de la maison ni Tailscale ne répondent.");
    }
    return base;
  }

  /// FastAPI renvoie {"detail": "…"} : plus parlant que le seul code (fiche illisible, site injoignable…)
  static String _detail(List<int> corps) {
    try {
      return ' : ${(jsonDecode(utf8.decode(corps)) as Map)['detail']}';
    } catch (_) {
      return '';
    }
  }

  Future<dynamic> _envoyer(String methode, String chemin, [Object? corps, Duration delai = _delai]) async {
    final uri = Uri.parse('${await _base()}$chemin');
    late http.Response rep;
    try {
      rep = await (methode == 'GET'
              ? _client.get(uri, headers: _entetes)
              : _client.post(uri, headers: _entetes, body: jsonEncode(corps)))
          .timeout(delai);
    } on TimeoutException {
      _resolveur.invalider(); // le réseau a peut-être changé : nouvelle résolution au prochain appel
      throw ApiUnistreamException("Le serveur UniStream ne répond pas (délai dépassé).");
    } catch (e) {
      _resolveur.invalider();
      throw ApiUnistreamException("Serveur UniStream injoignable ($e)");
    }
    if (rep.statusCode == 401) {
      throw ApiUnistreamException("Clé d'API refusée (UNISTREAM_API_CLE)", statut: 401);
    }
    if (rep.statusCode >= 400) {
      throw ApiUnistreamException("Erreur du serveur UniStream (HTTP ${rep.statusCode})${_detail(rep.bodyBytes)}",
          statut: rep.statusCode);
    }
    return jsonDecode(utf8.decode(rep.bodyBytes));
  }

  /// Ouvre un flux Server-Sent Events (`POST`, réponse `text/event-stream`) et rend ses octets.
  /// Les refus arrivent AVANT le flux, en exception : 401 (clé), 429 (limite, avec [reessayerDans]),
  /// 503 (aucun modèle). [delaiConnexion] ne borne que l'attente des en-têtes, pas la durée du flux.
  Future<Stream<List<int>>> ouvrirFlux(String chemin, Object corps,
      {Duration delaiConnexion = const Duration(seconds: 15)}) async {
    final req = http.Request('POST', Uri.parse('${await _base()}$chemin'))
      ..headers.addAll({..._entetes, 'Accept': 'text/event-stream'})
      ..body = jsonEncode(corps);
    late http.StreamedResponse rep;
    try {
      rep = await _client.send(req).timeout(delaiConnexion);
    } on TimeoutException {
      _resolveur.invalider();
      throw ApiUnistreamException("Le serveur UniStream ne répond pas (délai dépassé).");
    } catch (e) {
      _resolveur.invalider();
      throw ApiUnistreamException("Serveur UniStream injoignable ($e)");
    }
    if (rep.statusCode == 200) return rep.stream;
    final corpsErreur = await rep.stream.toBytes();
    switch (rep.statusCode) {
      case 401:
        throw ApiUnistreamException("Clé d'API refusée (UNISTREAM_API_CLE)", statut: 401);
      case 429:
        final s = int.tryParse(rep.headers['retry-after'] ?? '');
        throw ApiUnistreamException("Limite de questions atteinte${_detail(corpsErreur)}",
            statut: 429, reessayerDans: s == null ? null : Duration(seconds: s));
      default:
        throw ApiUnistreamException(
            "Erreur du serveur UniStream (HTTP ${rep.statusCode})${_detail(corpsErreur)}",
            statut: rep.statusCode);
    }
  }

  /// [delai] court pour savoir vite si le serveur est là. La résolution (≤ 2 s) passe avant.
  Future<bool> sante({Duration delai = _delai}) async {
    try {
      final r = await _envoyer('GET', '/v1/sante', null, delai);
      final ok = r is Map && r['status'] == 'ok';
      if (!ok) debugPrint("[Serveur] santé : réponse inattendue ($r)");
      return ok;
    } on ApiUnistreamException catch (e) {
      // Sans cette trace, l'appli basculait en silence sur la recherche du
      // téléphone (lente, sites périmés) sans dire pourquoi.
      debugPrint("[Serveur] santé : $e");
      return false;
    }
  }

  /// Corps de /v1/sante (capacités : `assistant`, `recherches`…), ou null si le serveur ne répond pas
  /// (on ne sait pas, ce qui n'est pas « non »). Un seul appel pour toutes les capacités.
  Future<Map<String, dynamic>?> santeDetaillee({Duration delai = _delai}) async {
    try {
      final r = await _envoyer('GET', '/v1/sante', null, delai);
      return r is Map ? r.cast<String, dynamic>() : <String, dynamic>{};
    } on ApiUnistreamException {
      return null;
    }
  }

  /// Champ `assistant` de /v1/sante : la route /v1/assistant a-t-elle un modèle ? null si le serveur ne
  /// répond pas.
  Future<bool?> assistantDisponible({Duration delai = _delai}) async {
    final r = await santeDetaillee(delai: delai);
    return r == null ? null : r['assistant'] == true;
  }

  /// Domaines actuels des sites (contrat du 29/12) : `{export, sites: [{nom, url, anciennes}]}`.
  /// 503 si le serveur n'a aucun export lisible.
  Future<Object?> sites() async =>
      await _envoyer('GET', '/v1/sites', null, const Duration(seconds: 10));

  // ── Le reste est inchangé ──────────────────────────────────────────────

  Future<({List<dynamic> resultats, int total})> rechercher(String q, {int limite = 200}) async {
    final r = await _envoyer('GET', '/v1/rechercher?${Uri(queryParameters: {'q': q, 'limite': '$limite'}).query}');
    final resultats = r['resultats'] as List;
    return (resultats: resultats, total: (r['total'] as num?)?.toInt() ?? resultats.length);
  }

  Future<List<dynamic>> nouveautes({int jours = 7, int limite = 100}) async {
    final r = await _envoyer('GET', '/v1/nouveautes?jours=$jours&limite=$limite');
    return r['resultats'] as List;
  }

  Future<Map<String, dynamic>> details(String urlFiche, {String? idSite, double ageMaxH = 168}) async {
    final q = Uri(queryParameters: {'url': urlFiche, if (idSite != null) 'site': idSite, 'age_max_h': '$ageMaxH'}).query;
    return (await _envoyer('GET', '/v1/fiches/details?$q', null, const Duration(seconds: 150)) as Map)
        .cast<String, dynamic>();
  }

  Future<Map<String, dynamic>> liens(int idOeuvre,
      {required int saison, required int episode, String? cleReference}) async {
    final q = Uri(queryParameters: {
      'saison': '$saison',
      'episode': '$episode',
      if (cleReference != null) 'cle_reference': cleReference,
    }).query;
    return (await _envoyer('GET', '/v1/oeuvres/$idOeuvre/liens?$q', null, const Duration(seconds: 60)) as Map)
        .cast<String, dynamic>();
  }

  Future<Map<String, dynamic>> rapprocher(List<Map<String, dynamic>> titres) async {
    final sures = <dynamic>[], aValider = <dynamic>[];
    for (var i = 0; i < titres.length; i += 1000) {
      final r = await _envoyer('POST', '/v1/rapprocher',
          {'titres': titres.sublist(i, i + 1000 > titres.length ? titres.length : i + 1000)});
      sures.addAll(r['sures'] as List);
      aValider.addAll(r['a_valider'] as List);
    }
    return {'sures': sures, 'a_valider': aValider};
  }

  Future<Map<String, dynamic>> sync(List<Map<String, dynamic>> elements) async {
    final out = <dynamic>[];
    var enFile = 0;
    for (var i = 0; i < elements.length; i += 500) {
      final r = await _envoyer('POST', '/v1/sync',
          {'elements': elements.sublist(i, i + 500 > elements.length ? elements.length : i + 500)});
      out.addAll(r['elements'] as List);
      enFile += (r['en_file'] as num).toInt();
    }
    return {'elements': out, 'en_file': enFile};
  }
}