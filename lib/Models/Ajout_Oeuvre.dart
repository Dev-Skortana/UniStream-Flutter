import 'package:gathering_datas_videos_from_web/gathering_datas_videos_from_web.dart';

/// Une fiche de l'index (une « version » d'une œuvre : un site, une langue), telle que /v1/rechercher la renvoie.
class VersionTrouvee {
  final String cle; // « id_site|chemin »
  final String idSite;
  final String site;
  final String urlFiche;
  final String titre; // titre affiché par le site (« Lazarus (VF) ») = titre de l'appli
  final String titreOeuvre;
  final int idOeuvre;
  final String famille; // Anime | Drama | '' (inconnue)
  final String? categorie; // Film | Serie | Autre | null
  final List<String> langues; // [vf], [vostfr]…
  final String? urlPoster;

  /// Affiche de secours de l'œuvre, TMDB ou autre (contrat du 22/12) : seulement pour l'affichage, quand `urlPoster` manque ou est
  /// refusée ; jamais une preuve d'identité ni une clé de fusion.
  final String? afficheSecours;
  final int score;
  final String? correspondance; // mot | debut | partielle (null : nouveautés, sans recherche)
  /// Fiche « sœur » : son titre ne correspond pas à la recherche, elle vient avec son œuvre (après une fusion,
  /// « l'attaque des titans » ramène aussi la fiche Anime-sama « Shingeki no Kyojin »).
  final bool parOeuvre;
  /// Autre nom de l'œuvre qui l'a fait trouver (« Attack on Titan ») quand aucune de ses fiches ne correspondait.
  final String? trouvePar;
  /// Format de l'œuvre (Film, Série, Film d'animation…), axe distinct de la famille ; null si inconnu.
  final String? nature;

  VersionTrouvee({
    required this.cle,
    required this.idSite,
    required this.site,
    required this.urlFiche,
    required this.titre,
    required this.titreOeuvre,
    required this.idOeuvre,
    required this.famille,
    required this.categorie,
    required this.langues,
    required this.urlPoster,
    this.afficheSecours,
    required this.score,
    this.correspondance,
    this.parOeuvre = false,
    this.trouvePar,
    this.nature,
  });

  factory VersionTrouvee.depuisJson(Map<String, dynamic> j) => VersionTrouvee(
        cle: '${j['cle']}',
        idSite: '${j['id_site']}',
        site: '${j['site'] ?? j['id_site']}',
        urlFiche: '${j['url_fiche']}',
        titre: '${j['titre'] ?? ''}'.trim(),
        titreOeuvre: '${j['titre_oeuvre'] ?? j['titre'] ?? ''}'.trim(),
        idOeuvre: (j['oeuvre_id'] as num).toInt(),
        famille: '${j['famille'] ?? ''}',
        categorie: j['categorie'] as String?,
        // le serveur écrit « VF », « VOSTFR » : minuscules ici, pour comparer sans surprise avec les filtres
        langues: [for (final l in (j['langues'] as List? ?? const [])) '$l'.toLowerCase()],
        urlPoster: j['url_poster'] as String?,
        afficheSecours: adresseSecours(j['affiche_secours']),
        score: (j['score'] as num?)?.toInt() ?? 0,
        correspondance: j['correspondance'] as String?,
        parOeuvre: j['par_oeuvre'] == true,
        trouvePar: j['trouve_par'] as String?,
        nature: j['nature'] as String?,
      );

  VersionTrouvee avecLangues(List<String> l) => VersionTrouvee(
        cle: cle, idSite: idSite, site: site, urlFiche: urlFiche, titre: titre, titreOeuvre: titreOeuvre,
        idOeuvre: idOeuvre, famille: famille, categorie: categorie, langues: l, urlPoster: urlPoster, afficheSecours: afficheSecours, score: score,
        correspondance: correspondance, parOeuvre: parOeuvre, trouvePar: trouvePar, nature: nature);

  /// `affiche_secours` du serveur : une adresse complète, sinon rien
  static String? adresseSecours(Object? v) {
    final s = v is String ? v.trim() : '';
    return s.startsWith('http') ? s : null;
  }

  /// « VF », « VOSTFR », « VF · VOSTFR » ou « langue ? »
  String get libelleLangues => langues.isEmpty ? 'langue ?' : langues.map((l) => l.toUpperCase()).join(' · ');
}

/// Les versions d'une même œuvre, regroupées pour l'affichage (meilleur score en tête).
class GroupeOeuvre {
  final int idOeuvre;
  final String titreOeuvre;
  final String famille;
  final List<VersionTrouvee> versions;
  /// Année du catalogue, connue seulement après une recherche sur les sites.
  final int? annee;
  /// Absente des résultats de l'index, trouvée par la recherche sur les sites.
  final bool trouveeSurSites;
  GroupeOeuvre(this.idOeuvre, this.titreOeuvre, this.famille, this.versions, {this.annee, this.trouveeSurSites = false});

  GroupeOeuvre copier({List<VersionTrouvee>? versions, int? annee}) =>
      GroupeOeuvre(idOeuvre, titreOeuvre, famille, versions ?? this.versions,
          annee: annee ?? this.annee, trouveeSurSites: trouveeSurSites);

