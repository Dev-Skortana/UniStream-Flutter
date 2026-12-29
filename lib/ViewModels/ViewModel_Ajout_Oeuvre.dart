import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:gathering_datas_videos_from_web/gathering_datas_videos_from_web.dart';
import 'package:unistream/Helpers/Manager_Of_Location_Folder_File_Of_App.dart';
import 'package:unistream/Models/Ajout_Oeuvre.dart';
import 'package:unistream/Services/Databases/Ajout_Oeuvre_Manager.dart';
import 'package:unistream/Services/Databases/Oeuvre_Lien_Manager.dart';
import 'package:unistream/Services/Features/Ajout_Oeuvre/Convertisseur_Ajout.dart';
import 'package:unistream/Services/Features/Download_Picture/Chaine_Affiches.dart';
import 'package:unistream/Services/Features/Download_Picture/Picture_Downloader.dart';
import 'package:unistream/Services/Features/Recherche/Presentation_Recherche.dart';
import 'package:unistream/Services/Features/Recherche/Regle_Saisie.dart';
import 'package:unistream/Services/Features/Recherche/Source_Recherche.dart';
import 'package:unistream/Services/Features/Synchronisation/Api_Unistream.dart';
import 'package:unistream/ViewModels/ViewModel_Recherche_Sites.dart';

/// ViewModel de l'écran « Ajouter » : rechercher → choisir une version → vérifier → ajouter.
///
/// Deux SOURCES, une seule liste : les groupes de l'index ([groupes]) et la recherche sur les sites ([sites]).
/// La liste affichée en est DÉRIVÉE (getter [resultats]), jamais stockée : une fiche qui arrive, un filtre ou un
/// ajout ne demandent aucune mise à jour à la main.
///
/// Frappe et validation (règle du 15/12) : taper cherche dans l'index seulement ; VALIDER ([valider]) cherche
/// aussi sur les sites si l'index est pauvre. Tant qu'une recherche sur les sites est affichée, taper ne change
/// plus rien à l'écran : c'est la validation suivante qui décide.
class ViewmodelAjoutOeuvre {
  final ApiUnistream _api;
  final AjoutOeuvreManager _bibliotheque;
  final OeuvreLienManager _liens;

  /// La recherche sur les sites (progression, fiches trouvées, « Réessayer »).
  final ViewmodelRechercheSites sites;

  final ValueNotifier<bool> occupe = ValueNotifier(false); // lecture de fiche / ajout : bloque les actions
  final ValueNotifier<bool> chercheEnCours = ValueNotifier(false); // recherche : ne bloque PAS la saisie
  final ValueNotifier<String?> etape = ValueNotifier(null);
  final ValueNotifier<String?> erreur = ValueNotifier(null);
  final ValueNotifier<String?> message = ValueNotifier(null); // résultat d'une action, affiché une fois
  final ValueNotifier<String?> intitule = ValueNotifier(null); // « Nouveautés… » ou « Résultats pour … »
  final ValueNotifier<List<GroupeOeuvre>> groupes = ValueNotifier(const []);
  final ValueNotifier<EtatBibliotheque> bibliotheque = ValueNotifier(const EtatBibliotheque());
  final ValueNotifier<FiltresAjout> filtres = ValueNotifier(const FiltresAjout());
  final ValueNotifier<ApercuAjout?> apercu = ValueNotifier(null);
  /// Le titre de l'aperçu est dans la bibliothèque mais relié à aucune œuvre du serveur :
  /// on peut le relier à cette fiche au lieu de l'ajouter (doublon de titre refusé).
  final ValueNotifier<bool> peutRelier = ValueNotifier(false);

  /// clé de fiche → langues apprises en lisant la fiche : affichées dans la liste au retour de l'aperçu.
  final ValueNotifier<Map<String, List<String>>> languesApprises = ValueNotifier(const {});

  Timer? _attente;
  int _requete = 0; // numéro de la dernière requête lancée : une réponse plus ancienne est ignorée
  List<GroupeOeuvre>? _nouveautes;

  static const delaiSaisie = Duration(milliseconds: 300);

  ViewmodelAjoutOeuvre._create(this._api, this._bibliotheque, this._liens, this.sites);

  /// Sans base ni nouveautés : la recherche seule, avec un serveur et une source simulés.
  @visibleForTesting
  ViewmodelAjoutOeuvre.pourLesTests(ApiUnistream api, ViewmodelRechercheSites sites)
      : this._create(api, AjoutOeuvreManager(), OeuvreLienManager(), sites);

