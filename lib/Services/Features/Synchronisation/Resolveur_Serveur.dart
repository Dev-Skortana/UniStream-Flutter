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

  Future<bool> _repond(String base, {bool secondEssai = false}) async {
    // Mesure du 15/12 : le premier appel d'une session dépassait 2 s alors que le serveur répond en
    // moins de 100 ms. Hypothèse : fil principal bloqué au démarrage (la réponse arrive mais n'est pas
    // lue). On note le plus long écart entre deux tops de 100 ms : s'il approche 2 s, c'est l'appli.
    final chrono = Stopwatch()..start();
    var dernier = 0, pireBlocage = 0;
    final sonde = Timer.periodic(const Duration(milliseconds: 100), (_) {
      final t = chrono.elapsedMilliseconds;
      if (t - dernier > pireBlocage) pireBlocage = t - dernier;
      dernier = t;
    });
    String mesure() {
      final t = chrono.elapsedMilliseconds;
      final blocage = t - dernier > pireBlocage ? t - dernier : pireBlocage; // le dernier écart compte aussi
      return '$t ms, fil principal bloqué jusqu\'à $blocage ms';
    }
    try {
      final r = await _client.get(Uri.parse('$base/v1/sante')).timeout(delaiTest);
      final ok = r.statusCode < 500; // 401 = joignable ; 502 = proxy OK mais API tombée
      if (!ok) debugPrint("[Serveur] $base : HTTP ${r.statusCode}");
      if (chrono.elapsedMilliseconds > 500) debugPrint("[Serveur] $base : réponse lente (${mesure()})");
      return ok;
    } on TimeoutException {
      final t = chrono.elapsedMilliseconds;
      final blocage = t - dernier > pireBlocage ? t - dernier : pireBlocage;
      // Fil principal bloqué une bonne partie du délai (démarrage) : la réponse est peut-être déjà
      // arrivée sans avoir été lue. Le délai n'a pas mesuré le serveur : un second essai, une seule fois.
      if (!secondEssai && blocage > delaiTest.inMilliseconds ~/ 4) {
        debugPrint("[Serveur] $base : délai dépassé pendant un blocage de l'appli (${mesure()}), nouvel essai");
        return _repond(base, secondEssai: true);
      }
      debugPrint("[Serveur] $base : pas de réponse en ${delaiTest.inSeconds} s (${mesure()})");
      return false;
    } catch (e) {
      debugPrint("[Serveur] $base : $e");
      return false;
    } finally {
      sonde.cancel();
    }
  }
}