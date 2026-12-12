import 'package:unistream/Models/Ajout_Oeuvre.dart';
import 'package:unistream/Models/Assistant.dart';

/// Un bloc à afficher : un segment seul, ou des actions consécutives regroupées sur une rangée.
sealed class BlocReponse {
  const BlocReponse();
}

class BlocSegment extends BlocReponse {
  final Segment segment;
  const BlocSegment(this.segment);
}

class BlocActions extends BlocReponse {
  final List<ActionProposee> actions;
  const BlocActions(this.actions);
}

/// Mise en forme de l'assistant (logique pure, testée dans test/presentation_assistant_test.dart).
class PresentationAssistant {
  /// Les actions qui se suivent forment une seule rangée de boutons.
  static List<BlocReponse> blocs(List<Segment> segments) {
    final out = <BlocReponse>[];
    for (final s in segments) {
      if (s is SegmentAction) {
        if (out.isNotEmpty && out.last is BlocActions) {
          final dernier = out.removeLast() as BlocActions;
          out.add(BlocActions([...dernier.actions, s.action]));
        } else {
          out.add(BlocActions([s.action]));
        }
      } else {
        out.add(BlocSegment(s));
      }
    }
    return out;
  }

  /// L'œuvre visée par une action, cherchée parmi les cartes de la même réponse.
  static VersionTrouvee? oeuvreDe(ActionProposee a, List<Segment> segments) {
    for (final s in segments) {
      if (s is SegmentOeuvres) {
        for (final o in s.oeuvres) {
          if (o.cle == a.cle) return o;
        }
      }
    }
    return null;
  }

  /// « Reprendre S1 · É4 », « Ajouter Mushishi », « Voir la fiche »…
  /// [possedee] : l'œuvre est déjà dans la bibliothèque ; « ajouter » devient alors « Voir » (un ajout en
  /// double est refusé de toute façon, autant ne pas le proposer).
  static String libelle(ActionProposee a, VersionTrouvee? oeuvre, {required bool possedee}) {
    final titre = oeuvre?.titreOeuvre;
    switch (a.type) {
      case TypeAction.regarder:
        final (s, e) = (a.saison, a.episode);
        return s != null && e != null ? 'Reprendre S$s · É$e' : 'Regarder';
      case TypeAction.ajouter:
        if (possedee) return titre == null ? 'Voir la fiche' : 'Voir $titre';
        return titre == null ? 'Ajouter' : 'Ajouter $titre';
      case TypeAction.ouvrirFiche:
        return titre == null ? 'Voir la fiche' : 'Voir $titre';
    }
  }

  /// Message sous une réponse qui n'a pas abouti ; null quand tout va bien.
  static String? etatFin(ReponseAssistant r) => switch (r.fin) {
        FinReponse.enCours || FinReponse.termine => null,
        FinReponse.limiteDuree => 'Réponse interrompue (trop longue)',
        FinReponse.interrompue => r.erreur ?? 'Réponse interrompue',
        FinReponse.erreur || FinReponse.silence => r.erreur ?? 'L\'assistant n\'a pas pu répondre',
      };

  /// Texte du modèle prêt à afficher : le contrat dit « ni balise ni URL », mais un modèle laisse parfois
  /// passer un appel d'outil écrit à la main (`<call:montrer_oeuvres …/>`), du HTML (`<br>`,
  /// `<button>…</button>`) ou une clé (`(cle: …)`). On les retire plutôt que de les montrer.
  /// Le serveur doit les empêcher : ceci n'est qu'un filet.
  static final List<RegExp> _pollution = [
    RegExp(r'<call:[^>]*>', dotAll: true),
    RegExp(r'<button[^>]*>.*?</button>', caseSensitive: false, dotAll: true),
    RegExp(r'</?[a-zA-Z][a-zA-Z0-9]*(\s[^<>]*)?/?>'),
    RegExp(r'\(\s*cl[eé]\s*:[^)]*\)', caseSensitive: false),
  ];

  /// Vrai si le texte contient ce que le contrat interdit depuis le 12/12
  /// (balise, appel d'outil écrit, clé de fiche) : `nettoyer` ne devrait
  /// plus rien trouver, c'est un défaut à signaler au serveur.
  static bool pollue(String texte) => _pollution.any((r) => r.hasMatch(texte));

  static String nettoyer(String texte) {
    var t = texte;
    for (final r in _pollution) {
      t = t.replaceAll(r, '');
    }
    t = t.replaceAll(RegExp(r'[ \t]+\n'), '\n').replaceAll(RegExp(r'\n{3,}'), '\n\n');
    return t.trim();
  }

  /// « 22 h 41 »
  static String heure(DateTime d) => '${d.hour} h ${d.minute.toString().padLeft(2, '0')}';
}