  static Future<ViewmodelAjoutOeuvre> create() async {
    final vm = ViewmodelAjoutOeuvre._create(ApiUnistream(), AjoutOeuvreManager(), OeuvreLienManager(), ViewmodelRechercheSites());
    vm.bibliotheque.value = await vm._bibliotheque.etatBibliotheque();
    unawaited(vm._afficherNouveautes()); // l'écran s'ouvre sans attendre le réseau
    return vm;
  }

  bool get apiConfiguree => ApiUnistreamConfig.configuree;

  static const typesProposes = EnumerationFulltypeVideo.values;

  /// La liste affichée : œuvres trouvées sur les sites, puis index, filtres appliqués.
  List<GroupeOeuvre> get resultats {
    final tous = PresentationRecherche.fusionner(groupes.value, sites.etat.value);
    final apprises = languesApprises.value;
    return ConvertisseurAjout.filtrer([
      for (final g in tous)
        g.copier(versions: [
          for (final v in g.versions) apprises.containsKey(v.cle) ? v.avecLangues(apprises[v.cle]!) : v
        ])
    ], filtres.value);
  }

  /// Meilleur score de l'index pour la saisie affichée ; null : aucun résultat.
  int? get meilleurScoreIndex {
    final s = groupes.value.map((g) => g.meilleurScore);
    return s.isEmpty ? null : s.reduce((a, b) => a > b ? a : b);
  }

  /// Saisie dont les résultats de l'index sont affichés ; null : nouveautés.
  final ValueNotifier<String?> saisieIndex = ValueNotifier(null);

  /// « Pas ce que tu cherches ? Chercher sur les sites » : quand l'index a répondu et qu'aucune recherche sur
  /// les sites n'est affichée.
  bool get proposerSites =>
      DisponibiliteRecherche.disponible.value &&
      saisieIndex.value != null &&
      sites.saisieValidee.value == null &&
      !chercheEnCours.value &&
      erreur.value == null;

  bool dansBibliotheque(GroupeOeuvre g) => ConvertisseurAjout.dansBibliotheque(g, bibliotheque.value);
  bool possedee(VersionTrouvee v) => ConvertisseurAjout.possedee(v, bibliotheque.value);
  String? titreTrouve(GroupeOeuvre g) => ConvertisseurAjout.titreTrouve(g);
  String libelleVersion(VersionTrouvee v, GroupeOeuvre g) => ConvertisseurAjout.libelleVersion(v, g.versions);

  void basculerLangue(String l) => filtres.value = filtres.value.basculerLangue(l);
  void basculerFamille(String f) => filtres.value = filtres.value.basculerFamille(f);
  void basculerCategorie(String c) => filtres.value = filtres.value.basculerCategorie(c);
  void effacerFiltres() => filtres.value = const FiltresAjout();

  // ─── Recherche ────────────────────────────────────────────────────────
  /// À chaque frappe : la recherche part 300 ms après la dernière touche (pas un appel par lettre).
  void saisir(String texte) {
    _attente?.cancel();
    final q = texte.trim();
    if (q.isEmpty) {
      sites.effacer();
      _requete++; // annule une recherche en vol
      chercheEnCours.value = false;
      unawaited(_afficherNouveautes());
    } else if (sites.saisieValidee.value == null && q.length >= 2) {
      _attente = Timer(delaiSaisie, () => rechercher(q));
    }
  }

  /// À la validation (touche Entrée, « Valider pour chercher … ») : l'index d'abord, puis les sites si l'index
  /// est pauvre et que le serveur sait faire. Même saisie revalidée : rien ne repart, aucun quota consommé.
  Future<void> valider(String texte) async {
    _attente?.cancel();
    final q = texte.trim();
    if (q.isEmpty) return saisir('');
    final affichee = sites.saisieValidee.value;
    if (affichee != null) {
      if (RegleSaisie.decider(saisieValidee: affichee, saisie: q) == DecisionSaisie.garder) {
        await sites.chercher(q); // ne relance que si l'utilisateur l'avait annulée
        return;
      }
      sites.effacer();
    }
    if (!await rechercher(q)) return;
    if (DisponibiliteRecherche.disponible.value && RegleSaisie.chercherSurSites(meilleurScoreIndex)) {
      await sites.chercher(q);
    }
  }

