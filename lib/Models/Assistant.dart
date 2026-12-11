import 'package:unistream/Models/Ajout_Oeuvre.dart';

/// Comment la question a été saisie : le serveur tolère les fautes de transcription en voix.
enum SaisieAssistant { texte, voix }

/// Un évènement du flux SSE de `POST /v1/assistant`, tel que lu, avant interprétation.
/// [type] vaut « message » quand le serveur n'a pas écrit de ligne `event:`.
class EvenementSse {
  final String type;
  final Map<String, dynamic> donnees;
  const EvenementSse(this.type, [this.donnees = const {}]);

  @override
  String toString() => 'EvenementSse($type, $donnees)';
}

/// Ce que le serveur PROPOSE de faire ; rien ne s'exécute sans un toucher de l'utilisateur.
enum TypeAction { ajouter, ouvrirFiche, regarder }

class ActionProposee {
  final TypeAction type;
  final String cle; // « id_site|chemin »
  final int? saison;
  final int? episode;
  const ActionProposee(this.type, this.cle, {this.saison, this.episode});

  static const _types = {
    'ajouter': TypeAction.ajouter,
    'ouvrir_fiche': TypeAction.ouvrirFiche,
    'regarder': TypeAction.regarder,
  };

  /// null pour un type inconnu ou une clé absente : une action qu'on ne comprend pas n'est jamais proposée.
  static ActionProposee? depuisJson(Map<String, dynamic> j) {
    final type = _types[j['type']];
    final cle = j['cle'];
    if (type == null || cle is! String || cle.isEmpty) return null;
    return ActionProposee(type, cle,
        saison: (j['saison'] as num?)?.toInt(), episode: (j['episode'] as num?)?.toInt());
  }

  @override
  bool operator ==(Object o) =>
      o is ActionProposee && o.type == type && o.cle == cle && o.saison == saison && o.episode == episode;
  @override
  int get hashCode => Object.hash(type, cle, saison, episode);
}

/// Un morceau de réponse, dans l'ordre d'arrivée des évènements.
sealed class Segment {
  const Segment();
}

/// Ligne d'état provisoire (« Je cherche sur 8 sites… ») : effacée au premier texte qui suit.
class SegmentEtape extends Segment {
  final String outil;
  final String libelle;
  const SegmentEtape(this.outil, this.libelle);
}

class SegmentTexte extends Segment {
  final String texte;
  const SegmentTexte(this.texte);
}

/// Rangée de cartes : même format que les résultats de recherche de l'ajout.
class SegmentOeuvres extends Segment {
  final List<VersionTrouvee> oeuvres;
  const SegmentOeuvres(this.oeuvres);
}

class SegmentAction extends Segment {
  final ActionProposee action;
  const SegmentAction(this.action);
}

/// Où en est une réponse. Tout sauf [enCours] est définitif.
enum FinReponse {
  enCours,
  termine,
  /// `erreur` reçue, ou serveur indisponible avant le flux.
  erreur,
  /// Coupée par le serveur à 90 s.
  limiteDuree,
  /// Annulée par l'utilisateur, ou connexion fermée sans `fin`.
  interrompue,
  /// 15 s sans aucun évènement : l'appli abandonne.
  silence,
}

class ReponseAssistant {
  final String? id;
  final List<Segment> segments;
  final FinReponse fin;
  final String? erreur; // message lisible, quand fin vaut erreur, silence ou interrompue

  const ReponseAssistant({this.id, this.segments = const [], this.fin = FinReponse.enCours, this.erreur});

  bool get terminee => fin != FinReponse.enCours;

  ReponseAssistant copier({String? id, List<Segment>? segments, FinReponse? fin, String? erreur}) =>
      ReponseAssistant(
        id: id ?? this.id,
        segments: segments ?? this.segments,
        fin: fin ?? this.fin,
        erreur: erreur ?? this.erreur,
      );

  /// Tout le texte de la réponse, pour l'historique renvoyé au serveur.
  String get texte => segments.whereType<SegmentTexte>().map((s) => s.texte).join();

  /// Clés des cartes affichées : le modèle sait ce qu'il a montré sans qu'on lui renvoie les fiches.
  List<String> get clesOeuvres =>
      [for (final s in segments.whereType<SegmentOeuvres>()) for (final o in s.oeuvres) o.cle];
}

/// Une question et sa réponse.
class EchangeAssistant {
  final String question;
  final SaisieAssistant saisie;
  final ReponseAssistant reponse;
  const EchangeAssistant(this.question, this.saisie, this.reponse);

  EchangeAssistant avecReponse(ReponseAssistant r) => EchangeAssistant(question, saisie, r);
}
