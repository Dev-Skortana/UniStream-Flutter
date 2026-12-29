import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show defaultTargetPlatform, TargetPlatform;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:unistream/Services/Features/Lecture/Filtre_Pub.dart';
import 'package:unistream/Services/Features/Lecture/Lecteurs_Retenus.dart';
import 'package:unistream/Services/Features/Lecture/Mode_Cinema.dart';
import 'package:unistream/Services/Features/Lecture/Navigation_Lecture.dart';
import 'package:unistream/Services/Features/Lecture/Raccourcis_Lecture.dart';
import 'package:unistream/Services/Features/Plateforme/Capacites_Plateforme.dart';
import 'package:unistream/Services/Features/Plateforme/Navigateur_Externe.dart';
import 'package:unistream/Views/Helpers/Theme.dart';
import 'package:unistream/Views/Templates/Tuile_Source.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:window_manager/window_manager.dart';

class ViewWatchvideo extends StatefulWidget {
  final String UrlSiteVideo;
  final String RequestEpisode;
  final String episode_into_caracteres;

  /// Même page sur d'autres domaines du site, essayés si [UrlSiteVideo] ne
  /// répond pas (domaine mort ou injoignable depuis le téléphone).
  final List<String> liensSecours;

  /// Œuvre, épisode, site et langue affichés dans la barre. null : la barre
  /// affiche le nom de domaine, comme avant.
  final EnTeteLecture? enTete;

  /// ‹ › : renvoie l'écran qui lit l'épisode voisin (-1 / +1) sur la même
  /// source, ou null (l'écran se ferme et la feuille de lecture prend le
  /// relais). null : pas de ‹ ›.
  final Future<Route<void>?> Function(int sens)? enchainer;
  final bool aPrecedent;
  final bool aSuivant;

  /// Sélecteurs du lecteur fournis par le serveur (mode cinéma) ; sinon
  /// l'heuristique.
  final SelecteursLecture selecteurs;

  /// « Autre source » sans quitter l'écran : les sources de l'épisode, celle
  /// en cours, et l'ouverture d'une autre (renvoie l'écran qui la lit).
  /// [ouvrirSource] null : « Autre source » ramène à la feuille de lecture.
  final List<SourceLecture> sources;
  final int sourceEnCours;
  final Future<Route<void>?> Function(int index)? ouvrirSource;

  const ViewWatchvideo(
      {super.key,
      required this.UrlSiteVideo,
      this.liensSecours = const [],
      this.RequestEpisode = "",
      this.episode_into_caracteres = "",
      this.enTete,
      this.enchainer,
      this.aPrecedent = false,
      this.aSuivant = false,
      this.selecteurs = SelecteursLecture.aucun,
      this.sources = const [],
      this.sourceEnCours = -1,
      this.ouvrirSource});

  @override
  State<ViewWatchvideo> createState() => _ViewWatchvideoState();
}

class _ViewWatchvideoState extends State<ViewWatchvideo> {
  late String nameSite;

  /// Domaine du site de lecture (« anime-sama.to », « vostfree.ws »…).
  /// Seule la page PRINCIPALE est limitée à ce domaine : les lecteurs vidéo
  /// sont dans des iframes hébergées ailleurs et restent autorisés.
  late String _domaineAutorise;

  /// Nom du site sans son extension (« juststreami » pour juststreami.boats).
  /// Ces sites changent souvent d'extension (.sbs → .boats → …) et redirigent
  /// vers la nouvelle : une redirection vers le même nom reste autorisée.
  late final String _nomDuSite;

  /// La page principale a fini de charger au moins une fois.
  bool _pageChargee = false;

  /// La navigation en cours de la page principale a échoué : le onLoadStop
  /// qui suit est celui de la page d'erreur de la WebView, pas du site.
  bool _echecNavigation = false;

  /// Dernière navigation de la page principale annulée par
  /// [_filtrerNavigation] (redirection pub). Sur Windows, l'annulation est
  /// suivie d'une erreur « connection was stopped » qui n'en est pas une.
  DateTime? _derniereAnnulation;

  /// Linux : dernière page du site chargée, où revenir après une redirection
  /// pub (le filtre de navigation ne peut pas l'empêcher, voir
  /// CapacitesPlateforme.cadreNavigationFiable).
  WebUri? _dernierePageSite;

  /// Domaines de secours pas encore essayés.
  late final List<String> _secoursRestants = [...widget.liensSecours];

  /// Erreurs réseau (le domaine ne répond pas) : un autre domaine peut marcher.
  /// Une IP 127.0.0.1 (CONNECTION_REFUSED) vient du DNS utilisé par le
  /// téléphone : le domaine y est filtré ou bloqué.
  static const List<String> _erreursReseau = [
    "ERR_CONNECTION_REFUSED",
    "ERR_NAME_NOT_RESOLVED",
    "ERR_ADDRESS_UNREACHABLE",
    "ERR_CONNECTION_TIMED_OUT",
    "ERR_CONNECTION_RESET",
    "ERR_CONNECTION_CLOSED",
  ];

  /// Problème à signaler (page bloquée, erreur réseau ou HTTP), avec un
  /// bouton « Ouvrir dans le navigateur ». null : rien à signaler.
  String? _probleme;

  /// Le bandeau affiché vient d'une erreur HTTP (et peut donc disparaître
  /// si la page se recharge d'elle-même).
  bool _problemeHttp = false;

  /// Erreur HTTP de la page principale pas encore affichée : les pages de
  /// vérification anti-robots répondent 503 puis rechargent la page une fois
  /// le contrôle passé. On n'affiche l'erreur que si rien ne repart en 5 s.
  Timer? _minuteurErreurHttp;
  static const Duration _delaiErreurHttp = Duration(seconds: 5);

  /// Nullable : la WebView peut être détruite avant d'avoir été créée,
  /// et on le remet à null dans dispose() pour bloquer tout appel tardif.
  InAppWebViewController? _webViewController;

  /// La sélection de l'épisode ne se fait qu'une fois : onLoadStop est
  /// rappelé à chaque navigation (y compris celle que provoque la sélection).
  bool _episodeSelectionne = false;

  /// Téléphone en paysage : la barre et les barres système s'effacent.
  bool _paysage = false;

  /// Le lecteur vidéo est en plein écran (bouton du lecteur) : forcé en
  /// paysage, et Retour en sort au lieu de quitter l'écran.
  bool _pleinEcran = false;

  /// PC : la fenêtre de l'appli est en plein écran. Partagé entre les écrans
  /// de lecture : ‹ › et « Autre source » remplacent l'écran sans quitter le
  /// plein écran.
  static bool _fenetrePleinEcran = false;

  /// Le plein écran de la fenêtre vient du bouton plein écran du lecteur
  /// (et non de F11) : il s'arrête avec lui.
  bool _fenetreParLecteur = false;

  /// Écrans de lecture ouverts : la fenêtre ne quitte le plein écran que
  /// quand le dernier se ferme.
  static int _ecransOuverts = 0;

  /// Recherche de l'épisode voisin (‹ ›) ou ouverture d'une autre source.
  bool _enchainement = false;
  String _texteAttente = "";

  /// Paysage : commandes de l'appli par-dessus le lecteur, masquées après
  /// 3 s ; un toucher les ramène.
  bool _commandes = true;
  Timer? _minuteurCommandes;

  /// Lecteur retenu pour ce site (clé normalisée), choisi d'office une fois
  /// par écran ; [_noteRetenu] le signale sous les puces.
  String? _retenu;
  bool _retenuApplique = false;
  String? _noteRetenu;

  /// Le lecteur retenu a été lu (mémoire de l'appareil) : avant, aucun choix
  /// d'office, sinon un lecteur « à éviter » remplacé passerait devant lui.
  bool _retenuLu = false;

  /// Site pour la mémoire des lecteurs : « JustStream », sinon le domaine.
  String get _siteMemoire => widget.enTete?.site ?? nameSite;

  /// Chargement de la page, de 0 à 1.
  double _progression = 0;

  /// Mode cinéma voulu (sinon : page complète).
  bool _cinema = true;

  /// Résultat de la recherche du lecteur ; null : recherche en cours.
  EtatCinema? _etatCinema;

  /// Aucun lecteur trouvé : la page s'affiche en entier, avec un message.
  bool _introuvable = false;

  /// Aide « Le lecteur ne démarre pas ? » dépliée.
  bool _aide = false;

  /// Filet de sécurité : si le script ne répond jamais (page bloquée, script
  /// refusé), on n'attend pas indéfiniment derrière un écran noir.
  Timer? _minuteurCinema;
  /// Attente du script avant d'afficher la page complète. Plus longue sur PC,
  /// où le lecteur apparaissait souvent après 10 à 15 s (mesuré avant le
  /// filtre de pub : à réduire si les traces [Cinéma] le permettent).
  static final Duration _delaiCinema =
      Duration(seconds: CapacitesPlateforme.bureau ? 20 : 8);