  /// Le lien « Chercher sur les sites » : sur la saisie dont les résultats sont affichés.
  Future<void> chercherSurLesSites() async {
    final q = saisieIndex.value;
    if (q != null) await sites.chercher(q);
  }

  /// Recherche dans l'index. Rend true si ses résultats sont affichés (false : erreur, ou requête dépassée).
  Future<bool> rechercher(String texte) async {
    _attente?.cancel();
    final q = texte.trim();
    if (q.length < 2) return false;
    return _charger(q, () async {
      final r = await _api.rechercher(q);
      // le serveur coupe au-delà de 200 versions : ce sont les correspondances les plus faibles qui manquent
      final coupe = r.total > r.resultats.length;
      return (
        ConvertisseurAjout.regrouper(_versions(r.resultats)),
        'Résultats pour « $q »${coupe ? ' — ${r.resultats.length} meilleurs sur ${r.total} : précise ta recherche' : ''}'
      );
    });
  }

  Future<void> _afficherNouveautes() async {
    if (_nouveautes != null) {
      _requete++;
      saisieIndex.value = null;
      intitule.value = 'Nouveautés des 7 derniers jours';
      groupes.value = _nouveautes!;
      return;
    }
    await _charger(null, () async {
      _nouveautes = ConvertisseurAjout.regrouper(_versions(await _api.nouveautes()), trier: false);
      return (_nouveautes!, 'Nouveautés des 7 derniers jours');
    });
  }

  List<VersionTrouvee> _versions(List<dynamic> r) =>
      [for (final x in r) VersionTrouvee.depuisJson((x as Map).cast<String, dynamic>())];

  /// Réponses hors d'ordre : « nar » peut revenir APRÈS « naruto ». Seule la dernière requête lancée s'affiche.
  /// La requête rend (groupes, intitulé) ensemble : rien n'est partagé entre deux requêtes en vol.
  Future<bool> _charger(String? saisie, Future<(List<GroupeOeuvre>, String)> Function() requete) async {
    final numero = ++_requete;
    chercheEnCours.value = true;
    erreur.value = null;
    try {
      final (r, libelle) = await requete();
      if (numero != _requete) return false;
      apercu.value = null;
      intitule.value = libelle;
      groupes.value = r;
      saisieIndex.value = saisie;
      return true;
    } on ApiUnistreamException catch (e) {
      if (numero == _requete) erreur.value = e.message;
    } catch (e) {
      if (numero == _requete) erreur.value = 'Erreur inattendue : $e';
    } finally {
      if (numero == _requete) chercheEnCours.value = false;
    }
    return false;
  }

  // ─── Choix, aperçu, ajout ─────────────────────────────────────────────
  Future<void> _executer(String libelle, Future<void> Function() action) async {
    occupe.value = true;
    erreur.value = null;
    etape.value = libelle;
    try {
      await action();
    } on ApiUnistreamException catch (e) {
      erreur.value = e.message;
    } catch (e) {
      erreur.value = 'Erreur inattendue : $e';
    } finally {
      occupe.value = false;
      etape.value = null;
    }
  }

  /// Lit les détails de la version choisie (cache du serveur, sinon le site : quelques secondes).
  Future<void> choisir(VersionTrouvee v) async {
    await _executer('Lecture de la fiche ${v.site} (${v.libelleLangues})…', () async {
      // langue inconnue : relecture forcée (age 0). Le cache du serveur peut dater d'avant la lecture de la langue.
      final details = await _api.details(v.urlFiche, idSite: v.idSite, ageMaxH: v.langues.isEmpty ? 0 : 168);
      final a = ConvertisseurAjout.apercu(v, details, dejaPresent: await _bibliotheque.titreExiste(v.titre));
      peutRelier.value = a.dejaPresent && await _liens.lienServeur(a.titre) == null;
      apercu.value = a;
      // la langue apprise s'affiche aussi dans la liste, au retour
      if (a.version.langues.isNotEmpty && v.langues.isEmpty) {
        languesApprises.value = {...languesApprises.value, v.cle: a.version.langues};
      }
    });
  }

  void fermerApercu() {
    apercu.value = null;
    peutRelier.value = false;
  }

  void changerType(EnumerationFulltypeVideo type) {
    final a = apercu.value;
    if (a != null) apercu.value = a.copier(typeComplet: type);
  }

  Future<void> changerTitre(String titre) async {
    final a = apercu.value;
    final t = titre.trim();
    if (a == null || t.isEmpty || t == a.titre) return;
    final present = await _bibliotheque.titreExiste(t);
    peutRelier.value = present && await _liens.lienServeur(t) == null;
    apercu.value = a.copier(titre: t, dejaPresent: present);
  }

