import 'package:unistream/Models/Ajout_Oeuvre.dart';

/// Recherche sur les sites (`POST /v1/recherches`, contrat du 15/12, § 6) : ce que l'appli en sait à un
/// instant donné. Immuable : l'assembleur rend un nouvel état à chaque évènement.

enum StatutSite {
  enCours,
  /// Le site a répondu avec au moins une fiche.
  trouve,
  /// Le site a RÉPONDU, sans fiche. Ce n'est pas « pas de réponse ».
  rien,
  /// Refus, vérification, domaine déplacé, page non reconnue, délai : on ne sait pas.
  injoignable;

  static StatutSite? depuis(Object? s) => switch (s) {
        'en_cours' => StatutSite.enCours,
        'trouve' => StatutSite.trouve,
        'rien' => StatutSite.rien,
        'injoignable' => StatutSite.injoignable,
        _ => null,
      };

  bool get estFinal => this != StatutSite.enCours;
}

class EtatSite {
  final String idSite;
  final String nom;
  final StatutSite statut;
  /// Réponse servie par le cache du serveur (traces seulement).
  final bool cache;
  final int? dureeMs;
  const EtatSite(this.idSite, this.nom, this.statut, {this.cache = false, this.dureeMs});

  EtatSite avecStatut(StatutSite s) => EtatSite(idSite, nom, s, cache: cache, dureeMs: dureeMs);
}

/// Une œuvre du catalogue (TMDB, sinon AniList). Sert à l'affichage SEULEMENT : un même groupe peut
/// réunir des œuvres distinctes de l'index (règle du contrat).
class OeuvreCatalogue {
  final String cle; // tmdb:tv:<id> · tmdb:movie:<id> · anilist:<id>
  final String titre;
  final List<String> titresAlternatifs;
  final int? annee;
  final String famille; // Anime | Drama | '' (live action côté appli)
  final String? nature;
  final String? affiche;
  const OeuvreCatalogue({
    required this.cle,
    required this.titre,
    this.titresAlternatifs = const [],
    this.annee,
    this.famille = '',
    this.nature,
    this.affiche,
  });

  /// null si l'entrée est inutilisable (pas de clé ni de titre) : elle est ignorée, pas une erreur.
  static OeuvreCatalogue? depuisJson(Object? x) {
    if (x is! Map) return null;
    final cle = x['cle_catalogue'], titre = x['titre'];
    if (cle is! String || cle.isEmpty || titre is! String || titre.trim().isEmpty) return null;
    return OeuvreCatalogue(
      cle: cle,
      titre: titre.trim(),
      titresAlternatifs: [for (final t in (x['titres_alternatifs'] is List ? x['titres_alternatifs'] as List : const [])) '$t'],
      annee: (x['annee'] as num?)?.toInt(),
      famille: x['famille'] is String ? x['famille'] as String : '',
      nature: x['nature'] as String?,
      affiche: x['affiche'] as String?,
    );
  }
}

class EtatRecherche {
  /// La saisie telle que validée (pas le texte du champ, qui peut avoir changé depuis).
  final String saisie;
  final String? id;
  /// Tous les sites servis par le cache du serveur (rien n'a été réinterrogé).
  final bool cache;
  /// Dans l'ordre d'apparition.
  final List<EtatSite> sites;
  final List<OeuvreCatalogue> catalogue;
  final bool catalogueRecu;
  /// false : TMDB ou AniList n'a pas répondu, la liste peut être incomplète.
  final bool catalogueComplet;
  /// Dans l'ordre d'arrivée, une seule fois par clé de fiche.
  final List<VersionTrouvee> fiches;
  /// clé de fiche → clé catalogue (null : « Autres résultats »).
  final Map<String, String?> groupeDe;
  final bool terminee;
  /// termine · erreur · limite_duree (serveur) ; silence · coupure · annulee (appli).
  final String? raisonFin;
  final String? erreur;

  const EtatRecherche({
    required this.saisie,
    this.id,
    this.cache = false,
    this.sites = const [],
    this.catalogue = const [],
    this.catalogueRecu = false,
    this.catalogueComplet = true,
    this.fiches = const [],
    this.groupeDe = const {},
    this.terminee = false,
    this.raisonFin,
    this.erreur,
  });

  EtatRecherche copier({
    String? id,
    bool? cache,
    List<EtatSite>? sites,
    List<OeuvreCatalogue>? catalogue,
    bool? catalogueRecu,
    bool? catalogueComplet,
    List<VersionTrouvee>? fiches,
    Map<String, String?>? groupeDe,
    bool? terminee,
    String? raisonFin,
    String? erreur,
  }) =>
      EtatRecherche(
        saisie: saisie,
        id: id ?? this.id,
        cache: cache ?? this.cache,
        sites: sites ?? this.sites,
        catalogue: catalogue ?? this.catalogue,
        catalogueRecu: catalogueRecu ?? this.catalogueRecu,
        catalogueComplet: catalogueComplet ?? this.catalogueComplet,
        fiches: fiches ?? this.fiches,
        groupeDe: groupeDe ?? this.groupeDe,
        terminee: terminee ?? this.terminee,
        raisonFin: raisonFin ?? this.raisonFin,
        erreur: erreur ?? this.erreur,
      );

  List<EtatSite> sitesAvec(StatutSite s) => [for (final x in sites) if (x.statut == s) x];

  /// « n site(s) n'ont pas répondu » : c'est ce qui justifie « Réessayer ».
  int get injoignables => sitesAvec(StatutSite.injoignable).length;

  /// Avancement 0..1 pour la ligne de progression (sites dans un état final).
  double get avancement => sites.isEmpty ? 0 : sites.where((s) => s.statut.estFinal).length / sites.length;

  /// Œuvres du catalogue sans aucune fiche, une fois la recherche finie : « Pas trouvé sur les sites interrogés ».
  List<OeuvreCatalogue> get sansFiche {
    if (!terminee) return const [];
    final avecFiche = groupeDe.values.whereType<String>().toSet();
    return [for (final o in catalogue) if (!avecFiche.contains(o.cle)) o];
  }

  /// Fiches d'une œuvre du catalogue ; [cleCatalogue] null : celles sans groupe sûr (« Autres résultats »),
  /// y compris celles dont la clé n'est pas dans le catalogue reçu.
  List<VersionTrouvee> fichesDe(String? cleCatalogue) {
    final connues = {for (final o in catalogue) o.cle};
    return [
      for (final f in fiches)
        if (cleCatalogue == null
            ? (groupeDe[f.cle] == null || !connues.contains(groupeDe[f.cle]))
            : groupeDe[f.cle] == cleCatalogue)
          f
    ];
  }
}