  int get meilleurScore => versions.map((v) => v.score).fold(0, (a, b) => a > b ? a : b);
  String? get nature => versions.map((v) => v.nature).whereType<String>().firstOrNull;

  /// Trouvée seulement en milieu ou fin de mot (ou mots manquants) : affichée après les autres.
  bool get partielle => versions.every((v) => v.correspondance == 'partielle');
}

/// Ce qui sera ajouté à la bibliothèque, montré AVANT l'écriture.
class ApercuAjout {
  final VersionTrouvee version;
  final String titre; // titre sous lequel l'œuvre entre dans l'appli (modifiable)
  final EnumerationFulltypeVideo typeComplet;
  final bool typeDeduit; // false : catégorie inconnue du serveur, à vérifier par l'utilisateur
  final String synopsis;
  final DateTime? dateParution;
  final int? dureeMinutes;
  final List<String> genres, pays, realisateurs;
  final String studio;
  final Map<int, int> episodesParSaison; // saison → nombre d'épisodes (numérotés 1..n)
  final String? urlPoster;
  final String? afficheSecours; // repli si `urlPoster` manque ou si son téléchargement est refusé
  final String? avertissement; // relecture impossible, saisons illisibles…
  final bool dejaPresent; // le titre existe déjà dans la bibliothèque

  ApercuAjout({
    required this.version,
    required this.titre,
    required this.typeComplet,
    required this.typeDeduit,
    required this.synopsis,
    required this.dateParution,
    required this.dureeMinutes,
    required this.genres,
    required this.pays,
    required this.realisateurs,
    required this.studio,
    required this.episodesParSaison,
    required this.urlPoster,
    this.afficheSecours,
    required this.avertissement,
    required this.dejaPresent,
  });

  bool get estSerie => typeComplet.name.startsWith('Serie_');
  int get nbEpisodes => episodesParSaison.values.fold(0, (a, b) => a + b);

  ApercuAjout copier({String? titre, EnumerationFulltypeVideo? typeComplet, bool? dejaPresent}) => ApercuAjout(
        version: version,
        titre: titre ?? this.titre,
        typeComplet: typeComplet ?? this.typeComplet,
        typeDeduit: typeComplet != null ? true : typeDeduit,
        synopsis: synopsis,
        dateParution: dateParution,
        dureeMinutes: dureeMinutes,
        genres: genres,
        pays: pays,
        realisateurs: realisateurs,
        studio: studio,
        episodesParSaison: episodesParSaison,
        urlPoster: urlPoster,
        afficheSecours: afficheSecours,
        avertissement: avertissement,
        dejaPresent: dejaPresent ?? this.dejaPresent,
      );
}

/// Ce que la bibliothèque contient déjà, pour classer les résultats (chargé une fois, rafraîchi après un ajout).
class EtatBibliotheque {
  final Set<int> oeuvres; // Oeuvres_Liens.Id_Oeuvre
  final Set<String> cles; // Oeuvres_Liens.Cle_Fiche : la version suivie
  final Set<String> titres; // Videos.Titre : secours pour les titres pas encore reliés
  const EtatBibliotheque({this.oeuvres = const {}, this.cles = const {}, this.titres = const {}});
}

/// Famille d'une œuvre sans famille côté serveur : l'appli la range déjà en
/// prises de vue réelles à l'ajout (Serie_Serie, Film_Film), le filtre suit.
const String familleLiveAction = 'Live action';

/// Famille telle que l'affichent et la filtrent l'écran d'ajout.
String familleAffichee(String famille) => famille.isEmpty ? familleLiveAction : famille;

/// Ligne affichée sous le titre : « Film d'animation » plutôt que « Live action » quand le serveur connaît le
/// format ; « Anime · Film » pour une œuvre qui a les deux. Le FILTRE, lui, reste sur familleAffichee.
String libelleFamille(String famille, String? nature) {
  if (nature == null || nature.isEmpty) return familleAffichee(famille);
  return famille.isEmpty ? nature : '$famille · $nature';
}

/// Filtres de l'écran d'ajout. Ensemble vide = pas de filtre ; plusieurs
/// valeurs d'un même filtre = OU, filtres différents = ET.
/// Une langue ou une catégorie INCONNUE n'est jamais exclue : un filtre ne
/// cache pas ce qu'il ne sait pas classer (la catégorie Film/Série n'est
/// souvent connue qu'après lecture de la fiche).
class FiltresAjout {
  final Set<String> langues; // vf, vostfr
  final Set<String> familles; // Anime, Drama, Live action
  final Set<String> categories; // Serie, Film
  const FiltresAjout({this.langues = const {}, this.familles = const {}, this.categories = const {}});

  bool get actifs => langues.isNotEmpty || familles.isNotEmpty || categories.isNotEmpty;

  static Set<String> _bascule(Set<String> s, String x) => s.contains(x) ? ({...s}..remove(x)) : {...s, x};

  FiltresAjout basculerLangue(String l) =>
      FiltresAjout(langues: _bascule(langues, l), familles: familles, categories: categories);
  FiltresAjout basculerFamille(String f) =>
      FiltresAjout(langues: langues, familles: _bascule(familles, f), categories: categories);
  FiltresAjout basculerCategorie(String c) =>
      FiltresAjout(langues: langues, familles: familles, categories: _bascule(categories, c));
}