  /// Relie le titre existant de la bibliothèque à l'œuvre et à la fiche de l'aperçu, sans rien écrire
  /// d'autre : la lecture passe alors par le serveur, la synchronisation suivra cette version-là.
  Future<void> relier() async {
    final a = apercu.value;
    if (a == null || !peutRelier.value) return;
    await _executer('Liaison de « ${a.titre} »…', () async {
      await _liens.lierManuellement(titre: a.titre, idOeuvre: a.version.idOeuvre, cleFiche: a.version.cle);
      debugPrint('[Ajout] « ${a.titre} » relié à l\'œuvre ${a.version.idOeuvre} (${a.version.cle})');
      bibliotheque.value = await _bibliotheque.etatBibliotheque();
      peutRelier.value = false;
      apercu.value = null;
      message.value = '« ${a.titre} » est maintenant relié au serveur (${a.version.site})';
    });
  }

  Future<void> ajouter() async {
    final a = apercu.value;
    if (a == null) return;
    await _executer('Ajout de « ${a.titre} »…', () async {
      // contrôle refait juste avant l'écriture : les insertions sont « insert or ignore », un doublon passerait
      // sans erreur et mélangerait deux œuvres sous le même titre
      if (await _bibliotheque.titreExiste(a.titre)) {
        apercu.value = a.copier(dejaPresent: true);
        erreur.value = '« ${a.titre} » est déjà dans la bibliothèque : change le titre pour l\'ajouter à part.';
        return;
      }
      etape.value = 'Téléchargement de l\'affiche…';
      final dossier = await ManagerOfLocationFolderFileOfApp.getFolderApp();
      // même repli que l'écran Enregistrements ; la synchronisation proposera l'affiche plus tard
      var lienAffiche = '${dossier.path}/video posters/visuals-NotFound-unsplash.jpg';
      var afficheOk = false;
      // chaîne de repli (contrat du 22/12) : l'affiche du site avec le Referer de la fiche, puis l'affiche
      // de secours, sans Referer (chaîne vide : `null` enverrait l'origine de l'image) ; sans quoi l'œuvre
      // entrerait pour toujours sans affiche
      for (final (url, referer) in [(a.urlPoster, a.version.urlFiche), (a.afficheSecours, '')]) {
        if (url == null) continue;
        final d = PictureDownloader(folder_app: dossier);
        if (await d.saveImage(url_poster: url, referer: referer)) {
          lienAffiche = d.filePath.path;
          afficheOk = true;
          if (url != a.urlPoster) {
            debugPrint('[Affiche] ajout de « ${a.titre} » : affiche de secours (${ChaineAffiches.hote(url)})');
          }
          break;
        }
        debugPrint('[Affiche] ajout de « ${a.titre} » : téléchargement refusé ($url)');
      }
      etape.value = 'Écriture dans la bibliothèque…';
      final refus = await _bibliotheque.enregistrer(ConvertisseurAjout.versRegisterData(a, lienAffiche: lienAffiche));
      if (refus.isNotEmpty) {
        erreur.value = 'Ajout incomplet, refusé par : ${refus.toSet().join(', ')}';
        return;
      }
      // relié tout de suite : la synchronisation suivra cette version-là
      await _liens.lierManuellement(titre: a.titre, idOeuvre: a.version.idOeuvre, cleFiche: a.version.cle);
      bibliotheque.value = await _bibliotheque.etatBibliotheque(); // l'œuvre reçoit son étiquette « dans ta bibliothèque »
      apercu.value = null;
      message.value = '« ${a.titre} » ajouté'
          '${a.estSerie ? ' (${a.episodesParSaison.length} saison(s), ${a.nbEpisodes} épisode(s))' : ''}'
          '${afficheOk ? '' : ' — affiche non téléchargée'}';
    });
  }

  void dispose() {
    _attente?.cancel();
    _requete++; // une réponse encore en vol ne doit plus toucher un ViewModel fermé
    sites.dispose(); // ferme la connexion : le serveur ne lance plus de requête vers les sites
    for (final n in [
      occupe, chercheEnCours, etape, erreur, message, intitule, groupes, bibliotheque, filtres, apercu, peutRelier,
      languesApprises, saisieIndex,
    ]) {
      n.dispose();
    }
  }
}
