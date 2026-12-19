import 'dart:typed_data';

import 'package:flutter_inappwebview/flutter_inappwebview.dart';

/// Les régies bloquées, et les deux façons de les bloquer
/// (voir [ModeFiltrePub] dans `Capacites_Plateforme.dart`).
///
/// Logique pure (sauf la construction des objets de la WebView) : un seul
/// endroit pour la liste, testée, utilisée aussi par le filtre de navigation.
class FiltrePub {
  /// Mêmes motifs que `Browser_Automation.dart` (package de recherche), plus
  /// les régies vues pendant le portage. Syntaxe commune à Dart et aux règles
  /// WebKit : pas de `|`, pas de quantificateur `{n}`.
  static const List<String> motifs = [
    r".*\.cfd/.*",
    r".*\.qpon/.*",
    r".*\.cyou/.*",
    r".*acscdn\.com/.*",
    r".*doubleclick\.net/.*",
    r".*googlesyndication\.com/.*",
    r".*chagnougroalry\.net/.*",
    // redirection « smartpop » vue sur Linux le 04/12
    r".*greentrafsa\.com/.*",
  ];

  static final List<RegExp> _expressions =
      motifs.map((m) => RegExp(m, caseSensitive: false)).toList();

  /// L'adresse appartient à une régie connue.
  static bool estPub(String adresse) =>
      _expressions.any((e) => e.hasMatch(adresse));

  /// Requêtes bloquées par [intercepter] depuis l'ouverture de l'écran.
  int bloquees = 0;

  /// Réponse vide renvoyée à la place d'une pub : 204, sans contenu.
  /// La page la reçoit comme une ressource vide, sans erreur réseau.
  static final WebResourceResponse _vide = WebResourceResponse(
    contentType: 'text/plain',
    contentEncoding: 'utf-8',
    data: Uint8List(0),
    statusCode: 204,
    reasonPhrase: 'No Content',
  );

  /// Pour `shouldInterceptRequest` : null laisse la WebView charger la
  /// ressource normalement. Synchrone et sans I/O : sur Android, la WebView
  /// attend cette réponse pour CHAQUE ressource.
  WebResourceResponse? intercepter(WebResourceRequest requete) {
    if (!estPub(requete.url.toString())) return null;
    bloquees++;
    return _vide;
  }

  /// Refuse les nouvelles fenêtres (pop-ups), dans la page ET dans les iframes
  /// des lecteurs (voir [CapacitesPlateforme.popupsDansLaPage]).
  ///
  /// `window.open` renvoie null, comme dans un navigateur qui bloque les
  /// pop-ups. Un lien vers une nouvelle fenêtre est ignoré s'il mène à un autre
  /// site, ouvert sur place sinon.
  static const String scriptSansPopup = r'''
(function () {
  if (window.__unistreamSansPopup) return;
  window.__unistreamSansPopup = true;

  function surPlace(cible) { return /^_(self|top|parent)$/i.test(cible || ''); }
  function nouvelleFenetre(a) { return !!a.target && !surPlace(a.target); }

  var ouvrir = window.open;
  function sansPopup(url, cible) {
    return surPlace(cible) ? ouvrir.apply(window, arguments) : null;
  }
  try {
    Object.defineProperty(window, 'open', {
      configurable: false,
      get: function () { return sansPopup; },
      set: function () {}
    });
  } catch (e) { window.open = sansPopup; }

  // Vrai si le clic doit être ignoré.
  function refuser(a) {
    if (!a || !nouvelleFenetre(a)) return false;
    if (a.hostname && a.hostname !== location.hostname) return true;
    a.target = '_self';
    return false;
  }
  window.addEventListener('click', function (e) {
    var a = e.target && e.target.closest ? e.target.closest('a[href]') : null;
    if (refuser(a)) e.preventDefault();
  }, true);
  // Liens créés par script, jamais ajoutés à la page : pas d'évènement ci-dessus.
  var cliquer = HTMLElement.prototype.click;
  HTMLAnchorElement.prototype.click = function () {
    if (!refuser(this)) cliquer.call(this);
  };
})();
''';

  /// Pour `contentBlockers` (mode natif).
  static List<ContentBlocker> reglesNatives() => motifs
      .map((m) => ContentBlocker(
          trigger: ContentBlockerTrigger(urlFilter: m),
          action: ContentBlockerAction(type: ContentBlockerActionType.BLOCK)))
      .toList();
}
