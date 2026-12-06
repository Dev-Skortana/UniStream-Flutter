import 'package:flutter/foundation.dart';
import 'package:unistream/Services/Databases/Historique_Manager.dart';
import 'package:unistream/Services/Databases/Oeuvre_Lien_Manager.dart';
import 'package:unistream/Services/Features/Bibliotheque/Filtre_Bibliotheque.dart';
import 'package:unistream/Services/Features/Historique/Suivi_Visionnage.dart';
import 'package:unistream/Services/Features/Lecture/Navigation_Lecture.dart';
import 'package:unistream/Services/Features/Lecture/Preparation_Lecture.dart';
import 'package:unistream/Services/Features/Link_Watch_Video/Result_Link_Watch_Of_Video.dart';
import 'package:unistream/Services/Features/Plateforme/Capacites_Plateforme.dart';
import 'package:unistream/Services/Features/Synchronisation/Api_Unistream.dart';

enum EtatRecherche { enCours, resultats, aucun }

enum OngletLecture { sources, episodes }

/// État de la feuille de lecture : épisode choisi, recherche des liens,
/// source choisie, historique (vus, dernière source).
class ViewmodelLecture {
  final OeuvreBibliotheque oeuvre;

  /// Saison → épisodes (vide pour un film).
  final Map<int, List<int>> episodesParSaison;

  /// (saison, épisode) choisi ; null pour un film.
  final ValueNotifier<(int, int)?> episode;
  final ValueNotifier<EtatRecherche> etat = ValueNotifier(EtatRecherche.enCours);
  final ValueNotifier<String?> erreur = ValueNotifier(null);
  final ValueNotifier<List<SourceLecture>> sources = ValueNotifier(const []);
  final ValueNotifier<int> choisie = ValueNotifier(0);
  final ValueNotifier<OngletLecture> onglet = ValueNotifier(OngletLecture.sources);
  final ValueNotifier<SuiviOeuvre?> suivi = ValueNotifier(null);

  /// Qui a trouvé les sources (serveur ou téléphone), et les sites du
  /// serveur sans lien (« VoirDrama injoignable »).
  final ValueNotifier<ProvenanceSources?> provenance = ValueNotifier(null);
  final ValueNotifier<List<SiteSansLien>> sansLien = ValueNotifier(const []);

  /// Le serveur a répondu à /sante lors de cette ouverture : null = pas encore
  /// essayé. Hors de la maison, on ne le réinterroge pas à chaque épisode.
  bool? _serveurJoignable;

  /// Délai pour savoir si le serveur est là : court, pour que le secours du
  /// téléphone démarre vite hors du réseau local.
  static const delaiSante = Duration(seconds: 3);

  /// Pourquoi le serveur n'a pas fourni de source (dernière recherche) :
  /// affiché tel quel là où la recherche sur l'appareil n'existe pas (PC).
  String? _raisonServeur;

  /// Site utilisé la dernière fois pour cette œuvre (historique).
  String? derniereSource;

  /// Numéro de la recherche en cours : une réponse qui arrive après un
  /// changement d'épisode ou une annulation porte un ancien numéro et
  /// est ignorée (le package ne sait pas interrompre une collecte).
  int _generation = 0;

  /// La feuille a été fermée : plus aucune écriture dans les notifiers
  /// (une réponse tardive lèverait « used after being disposed »).
  bool _ferme = false;

  ViewmodelLecture(
      {required this.oeuvre,
      required this.episodesParSaison,
      (int, int)? episodeInitial})
      : episode = ValueNotifier(episodeInitial);

  bool get estSerie => oeuvre.format == FormatOeuvre.serie;

  int get nombreEpisodes =>
      episodesParSaison.values.fold(0, (n, eps) => n + eps.length);

  (int, int)? get precedent => _voisin(-1);
  (int, int)? get suivant => _voisin(1);

  (int, int)? _voisin(int sens) {
    final e = episode.value;
    return e == null ? null : NavigationLecture.voisin(episodesParSaison, e, sens);
  }

  /// Épisodes avant celui choisi (pour « vus jusqu'à … »).
  List<(int, int)> get episodesAvant {
    final e = episode.value;
    return e == null ? const [] : NavigationLecture.avant(episodesParSaison, e);
  }

  bool estVu((int, int) ep) => suivi.value?.vus.contains(ep) ?? false;

  /// Tuile de la dernière source utilisée (-1 : aucune). Calculée une fois
  /// par recherche : une seule tuile porte « Dernière utilisée ».
  int indexDerniere = -1;

  bool estDerniereSource(int index) => index == indexDerniere;

  void _afficherSources(List<SourceLecture> trouvees) {
    indexDerniere = NavigationLecture.indexDerniere(trouvees, derniereSource);
    sources.value = trouvees;
    choisie.value = indexDerniere < 0 ? 0 : indexDerniere;
  }

