import 'package:unistream/Models/Ajout_Oeuvre.dart';
import 'package:unistream/Models/Assistant.dart';
import 'package:unistream/Services/Features/Assistant/Presentation_Assistant.dart';

/// Ce que l'écran TV de l'assistant affiche d'un échange (logique pure, testée).
///
/// Sur TV, un seul échange à l'écran, le dernier : la question, le texte d'un
/// bloc, les cartes à droite, les boutons sous le texte. L'historique reste
/// dans le ViewModel et part avec la question suivante (contexte du serveur).
class VueTv {
  final String question;

  /// Tous les segments de texte, dans l'ordre.
  final String texte;

  /// Ligne d'attente (« Je cherche sur 8 sites… ») tant que la réponse s'écrit.
  final String? attente;

  /// Toutes les cartes de la réponse, sans doublon de clé.
  final List<VersionTrouvee> oeuvres;
  final List<ActionProposee> actions;
  final bool enCours;

  /// « Interrompue », « Pas de réponse »… (voir PresentationAssistant.etatFin).
  final String? etatFin;

  const VueTv({
    required this.question,
    required this.texte,
    required this.attente,
    required this.oeuvres,
    required this.actions,
    required this.enCours,
    required this.etatFin,
  });
}

class PresentationTv {
  PresentationTv._();

  /// Premier contact : une liste verticale, ↑ ↓ seulement (maquette, écran 10).
  /// Espace insécable avant « ? » : le signe ne part jamais seul à la ligne.
  static const List<String> questions = [
    'Un anime court pour ce soir',
    'Quoi de neuf cette semaine\u00A0?',
    'Un drama dans le genre des miens',
    'Où regarder la suite de ma dernière série\u00A0?',
  ];

  /// Relances d'un clic sous une réponse : (libellé de la puce, question envoyée).
  /// Sur TV, taper coûte cher : ces trois-là évitent le clavier le plus souvent.
  static const List<(String, String)> relances = [
    ('En VF', 'Plutôt en VF'),
    ('Autre chose', 'Propose-moi autre chose'),
    ('Plus court', 'Plus court encore'),
  ];

  /// « 01 », « 02 »…
  static String rang(int i) => (i + 1).toString().padLeft(2, '0');

  static VueTv? derniere(List<EchangeAssistant> echanges) {
    if (echanges.isEmpty) return null;
    final e = echanges.last;
    final r = e.reponse;
    final textes = <String>[];
    final oeuvres = <VersionTrouvee>[];
    final cles = <String>{};
    final actions = <ActionProposee>[];
    String? etape;
    for (final s in r.segments) {
      switch (s) {
        case SegmentTexte(:final texte):
          final t = texte.trim();
          if (t.isNotEmpty) textes.add(t);
        case SegmentOeuvres(oeuvres: final liste):
          for (final o in liste) {
            if (cles.add(o.cle)) oeuvres.add(o);
          }
        case SegmentAction(:final action):
          actions.add(action);
        case SegmentEtape(:final libelle):
          etape = libelle;
      }
    }
    return VueTv(
      question: e.question,
      texte: textes.join('\n\n'),
      attente: r.terminee ? null : (etape ?? 'Je réfléchis…'),
      oeuvres: oeuvres,
      actions: actions,
      enCours: !r.terminee,
      etatFin: PresentationAssistant.etatFin(r),
    );
  }
}