  /// La WebView garde son état quand la mise en page change (lecteur 16:9 en
  /// mode cinéma, page entière sinon) : pas de rechargement.
  final GlobalKey _cleWebView = GlobalKey();

  /// Régies publicitaires : liste et blocage par requête (Android, Windows).
  final FiltrePub _filtrePub = FiltrePub();

  /// Règles natives, compilées par WebKit (Linux, iOS, macOS).
  static final List<ContentBlocker>? _reglesPub =
      CapacitesPlateforme.filtrePub == ModeFiltrePub.natif
          ? FiltrePub.reglesNatives()
          : null;

  static final bool _parRequete =
      CapacitesPlateforme.filtrePub == ModeFiltrePub.parRequete;

  @override
  void initState() {
    super.initState();
    _ecransOuverts++;
    if (CapacitesPlateforme.bureau) HardwareKeyboard.instance.addHandler(_clavier);
    // TV : ↑ ↓ pendant que la page a le focus Android, signalés par MainActivity.
    if (CapacitesPlateforme.tv) _plateforme.setMethodCallHandler(_appelNatif);
    _definirSite(widget.UrlSiteVideo);
    _nomDuSite = _nom(nameSite);
    // Dit si le serveur a fourni des sélecteurs : une trace [Cinéma] restée
    // sur « heuristique » s'explique alors (champ absent, ou sélecteur périmé).
    final sel = widget.selecteurs;
    debugPrint(sel.vide
        ? "[Cinéma] $_nomDuSite : aucun sélecteur du serveur"
        : "[Cinéma] $_nomDuSite : sélecteurs du serveur ${sel.trace}");
    LecteursRetenus.lire(_siteMemoire).then((r) {
      _retenu = r;
      _retenuLu = true;
      _appliquerRetenu();
    });
  }

  void _definirSite(String lien) {
    nameSite = Uri.tryParse(lien)?.host ?? lien;
    final List<String> labels = nameSite.split(".");
    _domaineAutorise = labels.length >= 2
        ? labels.sublist(labels.length - 2).join(".")
        : nameSite;
  }

  /// La page principale n'a pas pu charger. Erreur réseau avant tout
  /// chargement et un domaine de secours reste : on l'essaie en silence.
  void _echecPagePrincipale(WebResourceError error) {
    final DateTime? annulation = _derniereAnnulation;
    if (annulation != null &&
        DateTime.now().difference(annulation) < const Duration(seconds: 3)) {
      // conséquence de notre propre blocage : la page en cours reste affichée
      _derniereAnnulation = null;
      debugPrint("[Lecture] arrêt après une redirection bloquée : ignoré (${error.description})");
      return;
    }
    _echecNavigation = true;
    if (!mounted) return;
    final String detail = error.description;
    final bool reseau = _erreursReseau.any(detail.contains);
    final InAppWebViewController? controller = _webViewController;
    if (reseau && !_pageChargee && _secoursRestants.isNotEmpty && controller != null) {
      final String suivant = _secoursRestants.removeAt(0);
      debugPrint("[Lecture] $nameSite ne répond pas ($detail) : essai de $suivant");
      setState(() => _definirSite(suivant));
      controller.loadUrl(urlRequest: URLRequest(url: WebUri(suivant)));
      return;
    }
    _signaler(reseau
        ? "$nameSite ne répond pas depuis le téléphone ($detail)."
        : "Page impossible à charger : $detail");
    // page d'erreur : aucun lecteur à attendre derrière un écran noir
    _minuteurCinema?.cancel();
    setState(() {
      _cinema = false;
      _etatCinema = const EtatCinema(trouve: false);
    });
  }

  /// « juststreami » pour « www.juststreami.boats ».
  static String _nom(String host) {
    final List<String> labels = host.split(".");
    return labels.length >= 2 ? labels[labels.length - 2] : host;
  }

  void _signaler(String message, {bool http = false}) {
    debugPrint("[Lecture] $message");
    if (mounted && _probleme == null) {
      setState(() {
        _probleme = message;
        _problemeHttp = http;
      });
    }
  }

  /// Erreur HTTP de la page principale : affichée seulement si aucune
  /// nouvelle navigation ne démarre dans les 5 s.
  void _signalerErreurHttpPlusTard(String message) {
    debugPrint("[Lecture] $message (en attente)");
    _minuteurErreurHttp?.cancel();
    _minuteurErreurHttp =
        Timer(_delaiErreurHttp, () => _signaler(message, http: true));
  }

  /// Une navigation de la page principale démarre : une erreur HTTP en
  /// attente ou affichée concernait la tentative précédente.
  void _nouvelleNavigation() {
    _minuteurErreurHttp?.cancel();
    if (_problemeHttp && _probleme != null && mounted) {
      setState(() {
        _probleme = null;
        _problemeHttp = false;
      });
    }
  }

  Future<void> _ouvrirDansLeNavigateur() async {
    final Uri? actuelle = await _webViewController?.getUrl();
    final String lien = actuelle?.toString() ?? widget.UrlSiteVideo;
    try {
      await NavigateurExterne.ouvrir(lien);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Impossible d'ouvrir le navigateur : $e")));
    }
  }