  Future<void> demarrer() async {
    try {
      derniereSource = await HistoriqueManager().derniereSource(oeuvre.titre);
    } catch (e) {
      debugPrint("[Lecture] dernière source illisible : $e");
    }
    await _lireSuivi();
    if (!_ferme) await chercher();
  }

  /// Le serveur d'abord (œuvre reliée par la Synchronisation, serveur
  /// joignable), sinon la recherche du téléphone. Rien ne casse sans le Pi.
  /// Sur PC, pas de recherche sur l'appareil : le serveur seul, et la raison
  /// s'il n'a rien donné.
  Future<void> chercher() async {
    final generation = ++_generation;
    etat.value = EtatRecherche.enCours;
    erreur.value = null;
    sources.value = const [];
    indexDerniere = -1;
    sansLien.value = const [];
    provenance.value = null;
    final e = episode.value;
    if (await _chercherSurLeServeur(generation, e)) return;
    if (generation != _generation) return;
    if (!CapacitesPlateforme.rechercheAppareil) {
      debugPrint("[Lecture] pas de recherche sur cet appareil : ${_raisonServeur ?? '?'}");
      erreur.value = "Sur cet appareil, les liens viennent uniquement du serveur : "
          "${_raisonServeur ?? 'aucune source trouvée'}.";
      etat.value = EtatRecherche.aucun;
      return;
    }
    try {
      final resultats = await ResultLinkWatchOfVideo().getManyResultLinkWatchOfVideo({
        "titre_video": oeuvre.titre,
        if (estSerie && e != null) "saison": '${e.$1}',
        if (estSerie && e != null) "episode": '${e.$2}',
      });
      if (generation != _generation) return;
      final trouvees = NavigationLecture.sources(resultats);
      _afficherSources(trouvees);
      provenance.value = ProvenanceSources.telephone;
      etat.value = trouvees.isEmpty ? EtatRecherche.aucun : EtatRecherche.resultats;
    } catch (err) {
      if (generation != _generation) return;
      debugPrint("[Lecture] recherche des liens impossible : $err");
      erreur.value = "La recherche a échoué : $err";
      etat.value = EtatRecherche.aucun;
    }
  }

  /// true si le serveur a fourni au moins une source (la recherche s'arrête là).
  Future<bool> _chercherSurLeServeur(int generation, (int, int)? e) async {
    _raisonServeur = null;
    if (!ApiUnistreamConfig.configuree) {
      _raisonServeur = "serveur non configuré (config.json)";
      debugPrint("[Lecture] serveur non configuré : recherche sur le téléphone");
      return false;
    }
    if (_serveurJoignable == false) {
      _raisonServeur = "serveur injoignable";
      debugPrint("[Lecture] serveur injoignable (déjà constaté) : recherche sur le téléphone");
      return false;
    }
    try {
      final lien = await OeuvreLienManager().lienServeur(oeuvre.titre);
      if (lien == null) {
        _raisonServeur = "« ${oeuvre.titre} » n'est pas relié au serveur (écran Synchronisation)";
        debugPrint("[Lecture] « ${oeuvre.titre} » non relié au serveur : recherche sur le téléphone");
        return false;
      }
      final api = ApiUnistream();
      _serveurJoignable ??= await api.sante(delai: delaiSante);
      if (_serveurJoignable != true || generation != _generation) {
        _raisonServeur = "serveur injoignable";
        if (_serveurJoignable != true) {
          debugPrint("[Lecture] serveur injoignable : recherche sur le téléphone");
        }
        return false;
      }
      final reponse = await api.liens(lien.idOeuvre,
          saison: estSerie && e != null ? e.$1 : 0,
          episode: estSerie && e != null ? e.$2 : 0,
          cleReference: lien.cleFiche);
      if (generation != _generation) return true; // réponse périmée : ignorée
      final (trouvees, sites) = NavigationLecture.depuisServeur(reponse);
      if (trouvees.isEmpty) {
        // L'index ne connaît pas l'épisode sur ses sites : le téléphone essaie
        // les siens (ils ne sont pas tous indexés).
        _raisonServeur = sites.isEmpty
            ? "aucun site du serveur n'a cet épisode"
            : "aucun lien (${sites.map((s) => s.libelle).join(', ')})";
        debugPrint("[Lecture] serveur : aucune source (${sites.map((s) => s.libelle).join(', ')})");
        return false;
      }
      _afficherSources(trouvees);
      sansLien.value = sites;
      provenance.value = ProvenanceSources.serveur;
      etat.value = EtatRecherche.resultats;
      return true;
    } on ApiUnistreamException catch (err) {
      _raisonServeur = "serveur indisponible ($err)";
      debugPrint("[Lecture] serveur indisponible, recherche sur le téléphone : $err");
      return false;
    } catch (err) {
      _raisonServeur = "réponse du serveur inexploitable";
      debugPrint("[Lecture] réponse du serveur inexploitable : $err");
      return false;
    }
  }

