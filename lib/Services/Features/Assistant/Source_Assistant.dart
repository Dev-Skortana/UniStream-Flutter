import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:unistream/Models/Assistant.dart';
import 'package:unistream/Services/Features/Assistant/Lecteur_Sse.dart';
import 'package:unistream/Services/Features/Synchronisation/Api_Unistream.dart';

/// D'où viennent les réponses de l'assistant. Les refus (clé, limite, serveur indisponible) sont levés
/// en [ApiUnistreamException] AVANT le flux ; le flux, lui, ne porte que des évènements.
abstract class SourceAssistant {
  Future<Stream<EvenementSse>> demander(Map<String, dynamic> corps);
}

/// Le vrai serveur : `POST /v1/assistant`.
class SourceAssistantServeur implements SourceAssistant {
  final ApiUnistream _api;
  SourceAssistantServeur([ApiUnistream? api]) : _api = api ?? ApiUnistream();

  @override
  Future<Stream<EvenementSse>> demander(Map<String, dynamic> corps) async =>
      LecteurSse.depuisOctets(await _api.ouvrirFlux('/v1/assistant', corps),
          ignore: (m) => _trace('évènement ignoré : $m'));

  static void _trace(String m) => debugPrint('[Assistant] $m');
}

/// Quelle source utiliser : `ASSISTANT_SOURCE` dans config.json. Le serveur par défaut depuis que la
/// route existe (11/12) ; `faux` rejoue les scénarios du contrat, sans modèle (démo, tests d'écran).
class ConfigAssistant {
  static const String source = String.fromEnvironment('ASSISTANT_SOURCE', defaultValue: 'serveur');
  static bool get fauxFlux => source == 'faux';
}
