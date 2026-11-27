import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:unistream/Services/Features/Chrome_Safari/Chrome_Safari_Custom.dart';
import 'package:unistream/Views/Templates/Bouton_Theme.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

class ViewWatchvideo extends StatefulWidget {
  final String UrlSiteVideo;
  final String RequestEpisode;
  final String episode_into_caracteres;

  /// Même page sur d'autres domaines du site, essayés si [UrlSiteVideo] ne
  /// répond pas (domaine mort ou injoignable depuis le téléphone).
  final List<String> liensSecours;

  const ViewWatchvideo(
      {super.key,
      required this.UrlSiteVideo,
      this.liensSecours = const [],
      this.RequestEpisode = "",
      this.episode_into_caracteres = ""});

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

  /// Régies publicitaires bloquées (mêmes motifs que Browser_Automation.dart).
  static final List<ContentBlocker> _bloqueursPub = [
    r".*\.cfd/.*",
    r".*\.qpon/.*",
    r".*\.cyou/.*",
    r".*acscdn\.com/.*",
    r".*doubleclick\.net/.*",
    r".*googlesyndication\.com/.*",
    r".*chagnougroalry\.net/.*",
  ]
      .map((motif) => ContentBlocker(
          trigger: ContentBlockerTrigger(urlFilter: motif),
          action: ContentBlockerAction(type: ContentBlockerActionType.BLOCK)))
      .toList();

  @override
  void initState() {
    super.initState();
    _definirSite(widget.UrlSiteVideo);
    _nomDuSite = _nom(nameSite);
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
      await ChromeSafariCustom().open(url: WebUri(lien));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Impossible d'ouvrir le navigateur : $e")));
    }
  }

  @override
  void dispose() {
    // Le widget InAppWebView détruit LUI-MÊME son contrôleur : l'appeler ici
    // une deuxième fois provoquait « used after being disposed ».
    _webViewController = null;
    _minuteurErreurHttp?.cancel();
    super.dispose();
  }

  bool _estSurLeSite(Uri? url) {
    if (url == null) return false;
    final String host = url.host;
    return host == _domaineAutorise ||
        host.endsWith(".$_domaineAutorise") ||
        _nom(host) == _nomDuSite;
  }

  /// Bloque les redirections publicitaires de la page principale
  /// (ex. anime-sama → luugy.com → hype-cult.com dans ton log).
  Future<NavigationActionPolicy> _filtrerNavigation(
      InAppWebViewController controller, NavigationAction action) async {
    final Uri? url = action.request.url;
    final String scheme = url?.scheme ?? "";

    // intent://, market://, tel:… : ouvrir une autre appli = toujours une pub
    if (scheme != "http" && scheme != "https") {
      debugPrint("[Lecture] bloqué (schéma $scheme) : $url");
      return NavigationActionPolicy.CANCEL;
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
    return NavigationActionPolicy.CANCEL;
  }

  /// Retour : on remonte d'abord l'historique de la WebView,
  /// et on ne quitte l'écran que lorsqu'il est vide.
  Future<void> _gererRetour() async {
    final InAppWebViewController? controller = _webViewController;
    if (controller != null && await controller.canGoBack()) {
      await controller.goBack();
      return;
    }
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _selectEpisodeIfNeeded() async {
    if (_episodeSelectionne || widget.RequestEpisode.isEmpty) return;
    final InAppWebViewController? controller = _webViewController;
    if (!mounted || controller == null) return;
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
          if (!select) return false;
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

    try {
      final dynamic ok = await controller.evaluateJavascript(source: script);
      if (ok != true) {
        debugPrint("[Lecture] épisode introuvable dans la page "
            "(${widget.RequestEpisode})");
      }
    } catch (e) {
      // L'écran a pu être quitté pendant l'exécution du script.
      debugPrint("[Lecture] sélection de l'épisode impossible : $e");
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false, // le bouton Retour est géré par _gererRetour
      onPopInvokedWithResult: (bool didPop, Object? result) {
        if (!didPop) _gererRetour();
      },
      child: Scaffold(
          appBar: AppBar(
            title: Text("Visionnage sur $nameSite"),
            centerTitle: true,
            actions: [
              IconButton(
                tooltip: "Ouvrir dans le navigateur",
                icon: const Icon(Icons.open_in_browser),
                onPressed: _ouvrirDansLeNavigateur,
              ),
              const BoutonTheme(),
            ],
          ),
          body: Column(children: [
            if (_probleme != null)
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
            Expanded(child: InAppWebView(
              initialSettings: InAppWebViewSettings(
                javaScriptEnabled: true,
                // Les pop-ups sont la 1re source de pubs : on les refuse.
                javaScriptCanOpenWindowsAutomatically: false,
                supportMultipleWindows: false,
                useShouldOverrideUrlLoading: true,
                mediaPlaybackRequiresUserGesture: false,
                contentBlockers: _bloqueursPub,
              ),
              onWebViewCreated: (controller) {
                _webViewController = controller;
              },
              shouldOverrideUrlLoading: _filtrerNavigation,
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
                _echecNavigation = false;
                _nouvelleNavigation();
              },
              onLoadStop: (controller, url) async {
                // page d'erreur de la WebView : rien de chargé, rien à sélectionner
                if (_echecNavigation) return;
                debugPrint("[Lecture] page chargée : $url");
                _pageChargee = true;
                await Future.delayed(const Duration(milliseconds: 100));
                if (!mounted) return; // écran quitté pendant l'attente
                await _selectEpisodeIfNeeded();
              },
              initialUrlRequest:
                  URLRequest(url: WebUri(widget.UrlSiteVideo)))),
          ])),
    );
  }
}