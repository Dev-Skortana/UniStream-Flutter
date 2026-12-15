import 'package:flutter/foundation.dart';
import 'package:unistream/Models/Assistant.dart';
import 'package:unistream/Services/Features/Assistant/Lecteur_Sse.dart';
import 'package:unistream/Services/Features/Synchronisation/Api_Unistream.dart';

/// D'où viennent les résultats de la recherche sur les sites. Les refus (clé, limite) sont levés en
/// [ApiUnistreamException] AVANT le flux ; le flux ne porte que des évènements.
abstract class SourceRecherche {
  Future<Stream<EvenementSse>> chercher(String q);
}

/// Le vrai serveur : `POST /v1/recherches` (contrat du 15/12).
class SourceRechercheServeur implements SourceRecherche {
  final ApiUnistream _api;
  SourceRechercheServeur([ApiUnistream? api]) : _api = api ?? ApiUnistream();

  @override
  Future<Stream<EvenementSse>> chercher(String q) async =>
      LecteurSse.depuisOctets(await _api.ouvrirFlux('/v1/recherches', {'q': q.trim()}),
          ignore: (m) => debugPrint('[Recherche] évènement ignoré : $m'));
}

/// `RECHERCHE_SOURCE` dans config.json : `serveur` (par défaut) ou `faux` (scénarios du contrat, sans
/// serveur : démo et écrans avant la mise en service de la route).
class ConfigRecherche {
  static const String source = String.fromEnvironment('RECHERCHE_SOURCE', defaultValue: 'serveur');
  static bool get fauxFlux => source == 'faux';
}

/// Le bouton « Chercher aussi sur les sites » et le déclenchement d'office n'existent que si le serveur
/// sait faire : champ `recherches` de /v1/sante (contrat). Absent ou false : masqué. Serveur muet : on
/// garde la dernière réponse (même logique que l'assistant). Au démarrage, masqué tant qu'on ne sait pas.
class DisponibiliteRecherche {
  static final ValueNotifier<bool> disponible = ValueNotifier(ConfigRecherche.fauxFlux);

  /// [sante] : corps de /v1/sante, ou null si le serveur n'a pas répondu.
  static void depuisSante(Map<String, dynamic>? sante) {
    if (ConfigRecherche.fauxFlux) {
      disponible.value = true;
      return;
    }
    if (sante == null) return; // muet : on ne sait pas, ce n'est pas « non »
    final r = sante['recherches'] == true;
    if (r != disponible.value) debugPrint('[Recherche] /v1/sante : recherches = $r');
    disponible.value = r;
  }
}