  (int, int)? _precharge;

  /// Demande au serveur, en arrière-plan, les liens de l'épisode suivant :
  /// son cache (72 h) est prêt quand « À suivre » ou › est touché. Par le
  /// serveur seulement (la recherche du téléphone, lourde, n'est pas lancée
  /// d'avance), et une fois par épisode.
  Future<void> prechargerSuivant() async {
    final s = suivant;
    if (s == null || !estSerie || !ApiUnistreamConfig.configuree) return;
    if (_serveurJoignable != true || _precharge == s) return;
    _precharge = s;
    try {
      final lien = await OeuvreLienManager().lienServeur(oeuvre.titre);
      if (lien == null) return;
      await ApiUnistream().liens(lien.idOeuvre,
          saison: s.$1, episode: s.$2, cleReference: lien.cleFiche);
      debugPrint("[Lecture] épisode suivant préchargé : S${s.$1}·É${s.$2}");
    } catch (e) {
      debugPrint("[Lecture] préchargement impossible : $e");
    }
  }

  /// Ignore la recherche en cours (la feuille se ferme).
  void annuler() => _generation++;

  void choisirSource(int index) => choisie.value = index;

  void choisirOnglet(OngletLecture o) => onglet.value = o;

  /// Change d'épisode, revient sur les sources et relance la recherche.
  void choisirEpisode((int, int) nouvel) {
    if (nouvel == episode.value && etat.value != EtatRecherche.aucun) {
      onglet.value = OngletLecture.sources;
      return;
    }
    episode.value = nouvel;
    onglet.value = OngletLecture.sources;
    chercher();
  }

  /// Passe à [nouvel] épisode et attend la fin de la recherche (écran de
  /// lecture : ‹ › enchaîne sans repasser par la feuille).
  Future<void> allerA((int, int) nouvel) async {
    episode.value = nouvel;
    onglet.value = OngletLecture.sources;
    await chercher();
  }

  /// Prépare la lecture sur la source [index] et l'enregistre dans
  /// l'historique avec son site. Renvoie le lien et la requête d'épisode
  /// attendus par l'écran de lecture.
  Future<(String lien, String requete)> preparer(int index) async {
    final source = sources.value[index];
    final e = episode.value;
    // Source du serveur : la requête est fournie (aucun appel au package,
    // donc aucune dépendance au domaine du site). Sinon : comme avant.
    final requete = source.requete ??
        await PreparationLecture.requeteEpisode(
            lien: source.lien, estSerie: estSerie, episode: e?.$2 ?? 0);
    try {
      await HistoriqueManager().enregistrer(
        titre: oeuvre.titre,
        saison: e?.$1 ?? 0,
        episode: e?.$2 ?? 0,
        episodesConnus: nombreEpisodes,
        site: source.site,
      );
      derniereSource = source.site;
      indexDerniere = index;
      await _lireSuivi();
    } catch (err) {
      // L'historique ne doit jamais empêcher de regarder.
      debugPrint("[Lecture] historique non enregistré : $err");
    }
    return (source.lien, requete);
  }

  /// Appui long sur un épisode : vu ↔ non vu.
  Future<void> basculerVu((int, int) ep) async {
    try {
      if (estVu(ep)) {
        await HistoriqueManager()
            .retirer(titre: oeuvre.titre, saison: ep.$1, episode: ep.$2);
      } else {
        await HistoriqueManager().marquerVus(
            titre: oeuvre.titre, episodes: [ep], episodesConnus: nombreEpisodes);
      }
      await _lireSuivi();
    } catch (err) {
      debugPrint("[Lecture] marquage impossible : $err");
    }
  }

  /// Marque vus tous les épisodes avant celui choisi.
  Future<void> marquerVusJusquIci() async {
    try {
      await HistoriqueManager().marquerVus(
          titre: oeuvre.titre, episodes: episodesAvant, episodesConnus: nombreEpisodes);
      await _lireSuivi();
    } catch (err) {
      debugPrint("[Lecture] marquage impossible : $err");
    }
  }

  Future<void> _lireSuivi() async {
    try {
      final entrees = await HistoriqueManager().lire(titre: oeuvre.titre);
      if (_ferme) return;
      suivi.value = SuiviVisionnage.calculer(
          entrees, {oeuvre.titre: episodesParSaison})[oeuvre.titre];
    } catch (err) {
      debugPrint("[Lecture] historique illisible : $err");
    }
  }

  void dispose() {
    _ferme = true;
    _generation++;
    episode.dispose();
    etat.dispose();
    erreur.dispose();
    sources.dispose();
    choisie.dispose();
    onglet.dispose();
    suivi.dispose();
    provenance.dispose();
    sansLien.dispose();
  }
}
