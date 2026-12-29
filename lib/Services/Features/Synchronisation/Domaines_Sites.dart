import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:gathering_datas_videos_from_web/gathering_datas_videos_from_web.dart'
    show ManipulateJsonFileRegister;
import 'package:gathering_urls_videos_from_web/gathering_urls_videos_from_web.dart'
    show ManipulateJsonFileRedirect;
import 'package:shared_preferences/shared_preferences.dart';

import 'Api_Unistream.dart';

/// Domaines des sites lus sur le serveur (`GET /v1/sites`, contrat du 29/12).
///
/// Les sites changent d'extension tous les deux ou trois jours ; l'appli, elle,
/// n'est pas recompilée à chaque fois. Les adresses reçues sont gardées sur
/// l'appareil (la recherche du téléphone sert surtout quand le serveur est
/// injoignable) et passent devant le registre livré avec les paquets.
class DomainesSites {
  static const String cleMemoire = 'domaines_sites';

  /// Au démarrage : les adresses gardées tout de suite, puis celles du serveur.
  /// Ne lève jamais : en cas d'échec, l'appli garde ce qu'elle a.
  static Future<void> demarrer({ApiUnistream? api}) async {
    try {
      final registre = await ManipulateJsonFileRegister.getRegistreEmbarque();
      final prefs = await SharedPreferences.getInstance();
      final gardees = encoreValables(registre, _decoder(prefs.getString(cleMemoire)));
      _appliquer(registre, gardees, 'gardés');

      if (api == null && !ApiUnistreamConfig.configuree) return;
      final recues = accepter(registre, await (api ?? ApiUnistream()).sites());
      if (recues == null) {
        debugPrint('[Domaines] réponse du serveur illisible : adresses inchangées');
        return;
      }
      // Un site refusé ou absent de la réponse garde sa dernière adresse connue.
      final toutes = {...gardees, ...recues};
      await prefs.setString(cleMemoire, jsonEncode(toutes));
      _appliquer(registre, toutes, 'du serveur');
    } on ApiUnistreamException catch (e) {
      debugPrint('[Domaines] pas de réponse du serveur, adresses inchangées : $e');
    } catch (e) {
      debugPrint('[Domaines] échec, adresses inchangées : $e');
    }
  }

  /// Adresses acceptées dans la réponse de `/v1/sites` (nom → adresse), ou null
  /// si la réponse n'a pas la forme attendue. Chaque refus est tracé.
  static Map<String, String>? accepter(List<Map<String, dynamic>> registre, Object? reponse) {
    final sites = reponse is Map ? reponse['sites'] : null;
    if (sites is! List) return null;
    final actuelles = _adresses(registre);
    final acceptees = <String, String>{};
    for (final site in sites) {
      if (site is! Map) continue;
      final nom = site['nom'], url = site['url'];
      // Site que cette version de l'appli ne connaît pas : rien à remplacer.
      final actuelle = actuelles[nom];
      if (nom is! String || actuelle == null) continue;
      final motif = url is String ? motifRefus(url, actuelle) : 'adresse absente';
      if (motif == null) {
        acceptees[nom] = _sansBarre(url as String);
      } else {
        debugPrint('[Domaines] $nom : « $url » refusée ($motif)');
      }
    }
    return acceptees;
  }

  /// Adresses gardées encore utilisables avec le registre de CETTE version :
  /// après une mise à jour de l'appli, celles qu'il classe parmi les anciennes
  /// sont dépassées.
  static Map<String, String> encoreValables(
      List<Map<String, dynamic>> registre, Map<String, String> gardees) {
    final actuelles = _adresses(registre);
    final anciennes = {
      for (final l in registre)
        l['Name']: l['Anciennes_Url_Reference'] is List ? l['Anciennes_Url_Reference'] as List : const [],
    };
    return {
      for (final MapEntry(key: nom, value: url) in gardees.entries)
        if (actuelles[nom] case final actuelle?)
          if (motifRefus(url, actuelle) == null &&
              (url == actuelle || !anciennes[nom]!.contains(url)))
            nom: url,
    };
  }

  /// Pourquoi [nouvelle] ne peut pas remplacer [actuelle], ou null si elle le
  /// peut : HTTPS, même nom de site et même chemin. Seule l'extension (et un
  /// sous-domaine) change, jamais le site.
  static String? motifRefus(String nouvelle, String actuelle) {
    final n = Uri.tryParse(nouvelle), a = Uri.tryParse(actuelle);
    if (n == null || a == null || n.host.isEmpty) return 'adresse illisible';
    if (n.scheme != 'https') return 'pas en HTTPS';
    if (n.userInfo.isNotEmpty || n.hasPort || n.hasQuery || n.hasFragment) return 'adresse inattendue';
    final nom = nomDuSite(n.host);
    if (nom == null || nom != nomDuSite(a.host)) return 'autre nom de site';
    if (_sansBarre(n.path) != _sansBarre(a.path)) return 'autre chemin';
    return null;
  }

  /// « ipv4.vostfree.ws » → « vostfree », « voir-anime.to » → « voiranime ».
  static String? nomDuSite(String hote) {
    final parties = hote.toLowerCase().split('.');
    if (parties.length < 2) return null;
    final nom = parties[parties.length - 2].replaceAll('-', '');
    return nom.isEmpty ? null : nom;
  }

  static void _appliquer(
      List<Map<String, dynamic>> registre, Map<String, String> domaines, String origine) {
    final actuelles = _adresses(registre);
    final changes = [
      for (final e in domaines.entries)
        if (e.value != actuelles[e.key]) '${e.key} → ${e.value}',
    ];
    // Les deux paquets ont chacun leur registre : appeler les deux, toujours.
    final liens = ManipulateJsonFileRedirect.definirDomaines(domaines);
    final fiches = ManipulateJsonFileRegister.definirDomaines(domaines);
    debugPrint('[Domaines] $origine : '
        '${changes.isEmpty ? 'identiques au registre de l\'appli' : changes.join(', ')}'
        '${changes.isEmpty || (liens && fiches) ? '' : ' (une recherche a déjà commencé : au prochain lancement)'}');
  }

  static Map<String, String> _adresses(List<Map<String, dynamic>> registre) => {
        for (final l in registre)
          if (l['Name'] is String && l['Url_Reference'] is String)
            l['Name'] as String: l['Url_Reference'] as String,
      };

  static Map<String, String> _decoder(String? texte) {
    if (texte == null) return {};
    try {
      return (jsonDecode(texte) as Map).cast<String, String>().map(MapEntry.new);
    } catch (_) {
      return {}; // mémoire illisible : comme si rien n'était gardé
    }
  }

  static String _sansBarre(String s) => s.replaceAll(RegExp(r'/+$'), '');
}