  @override
  void dispose() {
    if (CapacitesPlateforme.tv) _plateforme.setMethodCallHandler(null);
    _focusLecteur.dispose();
    _focusRetourBarre.dispose();
    _scopeHaut.dispose();
    _scopeBas.dispose();
    _focusBandeBas.dispose();
    // Le widget InAppWebView détruit LUI-MÊME son contrôleur : l'appeler ici
    // une deuxième fois provoquait « used after being disposed ».
    _webViewController = null;
    if (_parRequete) debugPrint("[Pub] ${_filtrePub.bloquees} requête(s) bloquée(s) sur $nameSite");
    _minuteurErreurHttp?.cancel();
    _minuteurCinema?.cancel();
    _minuteurCommandes?.cancel();
    _ecransOuverts--;
    if (CapacitesPlateforme.bureau) {
      HardwareKeyboard.instance.removeHandler(_clavier);
      // Remplacé par l'écran de l'épisode voisin : le nouvel écran est déjà
      // ouvert et garde le plein écran. Sinon, la fenêtre en sort.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_ecransOuverts == 0 && _fenetrePleinEcran) _pleinEcranFenetre(false);
      });
    }
    // L'appli retrouve ses barres système et toutes ses orientations.
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.manual,
        overlays: SystemUiOverlay.values);
    SystemChrome.setPreferredOrientations(const []);
    super.dispose();
  }

  /// Paysage : barres système masquées (elles reviennent d'un glissement
  /// depuis le bord). Portrait : elles réapparaissent.
  void _suivreOrientation(bool paysage) {
    if (paysage == _paysage) return;
    _paysage = paysage;
    if (paysage) WidgetsBinding.instance.addPostFrameCallback((_) => _montrerCommandes());
    SystemChrome.setEnabledSystemUIMode(
        paysage ? SystemUiMode.immersiveSticky : SystemUiMode.manual,
        overlays: paysage ? const [] : SystemUiOverlay.values);
  }

  void _montrerCommandes() {
    if (!mounted || !_paysage) return;
    if (!_commandes) setState(() => _commandes = true);
    _minuteurCommandes?.cancel();
    _minuteurCommandes = Timer(const Duration(seconds: 3), () {
      if (!mounted) return;
      // un bandeau a le focus (télécommande) : il reste affiché
      if (_scopeHaut.hasFocus || _scopeBas.hasFocus) {
        _montrerCommandes();
        return;
      }
      setState(() => _commandes = false);
    });
  }

  void _entrerPleinEcran() {
    _pleinEcran = true;
    SystemChrome.setPreferredOrientations(
        const [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
    // PC : le plein écran du lecteur ne remplit que la WebView ; la fenêtre
    // passe aussi en plein écran pour que la vidéo occupe l'écran.
    if (CapacitesPlateforme.fenetre && !_fenetrePleinEcran) {
      _fenetreParLecteur = true;
      _pleinEcranFenetre(true);
    }
  }

  void _sortirPleinEcran() {
    _pleinEcran = false;
    SystemChrome.setPreferredOrientations(const []);
    if (_fenetreParLecteur) {
      _fenetreParLecteur = false;
      _pleinEcranFenetre(false);
    }
  }

  /// PC : met la fenêtre en plein écran ([plein] true), l'en sort (false),
  /// ou bascule (null).
  Future<void> _pleinEcranFenetre([bool? plein]) async {
    if (!CapacitesPlateforme.fenetre) return;
    final bool cible = plein ?? !_fenetrePleinEcran;
    if (cible != _fenetrePleinEcran) {
      try {
        await windowManager.setFullScreen(cible);
      } catch (e) {
        debugPrint("[Lecture] plein écran de la fenêtre impossible : $e");
        return;
      }
    }
    _fenetrePleinEcran = cible;
    if (!cible) _fenetreParLecteur = false;
    if (mounted) setState(() {});
  }

  /// PC : raccourcis clavier ([RaccourcisLecture]). Seulement quand cet écran
  /// est au premier plan (pas sous la liste des sources).
  bool _clavier(KeyEvent event) {
    if (event is! KeyDownEvent || !mounted) return false;
    if (!(ModalRoute.of(context)?.isCurrent ?? false)) return false;
    final HardwareKeyboard k = HardwareKeyboard.instance;
    final ActionLecture? action = RaccourcisLecture.action(event.logicalKey,
        maj: k.isShiftPressed, alt: k.isAltPressed, ctrl: k.isControlPressed);
    switch (action) {
      case null:
        return false;
      case ActionLecture.retour:
        _gererRetour();
      case ActionLecture.pleinEcran:
        _pleinEcranFenetre();
      case ActionLecture.precedent:
        if (widget.aPrecedent && widget.enchainer != null) _enchainer(-1);
      case ActionLecture.suivant:
        if (widget.aSuivant && widget.enchainer != null) _enchainer(1);
    }
    return true;
  }

  // ---------------------------------------------------------------- cinéma

  /// Scripts injectés dans chaque page : masquage au début (anti-éclair),
  /// recherche du lecteur à la fin du HTML.
  UnmodifiableListView<UserScript> _scripts() => UnmodifiableListView([
        // Linux : pop-ups refusées à la source, iframes des lecteurs comprises.
        if (CapacitesPlateforme.popupsDansLaPage)
          UserScript(
              source: FiltrePub.scriptSansPopup,
              injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
              forMainFrameOnly: false),
        UserScript(
            source: ScriptsCinema.debut(cinema: _cinema),
            injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START),
        UserScript(
            source: ScriptsCinema.fin(widget.selecteurs),
            injectionTime: UserScriptInjectionTime.AT_DOCUMENT_END),
      ]);

  /// Les pages suivantes (navigation dans le site) suivent le mode choisi.
  Future<void> _majScripts() async {
    final InAppWebViewController? c = _webViewController;
    if (c == null) return;
    try {
      await c.removeAllUserScripts();
      await c.addUserScripts(userScripts: _scripts());
    } catch (e) {
      debugPrint("[Cinéma] scripts non mis à jour : $e");
    }
  }

  Future<void> _js(String source) async {
    try {
      await _webViewController?.evaluateJavascript(source: source);
    } catch (e) {
      debugPrint("[Cinéma] script refusé : $e");
    }
  }

  /// Message du script de la page.
  void _recevoirCinema(Object? message) {
    final EtatCinema e = EtatCinema.depuisMessage(message);
    debugPrint("[Cinéma] ${widget.enTete?.site ?? nameSite} : ${e.resume}");
    // Avant l'appui sur ▶, l'emplacement du serveur est attendu : pas d'alerte.
    final attendu = e.chemin == 'emplacement' && widget.selecteurs.emplacement != null;
    if (widget.selecteurs.lecteur != null && e.trouve && e.chemin != 'serveur' && !attendu) {
      debugPrint("[Cinéma] ${widget.enTete?.site ?? nameSite} : sélecteur du serveur "
          "sans effet sur cette page (${widget.selecteurs.lecteur})");
    }
    _minuteurCinema?.cancel();
    if (!mounted || !_cinema) return;
    setState(() {
      _etatCinema = e;
      if (!e.trouve) {
        _cinema = false;
        _introuvable = true;
        _aide = false;
      }
    });
    if (!e.trouve) _majScripts();
    _appliquerRetenu();
  }

  /// Les boutons de la page sont connus : le lecteur retenu pour ce site
  /// est choisi d'office, une fois ; à défaut, un lecteur que le serveur
  /// signale comme à éviter est remplacé par le premier autre.
  void _appliquerRetenu() {
    final EtatCinema? e = _etatCinema;
    if (_retenuApplique || !_retenuLu || e == null || !mounted) return;
    final ChoixDOffice? c = choixDOffice(e.lecteurs, _retenu, widget.selecteurs.eviter);
    if (c == null) return;
    _retenuApplique = true;
    final String libelle = e.lecteurs.firstWhere((l) => l.index == c.index).libelle;
    final String evite = e.lecteurs.firstWhere((l) => l.actif, orElse: () => e.lecteurs.first).libelle;
    debugPrint(c.retenu
        ? "[Cinéma] $_siteMemoire : lecteur retenu « $libelle »"
        : "[Cinéma] $_siteMemoire : « $evite » à éviter, « $libelle » choisi d'office");
    _choisirLecteur(c.index, manuel: false);
    setState(() => _noteRetenu = c.retenu
        ? "« $libelle » choisi d'office : il marchait la dernière fois."
        : "« $libelle » choisi d'office : « $evite » est souvent bloqué dans l'appli.");
  }

  /// Retrait de la protection (sandbox) que le site pose sur son lecteur :
  /// l'avertissement de l'appli d'abord, jamais automatique, jamais retenu.
  Future<void> _demanderDeblocage() async {
    final String? texte = widget.selecteurs.debloquer;
    if (texte == null) return;
    setState(() => _aide = false);
    final bool? oui = await showDialog<bool>(
      context: context,
      builder: (d) => Theme(
        data: darkMode,
        child: AlertDialog(
          title: const Text("Retirer la protection du lecteur ?"),
          content: const Text(
              "Le site isole son lecteur pour l'empêcher d'ouvrir des fenêtres et d'afficher "
              "des publicités. Certains lecteurs ne démarrent pas ainsi.\n\n"
              "Sans cette protection, le lecteur peut afficher des publicités intrusives et "
              "tenter d'ouvrir d'autres sites. L'appli continue de refuser les fenêtres et "
              "les redirections qu'elle voit, mais pas forcément tout.\n\n"
              "Ce choix ne vaut que pour cette page."),
          actions: [
            TextButton(
                autofocus: true,
                onPressed: () => Navigator.of(d).pop(false),
                child: const Text("Annuler")),
            FilledButton.tonal(
                onPressed: () => Navigator.of(d).pop(true),
                child: const Text("Retirer la protection")),
          ],
        ),
      ),
    );
    if (oui != true || !mounted) return;
    debugPrint("[Cinéma] $_nomDuSite : protection du site retirée à la demande");
    _js("window.__usCinema && window.__usCinema.debloquer(${jsonEncode(texte)});");
  }

  /// Compte rendu du script (canal [ScriptsCinema.canalAction]).
  void _recevoirAction(Object? message) {
    Map? m;
    try {
      final Object? j = message is String ? jsonDecode(message) : message;
      if (j is Map) m = j;
    } catch (_) {}
    final Object? choix = m?['choix'];
    if (choix != null) {
      debugPrint("[Cinéma] $_nomDuSite : choix de « $choix » : ${m?['resultat']}"
          "${m?['ms'] == null ? '' : ' (${m?['ms']} ms)'}");
      return;
    }
    final Object? relance = m?['relance'];
    if (relance != null) {
      debugPrint("[Cinéma] $_nomDuSite : relance après le changement de lecteur : $relance "
          "(${m?['clics']} clic(s) sur ▶, ${m?['ms']} ms)");
      if (relance == 'lecteur chargé') _lecteurPret();
      return;
    }
    final Object? r = m?['debloquer'];
    if (r == null || !mounted) return;
    debugPrint("[Cinéma] $_nomDuSite : retrait de la protection : $r");
    if (r == 'fait') return;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(
        content: Text(r == 'introuvable'
            ? "Le site ne propose pas de retirer la protection sur cette page."
            : "Le site n'a pas confirmé : essaie la page complète.")));
  }

  /// Le nouveau lecteur est chargé. Beaucoup attendent encore leur propre ▶ :
  /// il est dans une iframe d'un autre site, l'appli ne peut ni le cliquer par
  /// script ni savoir si la vidéo joue. Pas de toucher automatique : il
  /// mettrait en pause un lecteur qui démarre seul. Le geste est préparé : sur
  /// TV, la télécommande revient au lecteur, et OK suffit.
  void _lecteurPret() {
    if (!mounted || !_cinema) return;
    final bool tv = CapacitesPlateforme.tv;
    // seulement si l'utilisateur est resté sur les puces des lecteurs
    if (tv && _scopeBas.hasFocus) {
      debugPrint("[Lecture] lecteur prêt : focus rendu au lecteur");
      _focusLecteur.requestFocus();
    }
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
          duration: const Duration(seconds: 5),
          content: Text(tv
              ? "Lecteur prêt. Si la vidéo ne démarre pas, appuie sur OK."
              : "Lecteur prêt. Si la vidéo ne démarre pas, touche ▶ dans le lecteur.")));
  }

  void _pageComplete({bool introuvable = false}) {
    _minuteurCinema?.cancel();
    setState(() {
      _cinema = false;
      _introuvable = introuvable;
      _aide = false;
    });
    // sans le script (page bloquée), on retire quand même le masque
    _js("(window.__usCinema && window.__usCinema.pageComplete()) || "
        "document.documentElement.classList.remove('us-cinema', 'us-attente');");
    _majScripts();
  }

  void _modeCinema() {
    setState(() {
      _cinema = true;
      _introuvable = false;
      _etatCinema = null;
    });
    _js("window.__usCinema && window.__usCinema.cinema();");
    _majScripts();
    _attendreCinema();
  }

  void _attendreCinema() {
    _minuteurCinema?.cancel();
    _minuteurCinema = Timer(_delaiCinema, () {
      if (mounted && _cinema && _etatCinema == null) {
        debugPrint("[Cinéma] pas de réponse du script : page complète");
        _pageComplete(introuvable: true);
      }
    });
  }

  /// Bouton de lecteur du site [index] : le script appuie dessus.
  void _choisirLecteur(int index, {bool manuel = true}) {
    final EtatCinema? e = _etatCinema;
    // le lecteur déjà actif : retenu s'il est touché, mais pas rappuyé
    // (FRAnime le rechargerait)
    final bool dejaActif = e != null && e.lecteurs.any((l) => l.index == index && l.actif);
    if (manuel && e != null) {
      // choisi à la main = celui qui marche : retenu pour ce site
      final String libelle =
          e.lecteurs.firstWhere((l) => l.index == index, orElse: () => const LecteurSite(index: -1, libelle: '')).libelle;
      if (libelle.isNotEmpty) {
        _retenu = cleLecteur(libelle);
        LecteursRetenus.retenir(_siteMemoire, libelle);
      }
      _noteRetenu = null;
    }
    if (dejaActif) return;
    setState(() {
      _aide = false;
      if (e != null) {
        _etatCinema = EtatCinema(
            trouve: e.trouve,
            chemin: e.chemin,
            largeur: e.largeur,
            hauteur: e.hauteur,
            millisecondes: e.millisecondes,
            lecteurs: [
              for (final l in e.lecteurs)
                LecteurSite(index: l.index, libelle: l.libelle, actif: l.index == index)
            ]);
      }
    });
    _js("window.__usCinema && window.__usCinema.choisir($index);");
  }

  /// « Autre source » : les sources de l'épisode par-dessus le lecteur ; à
  /// défaut, retour à la feuille de lecture, restée dessous.
  void _autreSource() {
    final ouvrir = widget.ouvrirSource;
    if (ouvrir == null || widget.sources.length < 2) {
      Navigator.of(context).pop();
      return;
    }
    setState(() => _aide = false);
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      // la feuille suit le thème sombre de l'écran, pas celui de l'appli
      backgroundColor: darkMode.colorScheme.surfaceContainerLow,
      builder: (_) => Theme(data: darkMode, child: Builder(builder: (feuille) {
        final ColorScheme cs = Theme.of(feuille).colorScheme;
        final TextTheme tt = Theme.of(feuille).textTheme;
        final String? ep = widget.enTete?.episode;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text("Changer de source",
                    style: tt.titleLarge?.copyWith(
                        fontFamily: policeTitres, fontWeight: FontWeight.w800)),
                const SizedBox(height: 2),
                Text(
                    "${ep == null ? '' : '$ep · '}${widget.sources.length} sources · l'épisode ne change pas",
                    style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                const SizedBox(height: 14),
                Flexible(
                  child: GridView.count(
                    crossAxisCount: 2,
                    shrinkWrap: true,
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                    childAspectRatio: 1.75,
                    children: [
                      for (var i = 0; i < widget.sources.length; i++)
                        TuileSource(
                          source: widget.sources[i],
                          rang: (i + 1).toString().padLeft(2, '0'),
                          accent: TuileSource.couleurRang(feuille, i),
                          choisie: i == widget.sourceEnCours,
                          derniere: false,
                          onTap: () {
                            Navigator.of(feuille).pop();
                            if (i != widget.sourceEnCours) _changerSource(i);
                          },
                          onLongPress: () {},
                          onCopier: () {
                            Clipboard.setData(ClipboardData(text: widget.sources[i].lien));
                            Navigator.of(feuille).pop();
                          },
                          onNavigateur: () {
                            Navigator.of(feuille).pop();
                            NavigateurExterne.ouvrir(widget.sources[i].lien).catchError(
                                (Object e) => debugPrint("[Lecture] navigateur : $e"));
                          },
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      })),
    );
  }

  /// Ouvre la source [index] à la place de celle en cours (même épisode).
  Future<void> _changerSource(int index) async {
    final ouvrir = widget.ouvrirSource;
    if (ouvrir == null || _enchainement) return;
    setState(() {
      _enchainement = true;
      _texteAttente = "Ouverture de ${widget.sources[index].site}…";
    });
    Route<void>? route;
    try {
      route = await ouvrir(index);
    } catch (e) {
      debugPrint("[Lecture] source impossible à ouvrir : $e");
    }
    if (!mounted) return;
    if (route != null) {
      Navigator.of(context).pushReplacement(route);
    } else {
      setState(() => _enchainement = false);
      _signaler("Cette source n'a pas pu être ouverte.");
    }
  }

  /// ‹ (-1) ou › (+1) : la feuille de lecture cherche l'épisode voisin. Même
  /// source trouvée : cet écran est remplacé ; sinon il se ferme et la feuille,
  /// dessous, propose les sources du nouvel épisode.
  Future<void> _enchainer(int sens) async {
    final enchainer = widget.enchainer;
    if (enchainer == null || _enchainement) return;
    setState(() {
      _enchainement = true;
      _texteAttente = "Recherche de l'épisode sur $_siteMemoire…";
    });
    Route<void>? suivante;
    try {
      suivante = await enchainer(sens);
    } catch (e) {
      debugPrint("[Lecture] épisode voisin impossible : $e");
    }
    if (!mounted) return; // écran quitté pendant la recherche
    if (suivante != null) {
      Navigator.of(context).pushReplacement(suivante);
    } else {
      Navigator.of(context).pop();
    }
  }

  bool _estSurLeSite(Uri? url) {
    if (url == null) return false;
    final String host = url.host;
    return host == _domaineAutorise ||
        host.endsWith(".$_domaineAutorise") ||
        _nom(host) == _nomDuSite;
  }

  /// Linux seulement : la page principale part vers un autre site.
  bool _redirectionHorsSite(Uri? url) {
    if (CapacitesPlateforme.cadreNavigationFiable || url == null) return false;
    if (url.scheme != "http" && url.scheme != "https") return false;
    return !_estSurLeSite(url);
  }

  Future<void> _revenirSurLeSite(
      InAppWebViewController controller, Uri? url) async {
    debugPrint("[Lecture] redirection pub annulée (Linux) : ${url?.host}");
    _signaler("Le site a voulu aller sur ${url?.host} : bloqué.");
    try {
      await controller.stopLoading();
      final WebUri retour = _dernierePageSite ?? WebUri(widget.UrlSiteVideo);
      await controller.loadUrl(urlRequest: URLRequest(url: retour));
    } catch (e) {
      debugPrint("[Lecture] retour sur le site impossible : $e");
    }
  }

  /// Bloque les redirections publicitaires de la page principale
  /// (ex. anime-sama → luugy.com → hype-cult.com dans ton log).
  Future<NavigationActionPolicy> _filtrerNavigation(
      InAppWebViewController controller, NavigationAction action) async {
    final Uri? url = action.request.url;
    final String scheme = url?.scheme ?? "";

    // about:blank, data:, blob: : contenu de la page elle-même (iframe vide
    // avant le lecteur, vidéo en mémoire), jamais une pub. Sur Linux, ces
    // navigations passent par ce filtre ; les bloquer cassait les lecteurs.
    if (scheme == "about" || scheme == "data" || scheme == "blob") {
      return NavigationActionPolicy.ALLOW;
    }
    // intent://, market://, tel:… : ouvrir une autre appli = toujours une pub
    if (scheme != "http" && scheme != "https") {
      debugPrint("[Lecture] bloqué (schéma $scheme) : $url");
      if (action.isForMainFrame) _derniereAnnulation = DateTime.now();
      return NavigationActionPolicy.CANCEL;
    }
    // Linux : la WebView annonce aussi les iframes des lecteurs (uqload,
    // voe, Cloudflare…) comme page principale. Impossible de les distinguer
    // des redirections : seules les régies connues sont bloquées.
    if (!CapacitesPlateforme.cadreNavigationFiable) {
      final String adresse = url?.toString() ?? "";
      if (FiltrePub.estPub(adresse)) {
        debugPrint("[Lecture] pub bloquée : ${url?.host}");
        return NavigationActionPolicy.CANCEL;
      }
      return NavigationActionPolicy.ALLOW;
    }
    // Iframes (lecteurs vidéo hébergés ailleurs) : autorisées
    if (!action.isForMainFrame) return NavigationActionPolicy.ALLOW;
    // Page principale : seulement le site de lecture
    if (_estSurLeSite(url)) return NavigationActionPolicy.ALLOW;

    debugPrint("[Lecture] redirection bloquée vers ${url?.host}");
    // Avant le premier chargement, un blocage laisse un écran noir : on le
    // dit, et on propose le navigateur. Après, c'est une pub : on se tait.
    if (!_pageChargee) {
      _signaler("Le site a voulu aller sur ${url?.host} : bloqué.");
    }
    _derniereAnnulation = DateTime.now();
    return NavigationActionPolicy.CANCEL;
  }

  /// Retour : on remonte d'abord l'historique de la WebView,
  /// et on ne quitte l'écran que lorsqu'il est vide.
  /// Deux Retour en moins de 2 s quittent toujours l'écran : rien (plein
  /// écran qui ne se ferme pas, historique rempli par les pubs) ne doit
  /// pouvoir y enfermer.
  DateTime _dernierRetour = DateTime.fromMillisecondsSinceEpoch(0);

  Future<void> _gererRetour() async {
    final InAppWebViewController? controller = _webViewController;
    final DateTime maintenant = DateTime.now();
    final bool insiste =
        maintenant.difference(_dernierRetour) < const Duration(seconds: 2);
    _dernierRetour = maintenant;
    if (insiste) {
      debugPrint("[Lecture] Retour : second appui, sortie de l'écran");
      if (_pleinEcran) _sortirPleinEcran();
      if (_fenetrePleinEcran) await _pleinEcranFenetre(false);
      if (mounted) Navigator.of(context).pop();
      return;
    }
    if (_pleinEcran && controller != null) {
      debugPrint("[Lecture] Retour : sortie du plein écran du lecteur");
      // Retour sort du plein écran du lecteur, sans quitter l'écran.
      try {
        await controller.evaluateJavascript(
            source: "document.fullscreenElement && document.exitFullscreen();");
      } catch (e) {
        debugPrint("[Lecture] sortie du plein écran impossible : $e");
      }
      return;
    }
    if (_fenetrePleinEcran) {
      // PC : Retour (Échap) sort d'abord du plein écran de la fenêtre.
      await _pleinEcranFenetre(false);
      return;
    }
    // TV : pas d'historique de la page. Les iframes du lecteur et les pubs y
    // ajoutent des entrées invisibles : Retour semblait ne rien faire.
    if (!CapacitesPlateforme.tv &&
        controller != null &&
        await controller.canGoBack()) {
      debugPrint("[Lecture] Retour : page précédente du site");
      await controller.goBack();
      return;
    }
    debugPrint("[Lecture] Retour : sortie de l'écran");
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _selectEpisodeIfNeeded() async {
    if (_episodeSelectionne || widget.RequestEpisode.isEmpty) return;
    final InAppWebViewController? controller = _webViewController;
    if (!mounted || controller == null) return;
    // Un seul essai à la fois (onLoadStop arrive parfois deux fois).
    _episodeSelectionne = true;

    final String script;
    if (widget.RequestEpisode
        .contains(RegExp("(select[.+]/|/select|//select)"))) {
      final List<String> morceaux = widget.RequestEpisode.split("/");
      final String xpathSelect = "//${morceaux[morceaux.length - 2]}";
      final int index = (int.tryParse(widget.episode_into_caracteres) ?? 1) - 1;
      script = """
        (function() {
          var select = document.evaluate(${jsonEncode(xpathSelect)}, document, null,
              XPathResult.FIRST_ORDERED_NODE_TYPE, null).singleNodeValue;
          // Anime-sama remplit la liste en JavaScript après le chargement :
          // tant que l'option voulue n'existe pas, on réessaie plus tard.
          if (!select || select.options.length <= $index) return false;
          select.selectedIndex = $index;
          select.dispatchEvent(new Event('change', { bubbles: true }));
          return true;
        })();
      """;
    } else {
      script = """
        (function() {
          var el = document.evaluate(${jsonEncode(widget.RequestEpisode)}, document, null,
              XPathResult.FIRST_ORDERED_NODE_TYPE, null).singleNodeValue;
          if (!el) return false;
          el.click();
          return true;
        })();
      """;
    }

    // La liste ou le bouton de l'épisode peut apparaître après la fin du
    // chargement : nouvel essai toutes les 500 ms, pendant 10 s au plus.
    final Stopwatch chrono = Stopwatch()..start();
    while (true) {
      try {
        final dynamic ok = await controller.evaluateJavascript(source: script);
        if (ok == true) {
          if (chrono.elapsed >= const Duration(milliseconds: 500)) {
            debugPrint("[Lecture] épisode sélectionné après "
                "${(chrono.elapsedMilliseconds / 1000).toStringAsFixed(1)} s");
          }
          return;
        }
      } catch (e) {
        // L'écran a pu être quitté pendant l'exécution du script.
        debugPrint("[Lecture] sélection de l'épisode impossible : $e");
        return;
      }
      if (!mounted || _webViewController != controller) return;
      if (chrono.elapsed >= const Duration(seconds: 10)) {
        debugPrint("[Lecture] épisode introuvable dans la page après 10 s "
            "(${widget.RequestEpisode}) : l'épisode affiché peut être un autre");
        _episodeSelectionne = false; // un rechargement de la page pourra réessayer
        return;
      }
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
  }

  /// La WebView, sous une clé globale : elle survit aux changements de mise
  /// en page (cinéma / page complète, portrait / paysage) sans recharger.
  Widget _webView() => KeyedSubtree(
        key: _cleWebView,
        // TV : la WebView prend le focus de la télécommande, et OK y touche
        // le centre du lecteur (voir _toucherLecteur).
        child: Focus(
          focusNode: _focusLecteur,
          autofocus: CapacitesPlateforme.tv,
          canRequestFocus: CapacitesPlateforme.tv,
          skipTraversal: !CapacitesPlateforme.tv,
          onKeyEvent: _toucheLecteur,
          child: InAppWebView(
              initialSettings: InAppWebViewSettings(
                javaScriptEnabled: true,
                // Les pop-ups sont la 1re source de pubs : on les refuse.
                javaScriptCanOpenWindowsAutomatically: false,
                supportMultipleWindows: false,
                useShouldOverrideUrlLoading: true,
                mediaPlaybackRequiresUserGesture: false,
                // Pubs : règles natives (Linux, iOS, macOS) ou filtre par
                // requête (Android, Windows), jamais les deux.
                contentBlockers: _reglesPub,
                useShouldInterceptRequest: _parRequete,
                // le bouton plein écran des lecteurs (dans leurs iframes)
                iframeAllowFullscreen: true,
              ),
              initialUserScripts: _scripts(),
              onProgressChanged: (controller, progression) {
                if (mounted) setState(() => _progression = progression / 100);
              },
              onEnterFullscreen: (controller) => _entrerPleinEcran(),
              onExitFullscreen: (controller) => _sortirPleinEcran(),
              onWebViewCreated: (controller) {
                _webViewController = controller;
                controller.addJavaScriptHandler(
                    handlerName: ScriptsCinema.canal,
                    callback: (args) {
                      _recevoirCinema(args.isEmpty ? null : args.first);
                      return null;
                    });
                controller.addJavaScriptHandler(
                    handlerName: ScriptsCinema.canalAction,
                    callback: (args) {
                      _recevoirAction(args.isEmpty ? null : args.first);
                      return null;
                    });
              },
              // Toute nouvelle fenêtre est refusée (pub, lecteur sans
              // protection) : la demande est prise en charge et rien ne s'ouvre.
              onCreateWindow: (controller, action) async {
                debugPrint("[Pub] fenêtre refusée : ${action.request.url}");
                return true;
              },
              shouldOverrideUrlLoading: _filtrerNavigation,
              shouldInterceptRequest: _parRequete
                  ? (controller, requete) => _filtrePub.intercepter(requete)
                  : null,
              onReceivedError: (controller, request, error) {
                if (request.isForMainFrame ?? true) _echecPagePrincipale(error);
              },
              onReceivedHttpError: (controller, request, reponse) {
                if (request.isForMainFrame ?? true) {
                  _signalerErreurHttpPlusTard("Le site a répondu "
                      "${reponse.statusCode} (${request.url.host}).");
                }
              },
              onLoadStart: (controller, url) {
                // Linux : onLoadStart ne concerne que la page principale. Une
                // adresse hors du site à ce stade est une redirection pub :
                // on l'arrête et on revient sur la page du site.
                if (_redirectionHorsSite(url)) {
                  _revenirSurLeSite(controller, url);
                  return;
                }
                _echecNavigation = false;
                _nouvelleNavigation();
                // nouvelle page : le script cherche à nouveau son lecteur
                if (_cinema && mounted) setState(() => _etatCinema = null);
              },
              onLoadStop: (controller, url) async {
                // page d'erreur de la WebView : rien de chargé, rien à sélectionner
                if (_echecNavigation) return;
                debugPrint("[Lecture] page chargée : $url");
                if (_estSurLeSite(url)) _dernierePageSite = url;
                _pageChargee = true;
                if (_cinema && _etatCinema == null) _attendreCinema();
                await Future.delayed(const Duration(milliseconds: 100));
                if (!mounted) return; // écran quitté pendant l'attente
                await _selectEpisodeIfNeeded();
              },
              initialUrlRequest:
                  URLRequest(url: WebUri(widget.UrlSiteVideo))),
        ),
      );

  // ------------------------------------------------------- télécommande (TV)

  final FocusNode _focusLecteur = FocusNode(debugLabel: 'lecteur');

  /// Bouton Retour de la barre : là où ↑ amène le focus depuis le lecteur.
  final FocusNode _focusRetourBarre = FocusNode(debugLabel: 'barre · retour');

  /// Bandeaux du haut et du bas (paysage, TV) : chacun est une portée de focus,
  /// pour que ← → restent dans le bandeau. Sans cela, la WebView, dont le
  /// rectangle contient les bandeaux, était choisie à la place du voisin.
  final FocusScopeNode _scopeHaut = FocusScopeNode(debugLabel: 'bandeau · haut');
  final FocusScopeNode _scopeBas = FocusScopeNode(debugLabel: 'bandeau · bas');

  /// Là où ↓ amène le focus depuis le lecteur : la puce du lecteur actif (à
  /// défaut la première, ou « Autre source » s'il n'y a pas de puce).
  final FocusNode _focusBandeBas = FocusNode(debugLabel: 'bandeau bas · lecteur');

  /// Identifiants des touchers simulés : loin de ceux d'un vrai écran tactile.
  static int _pointeurSimule = 1 << 20;

  /// Dernier toucher simulé : deux OK rapprochés feraient un double toucher,
  /// que bien des lecteurs prennent pour « plein écran ».
  DateTime _dernierToucher = DateTime.fromMillisecondsSinceEpoch(0);

  static const MethodChannel _plateforme = MethodChannel('unistream/plateforme');

  /// Télécommande sur la WebView (TV) :
  /// - OK, Entrée, lecture/pause : un toucher au centre du lecteur ;
  /// - ← → (et avance, retour rapides) : passés au lecteur de la page, qui
  ///   recule ou avance s'il gère les flèches (la plupart le font) ;
  /// - ↑ ↓ : focus sur le bouton Retour de la barre (Retour, épisodes), qui
  ///   apparaît à chaque touche.
  KeyEventResult _toucheLecteur(FocusNode _, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    _montrerCommandes();
    final LogicalKeyboardKey k = event.logicalKey;
    if (k == LogicalKeyboardKey.select ||
        k == LogicalKeyboardKey.enter ||
        k == LogicalKeyboardKey.numpadEnter ||
        k == LogicalKeyboardKey.mediaPlayPause) {
      if (event is KeyDownEvent) _toucherLecteur();
      return KeyEventResult.handled;
    }
    // ↑ vers la barre du haut, ↓ vers les lecteurs du bas. Le parcours aux
    // flèches ne peut pas y mener seul : les bandeaux sont posés PAR-DESSUS
    // la WebView, à l'intérieur du rectangle du lecteur.
    if (k == LogicalKeyboardKey.arrowUp || k == LogicalKeyboardKey.arrowDown) {
      if (_focusRetourBarre.context == null) return KeyEventResult.ignored; // pas de barre (page complète)
      if (event is KeyDownEvent) {
        if (k == LogicalKeyboardKey.arrowUp) {
          _allerALaBarre('↑');
        } else {
          _allerEnBas('↓');
        }
      }
      return KeyEventResult.handled;
    }
    final int? code = switch (k) {
      LogicalKeyboardKey.arrowLeft || LogicalKeyboardKey.mediaRewind => 21, // KEYCODE_DPAD_LEFT
      LogicalKeyboardKey.arrowRight || LogicalKeyboardKey.mediaFastForward => 22, // KEYCODE_DPAD_RIGHT
      _ => null,
    };
    if (code == null) return KeyEventResult.ignored;
    // Hors Android (mode TV forcé sur PC) : pas de canal natif ; la WebView reçoit déjà les flèches.
    if (defaultTargetPlatform != TargetPlatform.android) return KeyEventResult.ignored;
    _passerTouche(code);
    return KeyEventResult.handled;
  }

  Future<dynamic> _appelNatif(MethodCall appel) async {
    if (appel.method != 'versBarre' || !mounted) return null;
    // 20 = KEYCODE_DPAD_DOWN ; ancienne version native sans argument : la barre
    if (appel.arguments == 20) {
      _allerEnBas('↓ (page)');
    } else {
      _allerALaBarre('↑ (page)');
    }
    return null;
  }

  /// Affiche les bandeaux et met le focus sur le lecteur actif, en bas.
  void _allerEnBas(String origine) {
    if (_focusBandeBas.context == null) {
      _allerALaBarre(origine); // pas de bandeau du bas : la barre, comme avant
      return;
    }
    debugPrint("[Lecture] $origine : focus sur les lecteurs");
    _montrerCommandes();
    _focusBandeBas.requestFocus();
  }

  /// Dans un bandeau : ↑ (bas) ou ↓ (haut) rend le focus au lecteur ; ← → restent
  /// dans le bandeau (portée de focus). Toute touche garde les bandeaux affichés.
  KeyEventResult _toucheBandeau(KeyEvent event, {required bool haut}) {
    if (event is KeyUpEvent || !CapacitesPlateforme.tv) return KeyEventResult.ignored;
    final LogicalKeyboardKey k = event.logicalKey;
    if (k == (haut ? LogicalKeyboardKey.arrowDown : LogicalKeyboardKey.arrowUp)) {
      if (event is KeyDownEvent) {
        debugPrint("[Lecture] ${haut ? '↓' : '↑'} : retour au lecteur");
        _focusLecteur.requestFocus();
      }
      return KeyEventResult.handled;
    }
    // vers l'extérieur de l'écran : rien (sinon le parcours irait dans la WebView)
    if (k == (haut ? LogicalKeyboardKey.arrowUp : LogicalKeyboardKey.arrowDown)) {
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  /// Affiche la barre et met le focus sur son bouton Retour.
  void _allerALaBarre(String origine) {
    if (_focusRetourBarre.context == null) {
      debugPrint("[Lecture] $origine : pas de barre (page complète)");
      return;
    }
    debugPrint("[Lecture] $origine : focus sur la barre");
    _montrerCommandes();
    _focusRetourBarre.requestFocus();
  }

  Future<void> _passerTouche(int code) async {
    try {
      final bool? ok = await _plateforme.invokeMethod<bool>('toucheWebView', {'code': code});
      if (ok != true) debugPrint("[Lecture] touche $code : aucune WebView affichée");
    } catch (e) {
      debugPrint("[Lecture] touche $code non transmise : $e");
    }
  }

  /// Le lecteur est presque toujours dans une iframe d'un autre site : le
  /// script ne peut pas y cliquer. Un toucher simulé côté Flutter, lui, est
  /// transmis à la vue native comme un vrai toucher (MotionEvent) : Chromium
  /// le livre à l'élément sous le doigt, iframe comprise.
  ///
  /// En mode cinéma, le lecteur remplit la WebView : son centre est celui de
  /// la vue. En page complète, c'est aussi le centre (au mieux le lecteur,
  /// sinon sans effet gênant).
  void _toucherLecteur() {
    final RenderObject? objet = _cleWebView.currentContext?.findRenderObject();
    if (objet is! RenderBox || !objet.hasSize) return;
    final DateTime maintenant = DateTime.now();
    if (maintenant.difference(_dernierToucher) < const Duration(milliseconds: 600)) return;
    _dernierToucher = maintenant;
    final Offset centre = objet.localToGlobal(objet.size.center(Offset.zero));
    final int id = _pointeurSimule++;
    debugPrint("[Lecture] OK : toucher simulé au centre du lecteur");
    GestureBinding.instance.handlePointerEvent(PointerDownEvent(
        pointer: id, device: id, position: centre, kind: PointerDeviceKind.touch));
    // Un vrai toucher dure quelques dizaines de ms ; certains lecteurs
    // ignorent un appui et un relâchement simultanés.
    Future<void>.delayed(const Duration(milliseconds: 60), () {
      GestureBinding.instance.handlePointerEvent(PointerUpEvent(
          pointer: id, device: id, position: centre, kind: PointerDeviceKind.touch));
    });
  }

  /// Pendant la recherche du lecteur, cet écran couvre la WebView (pas
  /// d'éclair du site complet). La page, elle, reste visible pour le moteur :
  /// un lecteur chargé dans une page masquée en CSS reste figé.
  Widget _attenteLecteur(TextTheme tt) => ColoredBox(
        color: Colors.black,
        child: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const SizedBox(
                width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2)),
            const SizedBox(height: 10),
            Text("Recherche du lecteur…",
                style: tt.bodySmall?.copyWith(color: Colors.white70)),
          ]),
        ),
      );

  /// Une action du panneau : icône au-dessus du libellé.
  Widget _action(ColorScheme cs, TextTheme tt, IconData icone, String libelle,
          VoidCallback? appui, {bool active = false}) =>
      Expanded(
        child: Material(
          color: active ? cs.primaryContainer : cs.surfaceContainer,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: appui,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 68),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Icon(icone, size: 20),
                  const SizedBox(height: 6),
                  Text(libelle,
                      textAlign: TextAlign.center,
                      style: tt.labelMedium?.copyWith(fontWeight: FontWeight.w500)),
                ]),
              ),
            ),
          ),
        ),
      );

  /// Sous le lecteur (mode cinéma, portrait) : les lecteurs du site, les
  /// actions, l'aide « ne démarre pas » et l'épisode suivant.
  Widget _panneau(ColorScheme cs, TextTheme tt) {
    final List<LecteurSite> lecteurs = _etatCinema?.lecteurs ?? const [];
    final int? suivant = lecteurSuivant(lecteurs);
    final String? libelleSuivant = suivant == null
        ? null
        : lecteurs.firstWhere((l) => l.index == suivant).libelle;
    final TextStyle? titre =
        tt.titleSmall?.copyWith(fontFamily: policeTitres, fontWeight: FontWeight.w800);
    final TextStyle? note = tt.bodySmall?.copyWith(color: cs.onSurfaceVariant);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      children: [
        if (lecteurs.isNotEmpty) ...[
          Text("Lecteurs du site", style: titre),
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final l in lecteurs) _puceLecteur(l),
          ]),
          const SizedBox(height: 6),
          Text("Repris des boutons de la page : toucher un lecteur appuie sur le bouton du site.",
              style: note),
          if (lecteurs.any((l) => lecteurEvite(l.libelle, widget.selecteurs.eviter))) ...[
            const SizedBox(height: 4),
            Text("⊘ : lecteur souvent bloqué dans l'appli, jamais choisi d'office.", style: note),
          ],
          if (_noteRetenu != null) ...[
            const SizedBox(height: 6),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(Icons.check_rounded, size: 16, color: cs.tertiary),
              const SizedBox(width: 6),
              Expanded(child: Text(_noteRetenu!, style: note)),
            ]),
          ],
          const SizedBox(height: 14),
        ],
        Row(children: [
          _action(cs, tt, Icons.web_asset_rounded, "Page complète", () => _pageComplete()),
          const SizedBox(width: 8),
          _action(cs, tt, Icons.swap_horiz_rounded, "Autre source", _autreSource),
          const SizedBox(width: 8),
          _action(cs, tt, Icons.open_in_new_rounded, "Navigateur", _ouvrirDansLeNavigateur),
        ]),
        const SizedBox(height: 14),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(48),
            alignment: Alignment.centerLeft,
            foregroundColor: cs.tertiary,
            side: BorderSide(color: cs.outlineVariant),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
          onPressed: () => setState(() => _aide = !_aide),
          icon: const Icon(Icons.help_outline_rounded, size: 18),
          label: const Text("Le lecteur ne démarre pas ?"),
        ),
        if (_aide) ...[
          const SizedBox(height: 10),
          Card(
            margin: EdgeInsets.zero,
            color: cs.surfaceContainerHigh,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text("L'appli ne voit pas l'intérieur du lecteur : choisis la suite.",
                    style: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant)),
                const SizedBox(height: 12),
                if (suivant != null) ...[
                  FilledButton.icon(
                    onPressed: () => _choisirLecteur(suivant),
                    icon: const Icon(Icons.skip_next_rounded),
                    label: Text("Essayer $libelleSuivant"),
                  ),
                  const SizedBox(height: 8),
                ],
                FilledButton.tonalIcon(
                  onPressed: _autreSource,
                  icon: const Icon(Icons.swap_horiz_rounded),
                  label: const Text("Autre source"),
                ),
                const SizedBox(height: 8),
                if (widget.selecteurs.debloquer != null) ...[
                  FilledButton.tonalIcon(
                    onPressed: _demanderDeblocage,
                    icon: const Icon(Icons.shield_outlined),
                    label: const Text("Retirer la protection du site…"),
                  ),
                  const SizedBox(height: 8),
                ],
                FilledButton.tonalIcon(
                  onPressed: () => _pageComplete(),
                  icon: const Icon(Icons.web_asset_rounded),
                  label: const Text("Afficher la page complète"),
                ),
                const SizedBox(height: 8),
                FilledButton.tonalIcon(
                  onPressed: _ouvrirDansLeNavigateur,
                  icon: const Icon(Icons.open_in_new_rounded),
                  label: const Text("Ouvrir dans le navigateur"),
                ),
              ]),
            ),
          ),
        ],
        if (widget.enchainer != null && widget.aSuivant && widget.enTete?.episode != null) ...[
          const SizedBox(height: 14),
          Material(
            color: cs.surfaceContainer,
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: _enchainement ? null : () => _enchainer(1),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                        color: cs.primaryContainer, borderRadius: BorderRadius.circular(12)),
                    child: Icon(Icons.skip_next_rounded, color: cs.onPrimaryContainer),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text("À SUIVRE", style: tt.labelSmall?.copyWith(color: cs.onSurfaceVariant)),
                      Text("Épisode suivant", style: tt.titleSmall),
                      Text("Même source · ${widget.enTete!.site}", style: note),
                    ]),
                  ),
                  Icon(Icons.chevron_right_rounded, color: cs.primary),
                ]),
              ),
            ),
          ),
        ],
      ],
    );
  }

  /// Paysage (mode cinéma) : un bandeau en haut (retour, titre, ‹ ›) et un
  /// en bas (lecteurs du site, autre source), par-dessus la vidéo.
  Widget _commandesPaysage(ColorScheme cs, TextTheme tt) {
    final List<LecteurSite> lecteurs = _etatCinema?.lecteurs ?? const [];
    // ↓ depuis le lecteur : la puce du lecteur actif, sinon la première
    final int cibleBas = lecteurs.isEmpty
        ? -1
        : lecteurs.firstWhere((l) => l.actif, orElse: () => lecteurs.first).index;
    final EnTeteLecture? e = widget.enTete;
    final bool fleches = widget.enchainer != null && e?.episode != null;
    const Color fond = Color(0xB80F1015);
    return Column(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        FocusScope(
          node: _scopeHaut,
          onKeyEvent: (_, e) => _toucheBandeau(e, haut: true),
          child: Container(
          color: fond,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: Row(children: [
            IconButton(
              focusNode: _focusRetourBarre,
              tooltip: "Retour",
              icon: const Icon(Icons.arrow_back),
              onPressed: () => Navigator.of(context).maybePop(),
            ),
            Expanded(
              child: Text(
                e == null
                    ? nameSite
                    : "${e.titre}${e.episode == null ? '' : '  ·  ${e.episode}'}  ·  ${e.site}",
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: tt.titleSmall?.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
            if (fleches) ...[
              IconButton(
                tooltip: "Épisode précédent",
                icon: const Icon(Icons.skip_previous_rounded),
                onPressed: widget.aPrecedent && !_enchainement ? () => _enchainer(-1) : null,
              ),
              IconButton(
                tooltip: "Épisode suivant",
                icon: const Icon(Icons.skip_next_rounded),
                onPressed: widget.aSuivant && !_enchainement ? () => _enchainer(1) : null,
              ),
            ],
            if (CapacitesPlateforme.fenetre)
              IconButton(
                tooltip: "Quitter le plein écran (Échap)",
                icon: const Icon(Icons.fullscreen_exit_rounded),
                onPressed: () => _pleinEcranFenetre(false),
              ),
          ]),
        ),
        ),
        FocusScope(
          node: _scopeBas,
          onKeyEvent: (_, e) => _toucheBandeau(e, haut: false),
          child: Container(
          color: fond,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: [
              for (final l in lecteurs) ...[
                _puceLecteur(l, focusNode: l.index == cibleBas ? _focusBandeBas : null),
                const SizedBox(width: 8),
              ],
              TextButton.icon(
                focusNode: lecteurs.isEmpty ? _focusBandeBas : null,
                onPressed: _autreSource,
                icon: const Icon(Icons.swap_horiz_rounded),
                label: const Text("Autre source"),
              ),
              // TV : seul chemin vers le retrait de la protection (l'aide
              // « ne démarre pas » est sous le lecteur, en portrait)
              if (widget.selecteurs.debloquer != null)
                TextButton.icon(
                  onPressed: _demanderDeblocage,
                  icon: const Icon(Icons.shield_outlined),
                  label: const Text("Lecteur bloqué ?"),
                ),
            ]),
          ),
        ),
        ),
      ],
    );
  }

  /// Puce d'un lecteur du site ; ⊘ s'il est à éviter (liste du serveur).
  Widget _puceLecteur(LecteurSite l, {FocusNode? focusNode}) => ChoiceChip(
        focusNode: focusNode,
        avatar: lecteurEvite(l.libelle, widget.selecteurs.eviter)
            ? const Icon(Icons.do_not_disturb_on_outlined, size: 16)
            : null,
        label: Text(l.libelle),
        selected: l.actif,
        onSelected: (_) => _choisirLecteur(l.index),
      );

  /// Titre de la barre : « Frieren », puis « S1·É3 · JustStream [VF] ».
  Widget _titre(ColorScheme cs, TextTheme tt) {
    final EnTeteLecture? e = widget.enTete;
    if (e == null) return Text("Visionnage sur $nameSite");
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(e.titre,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: tt.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 2),
        Wrap(
          spacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (e.episode != null)
              Text(e.episode!,
                  style: tt.labelMedium?.copyWith(
                      fontFamily: policeTitres,
                      fontWeight: FontWeight.w800,
                      color: cs.primary)),
            Text(e.site,
                style: tt.labelMedium?.copyWith(color: cs.onSurfaceVariant)),
            if (e.langues.isNotEmpty)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(
                    border: Border.all(color: cs.outline),
                    borderRadius: BorderRadius.circular(6)),
                child: Text(e.langues.join('/'),
                    style: tt.labelSmall?.copyWith(fontWeight: FontWeight.w700)),
              ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    // Mise en page immersive (lecteur seul, commandes en surimpression) :
    // en paysage sur téléphone et tablette ; sur PC, quand la fenêtre est en
    // plein écran (une fenêtre est presque toujours plus large que haute).
    final bool paysage = CapacitesPlateforme.bureau
        ? _fenetrePleinEcran
        : MediaQuery.orientationOf(context) == Orientation.landscape;
    _suivreOrientation(paysage);
    final bool fleches = widget.enchainer != null && widget.enTete?.episode != null;

    // Écran de lecture toujours sombre, quel que soit le thème de l'appli :
    // la convention des lecteurs vidéo.
    return Theme(
      data: darkMode,
      child: Builder(builder: (context) {
        final ColorScheme cs = Theme.of(context).colorScheme;
        final TextTheme tt = Theme.of(context).textTheme;
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: SystemUiOverlayStyle.light,
          child: PopScope(
      canPop: false, // le bouton Retour est géré par _gererRetour
      onPopInvokedWithResult: (bool didPop, Object? result) {
        if (!didPop) _gererRetour();
      },
      child: Scaffold(
          appBar: paysage
              ? null
              : AppBar(
                  titleSpacing: 0,
                  title: _titre(cs, tt),
                  actions: [
                    if (fleches) ...[
                      IconButton(
                        tooltip: "Épisode précédent",
                        icon: const Icon(Icons.skip_previous_rounded),
                        onPressed: widget.aPrecedent && !_enchainement
                            ? () => _enchainer(-1)
                            : null,
                      ),
                      IconButton(
                        tooltip: "Épisode suivant",
                        icon: const Icon(Icons.skip_next_rounded),
                        onPressed: widget.aSuivant && !_enchainement
                            ? () => _enchainer(1)
                            : null,
                      ),
                    ],
                    IconButton(
                      tooltip: "Ouvrir dans le navigateur",
                      icon: const Icon(Icons.open_in_browser),
                      onPressed: _ouvrirDansLeNavigateur,
                    ),
                    if (CapacitesPlateforme.fenetre)
                      IconButton(
                        tooltip: "Plein écran (F11)",
                        icon: const Icon(Icons.fullscreen_rounded),
                        onPressed: () => _pleinEcranFenetre(true),
                      ),
                  ],
                ),
          floatingActionButton: !_cinema && !paysage
              ? FloatingActionButton.extended(
                  onPressed: _modeCinema,
                  icon: const Icon(Icons.smart_display_rounded),
                  label: Text(_introuvable ? "Réessayer le mode cinéma" : "Mode cinéma"),
                )
              : null,
          body: Column(children: [
            if (_enchainement)
              Container(
                width: double.infinity,
                color: cs.surfaceContainerHigh,
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                child: Text(_texteAttente, style: tt.bodyMedium),
              ),
            if (_enchainement)
              const LinearProgressIndicator(minHeight: 2)
            else if (_progression < 1)
              LinearProgressIndicator(
                  minHeight: 2, value: _progression == 0 ? null : _progression),
            if (_probleme != null && !paysage)
              MaterialBanner(
                leading: const Icon(Icons.warning_amber_rounded),
                content: Text("$_probleme\nLa page peut rester noire ici : "
                    "le navigateur, lui, l'ouvre en général."),
                actions: [
                  TextButton(
                      onPressed: () => setState(() => _probleme = null),
                      child: const Text("Fermer")),
                  FilledButton(
                      onPressed: _ouvrirDansLeNavigateur,
                      child: const Text("Ouvrir dans le navigateur")),
                ],
              ),
            if (_introuvable && !paysage)
              Container(
                width: double.infinity,
                color: cs.tertiaryContainer,
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                child: Text(
                    "Lecteur introuvable sur cette page : elle s'affiche en entier. "
                    "Les redirections pub restent bloquées.",
                    style: tt.bodyMedium?.copyWith(color: cs.onTertiaryContainer)),
              ),
            Expanded(
              child: LayoutBuilder(builder: (context, contraintes) {
                // PC, fenêtre large : le panneau du mode cinéma à droite du
                // lecteur plutôt que dessous (il n'y aurait plus de place).
                final bool aCote = CapacitesPlateforme.bureau &&
                    _cinema &&
                    !paysage &&
                    contraintes.maxWidth >= 900;
                final bool panneau = _cinema && !paysage && !aCote;
                // Mode cinéma en portrait : le lecteur en 16:9, le panneau dessous.
                final double hauteur = panneau
                    ? math.min(contraintes.maxWidth * 9 / 16, contraintes.maxHeight)
                    : contraintes.maxHeight;
                final Widget lecteur = SizedBox(
                  width: double.infinity,
                  height: hauteur,
                  // Listener : voit les touchers (et le survol de la souris)
                  // sans les prendre au lecteur
                  child: Listener(
                    behavior: HitTestBehavior.translucent,
                    onPointerDown: (_) => _montrerCommandes(),
                    onPointerHover: (_) => _montrerCommandes(),
                    child: Stack(children: [
                      Positioned.fill(child: _webView()),
                      if (_cinema && _etatCinema == null)
                        Positioned.fill(child: _attenteLecteur(tt)),
                      // Sur PC, toujours une barre en surimpression : c'est
                      // elle qui permet de sortir du plein écran à la souris.
                      if (paysage &&
                          (CapacitesPlateforme.bureau ||
                              (_cinema && _etatCinema?.trouve == true)))
                        Positioned.fill(
                          // Télécommande : chaque touche reçue dans la barre
                          // la garde affichée (sinon le focus resterait sur
                          // un bouton devenu invisible après 3 s).
                          child: Focus(
                            canRequestFocus: false,
                            skipTraversal: true,
                            onKeyEvent: (_, __) {
                              _montrerCommandes();
                              return KeyEventResult.ignored;
                            },
                            child: IgnorePointer(
                            ignoring: !_commandes,
                            child: AnimatedOpacity(
                              opacity: _commandes ? 1 : 0,
                              duration: const Duration(milliseconds: 200),
                              child: _commandesPaysage(cs, tt),
                            ),
                          ),
                          ),
                        ),
                    ]),
                  ),
                );
                if (aCote) {
                  return Row(children: [
                    Expanded(child: lecteur),
                    SizedBox(width: 340, child: _panneau(cs, tt)),
                  ]);
                }
                return Column(children: [
                  lecteur,
                  if (panneau) Expanded(child: _panneau(cs, tt)),
                ]);
              }),
            ),
          ])),
          ),
        );
      }),
    );
  }
}