import 'package:flutter/foundation.dart';
import 'package:unistream/Models/Ajout_Oeuvre.dart';
import 'package:unistream/Models/Assistant.dart';
import 'package:unistream/Models/Recherche_Sites.dart';

/// Évènements SSE de `POST /v1/recherches` → [EtatRecherche]. Logique pure, testée.
///
/// TOLÉRANT, comme pour l'assistant : un évènement ou un champ inconnu est ignoré ; une fiche ou une
/// œuvre illisible est sautée, jamais une erreur. L'appli ne suppose pas l'ordre garanti par le serveur :
/// une fiche dont le groupe n'est pas (encore) dans le catalogue va dans « Autres résultats ».
class AssembleurRecherche {
  static EtatRecherche appliquer(EtatRecherche e, EvenementSse ev, {void Function(String)? trace}) {
    if (e.terminee) return e; // rien après la fin, même si le serveur en envoie
    final d = ev.donnees;
    switch (ev.type) {
      case 'debut':
        return e.copier(id: d['id']?.toString(), cache: d['cache'] == true);

      case 'site':
        final statut = StatutSite.depuis(d['statut']);
        final id = d['id_site'];
        if (statut == null || id is! String || id.isEmpty) {
          trace?.call('site illisible : $d');
          return e;
        }
        final s = EtatSite(id, d['nom'] is String ? d['nom'] as String : id, statut,
            cache: d['cache'] == true, dureeMs: (d['duree_ms'] as num?)?.toInt());
        final i = e.sites.indexWhere((x) => x.idSite == id);
        final sites = [...e.sites];
        if (i < 0) {
          sites.add(s);
        } else {
          sites[i] = s;
        }
        return e.copier(sites: sites);

      case 'catalogue':
        final liste = d['oeuvres'] is List ? d['oeuvres'] as List : const [];
        return e.copier(
          catalogue: liste.map(OeuvreCatalogue.depuisJson).whereType<OeuvreCatalogue>().toList(), // langage 3.6 : pas de ?élément
          catalogueRecu: true,
          catalogueComplet: d['complet'] != false,
        );

      case 'oeuvres':
        final liste = d['oeuvres'] is List ? d['oeuvres'] as List : const [];
        final vues = {for (final f in e.fiches) f.cle};
        final fiches = [...e.fiches];
        final groupes = {...e.groupeDe};
        for (final x in liste) {
          if (x is! Map) continue;
          final VersionTrouvee v;
          try {
            v = VersionTrouvee.depuisJson(x.cast<String, dynamic>());
          } catch (err) {
            trace?.call('fiche illisible ($err) : $x');
            continue;
          }
          if (!vues.add(v.cle)) continue; // jamais deux fois la même fiche
          fiches.add(v);
          groupes[v.cle] = x['cle_catalogue'] is String ? x['cle_catalogue'] as String : null;
        }
        return e.copier(fiches: fiches, groupeDe: groupes);

      case 'erreur':
        return e.copier(erreur: '${d['message'] ?? d['code'] ?? 'erreur du serveur'}');

      case 'fin':
        return terminer(e, '${d['raison'] ?? 'termine'}');

      default:
        if (ev.type != 'etape') trace?.call('évènement ignoré : ${ev.type}');
        return e; // etape (veille) et évènements inconnus : rien à afficher
    }
  }

  /// Fin de recherche, par le serveur (`fin`) ou par l'appli (silence, coupure, annulation) : un site
  /// encore « en cours » n'a pas répondu à temps, il devient injoignable (contrat : état final garanti).
  static EtatRecherche terminer(EtatRecherche e, String raison) {
    if (e.terminee) return e;
    return e.copier(
      terminee: true,
      raisonFin: raison,
      sites: [for (final s in e.sites) s.statut == StatutSite.enCours ? s.avecStatut(StatutSite.injoignable) : s],
    );
  }

  @visibleForTesting
  static EtatRecherche rejouer(String saisie, List<EvenementSse> evs) =>
      evs.fold(EtatRecherche(saisie: saisie), (e, ev) => appliquer(e, ev));
}
