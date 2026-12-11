import 'dart:convert';

import 'package:unistream/Models/Assistant.dart';

/// Lit un flux Server-Sent Events (`text/event-stream`) et rend un [EvenementSse] par bloc.
///
/// Lecteur TOLÉRANT : il ne connaît aucun type d'évènement. Un type inconnu passe tel quel (c'est
/// l'assembleur qui l'ignore) ; des données qui ne sont pas du JSON sont ignorées, sans erreur, et
/// signalées par [ignore]. Le serveur peut ainsi ajouter un évènement sans casser une appli installée.
class LecteurSse {
  /// Octets bruts de la réponse HTTP → évènements.
  static Stream<EvenementSse> depuisOctets(Stream<List<int>> octets, {void Function(String)? ignore}) =>
      depuisLignes(octets.transform(utf8.decoder).transform(const LineSplitter()), ignore: ignore);

  /// Lignes (sans fin de ligne) → évènements. Un bloc se termine par une ligne vide.
  static Stream<EvenementSse> depuisLignes(Stream<String> lignes, {void Function(String)? ignore}) async* {
    String? type;
    final donnees = <String>[];

    EvenementSse? emettre() {
      if (donnees.isEmpty) {
        type = null;
        return null; // bloc sans data: (commentaires seuls, battement de cœur) : rien à rendre
      }
      final brut = donnees.join('\n');
      final t = type ?? 'message';
      type = null;
      donnees.clear();
      try {
        final j = jsonDecode(brut);
        return EvenementSse(t, j is Map ? j.cast<String, dynamic>() : {'valeur': j});
      } on FormatException {
        ignore?.call('données illisibles pour « $t » : $brut');
        return null;
      }
    }

    await for (final ligne in lignes) {
      if (ligne.isEmpty) {
        final e = emettre();
        if (e != null) yield e;
      } else if (ligne.startsWith(':')) {
        // commentaire : battement de cœur du serveur
      } else {
        final i = ligne.indexOf(':');
        final champ = i < 0 ? ligne : ligne.substring(0, i);
        var valeur = i < 0 ? '' : ligne.substring(i + 1);
        if (valeur.startsWith(' ')) valeur = valeur.substring(1);
        switch (champ) {
          case 'event':
            type = valeur;
          case 'data':
            donnees.add(valeur);
          default:
            break; // id:, retry: et champs inconnus
        }
      }
    }
    // Flux fermé sans ligne vide finale : on rend quand même le dernier bloc (plus utile que strict).
    final e = emettre();
    if (e != null) yield e;
  }
}
