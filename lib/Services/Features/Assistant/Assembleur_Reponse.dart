import 'package:unistream/Models/Ajout_Oeuvre.dart';
import 'package:unistream/Models/Assistant.dart';

/// Construit une [ReponseAssistant] évènement par évènement (logique pure, sans réseau).
///
/// Règles du contrat (§ 6 « Assistant IA ») :
/// - `etape` : ligne provisoire, effacée au premier `texte` qui suit ;
/// - `texte` : ajouté au segment texte en cours (un nouveau segment après des cartes ou un bouton) ;
/// - `oeuvres`, `action` : un segment chacun ; une action incomprise n'est pas proposée ;
/// - `erreur` : mémorisée, la réponse attend `fin` ;
/// - type inconnu, ou évènement après `fin` : ignoré (lecteur tolérant).
class AssembleurReponse {
  static const _fins = {
    'termine': FinReponse.termine,
    'erreur': FinReponse.erreur,
    'limite_duree': FinReponse.limiteDuree,
  };

  static ReponseAssistant appliquer(ReponseAssistant r, EvenementSse e) {
    if (r.terminee) return r;
    final d = e.donnees;
    switch (e.type) {
      case 'debut':
        return r.copier(id: d['id'] as String?);

      case 'etape':
        final libelle = '${d['libelle'] ?? ''}'.trim();
        if (libelle.isEmpty) return r;
        // une seule étape à la fois : la nouvelle remplace la précédente
        return r.copier(segments: [..._sansEtape(r.segments), SegmentEtape('${d['outil'] ?? ''}', libelle)]);

      case 'texte':
        final delta = d['delta'];
        if (delta is! String || delta.isEmpty) return r;
        final segs = _sansEtape(r.segments);
        if (segs.isNotEmpty && segs.last is SegmentTexte) {
          final dernier = segs.last as SegmentTexte;
          return r.copier(segments: [...segs.sublist(0, segs.length - 1), SegmentTexte(dernier.texte + delta)]);
        }
        return r.copier(segments: [...segs, SegmentTexte(delta)]);

      case 'oeuvres':
        final liste = d['oeuvres'];
        if (liste is! List) return r;
        final oeuvres = <VersionTrouvee>[];
        for (final o in liste) {
          try {
            oeuvres.add(VersionTrouvee.depuisJson((o as Map).cast<String, dynamic>()));
          } catch (_) {
            // fiche incomplète : on garde les autres
          }
        }
        if (oeuvres.isEmpty) return r;
        return r.copier(segments: [..._sansEtape(r.segments), SegmentOeuvres(oeuvres)]);

      case 'action':
        final a = ActionProposee.depuisJson(d);
        if (a == null) return r;
        // le même bouton deux fois ne s'affiche qu'une fois
        if (r.segments.any((s) => s is SegmentAction && s.action == a)) return r;
        return r.copier(segments: [...r.segments, SegmentAction(a)]);

      case 'erreur':
        return r.copier(erreur: '${d['message'] ?? d['code'] ?? 'Erreur du serveur'}');

      case 'fin':
        final fin = _fins[d['raison']] ?? (r.erreur != null ? FinReponse.erreur : FinReponse.termine);
        return r.copier(segments: _sansEtape(r.segments), fin: fin);

      default:
        return r;
    }
  }

  static List<Segment> _sansEtape(List<Segment> s) =>
      s.any((x) => x is SegmentEtape) ? [for (final x in s) if (x is! SegmentEtape) x] : s;
}
