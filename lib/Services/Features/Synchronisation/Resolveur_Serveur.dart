import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// Choisit l'adresse du serveur joignable parmi [candidats] (ordre = priorité).
/// Les tests partent en parallèle ; le choix est gardé [dureeCache].
class ResolveurServeur {
  ResolveurServeur({
    required List<String> candidats,
    this.delaiTest = const Duration(seconds: 2),
    this.dureeCache = const Duration(minutes: 2),
    http.Client? client,
  })  : candidats = [for (final u in candidats) u.replaceAll(RegExp(r'/+$'), '')],
        _client = client ?? http.Client();

  final List<String> candidats;
  final Duration delaiTest;
  final Duration dureeCache;
  final http.Client _client;

  String? _choisie;
  DateTime? _choisieLe;
  Future<String?>? _enCours;

  /// Adresse joignable, ou null si aucune ne répond.
  Future<String?> url() {
    final c = _choisie, t = _choisieLe;
    if (c != null && t != null && DateTime.now().difference(t) < dureeCache) {
      return Future.value(c);
    }
    // Plusieurs appels simultanés partagent la même résolution.
    return _enCours ??= _resoudre().whenComplete(() => _enCours = null);
  }

  /// À appeler quand une vraie requête échoue (réseau changé).
  void invalider() {
    _choisie = null;
    _choisieLe = null;
  }

  Future<String?> _resoudre() async {
    final tests = [for (final u in candidats) _repond(u)];
    for (var i = 0; i < candidats.length; i++) {
      if (await tests[i]) {
        _choisie = candidats[i];
        _choisieLe = DateTime.now();
        debugPrint("[Serveur] adresse retenue : $_choisie");
        return _choisie;
      }
    }
    invalider();
    debugPrint("[Serveur] aucune adresse ne répond (${candidats.join(', ')})");
    return null;
  }

  Future<bool> _repond(String base) async {
    try {
      final r = await _client.get(Uri.parse('$base/v1/sante')).timeout(delaiTest);
      final ok = r.statusCode < 500; // 401 = joignable ; 502 = proxy OK mais API tombée
      if (!ok) debugPrint("[Serveur] $base : HTTP ${r.statusCode}");
      return ok;
    } on TimeoutException {
      debugPrint("[Serveur] $base : pas de réponse en ${delaiTest.inSeconds} s");
      return false;
    } catch (e) {
      debugPrint("[Serveur] $base : $e");
      return false;
    }
  }
}