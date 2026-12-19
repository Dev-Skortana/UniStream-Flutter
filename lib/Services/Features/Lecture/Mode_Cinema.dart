import 'dart:convert';

/// Mode cinéma de l'écran de lecture : la page du site est masquée, seul son
/// lecteur vidéo (iframe ou <video>) reste, en grand. Les boutons du site qui
/// changent de lecteur (« Lecteur 1 », « Uqload »…) sont repris dans l'appli.
///
/// Chaîne de décision : sélecteurs fournis par le serveur → heuristique
/// (le plus grand lecteur, les boutons qui ressemblent à des lecteurs) →
/// page complète. Les traces [Cinéma] disent quel chemin a servi.

/// Sélecteurs CSS propres à un site, fournis par le serveur (facultatifs).
class SelecteursLecture {
  /// Le lecteur vidéo (« iframe#player »).
  final String? lecteur;

  /// Les boutons qui changent de lecteur (« .server-list li »), ou les
  /// `<option>` d'un menu de lecteurs (« select.host-select option »).
  final String? boutons;

  /// Le bloc à montrer tant que le lecteur n'existe pas encore, bouton ▶
  /// du site compris (« #player-container ») : sur certains sites, l'iframe
  /// n'est créée qu'après un appui sur ce bouton.
  final String? emplacement;

  const SelecteursLecture({this.lecteur, this.boutons, this.emplacement});

  static const aucun = SelecteursLecture();

  /// Champ `lecture` d'une source du serveur :
  /// `{"iframe": "…", "boutons": "…", "emplacement": "…"}`, chaque clé facultative.
  factory SelecteursLecture.depuisJson(Object? j) {
    if (j is! Map) return aucun;
    String? texte(Object? v) {
      final t = '${v ?? ''}'.trim();
      return t.isEmpty ? null : t;
    }

    return SelecteursLecture(
        lecteur: texte(j['iframe']),
        boutons: texte(j['boutons']),
        emplacement: texte(j['emplacement']));
  }

  bool get vide => lecteur == null && boutons == null && emplacement == null;

  Map<String, String?> versJson() =>
      {'iframe': lecteur, 'boutons': boutons, 'emplacement': emplacement};
}

/// Un bouton de lecteur trouvé sur la page.
class LecteurSite {
  final int index;
  final String libelle;
  final bool actif;
  const LecteurSite({required this.index, required this.libelle, this.actif = false});
}

/// Ce que le script renvoie à l'appli après sa recherche.
class EtatCinema {
  final bool trouve;

  /// « serveur » ou « heuristique » (null si rien trouvé).
  final String? chemin;
  final int largeur;
  final int hauteur;
  final List<LecteurSite> lecteurs;

  /// Temps depuis le début de la recherche.
  final int millisecondes;

  const EtatCinema(
      {required this.trouve,
      this.chemin,
      this.largeur = 0,
      this.hauteur = 0,
      this.lecteurs = const [],
      this.millisecondes = 0});

  /// Message du script (texte JSON) ; un message illisible vaut « rien trouvé ».
  factory EtatCinema.depuisMessage(Object? message) {
    try {
      final Object? j = message is String ? jsonDecode(message) : message;
      if (j is! Map) return const EtatCinema(trouve: false);
      int entier(Object? v) => v is num ? v.round() : int.tryParse('$v') ?? 0;
      final lecteurs = <LecteurSite>[
        for (final l in (j['lecteurs'] as List? ?? const []))
          if (l is Map && '${l['libelle'] ?? ''}'.trim().isNotEmpty)
            LecteurSite(
                index: entier(l['index']),
                libelle: '${l['libelle']}'.trim(),
                actif: l['actif'] == true),
      ];
      return EtatCinema(
        trouve: j['trouve'] == true,
        chemin: j['chemin'] as String?,
        largeur: entier(j['largeur']),
        hauteur: entier(j['hauteur']),
        lecteurs: lecteurs,
        millisecondes: entier(j['ms']),
      );
    } catch (_) {
      return const EtatCinema(trouve: false);
    }
  }

  /// « heuristique · lecteur 640×360 · 4 lecteurs · 2,1 s »
  String get resume {
    final s = (millisecondes / 1000).toStringAsFixed(1).replaceAll('.', ',');
    if (!trouve) return 'rien trouvé · $s s';
    return '$chemin · lecteur $largeur×$hauteur · ${lecteurs.length} lecteurs · $s s';
  }
}

/// Lecteur à essayer quand celui en cours ne démarre pas : le suivant de la
/// liste (en boucle), ou null s'il n'y en a pas d'autre.
int? lecteurSuivant(List<LecteurSite> lecteurs) {
  if (lecteurs.length < 2) return null;
  final i = lecteurs.indexWhere((l) => l.actif);
  return lecteurs[(i + 1) % lecteurs.length].index;
}

class ScriptsCinema {
  /// Nom du canal JavaScript → Flutter.
  static const canal = 'cinema';

  /// Injecté au tout début de chaque page : prépare les règles du mode cinéma.
  ///
  /// La page n'est JAMAIS masquée en CSS pendant la recherche : un lecteur
  /// qui démarre dans une page en `visibility: hidden` est mis au ralenti par
  /// le moteur et reste figé, même une fois révélé (constaté sur VoirAnime et
  /// VoirDrama). L'éclair du site complet est évité par l'écran d'attente de
  /// l'appli, posé PAR-DESSUS la WebView.
  static String debut({required bool cinema}) => '''
(function(){
  var css = "html.us-attente, html.us-cinema { background:#000 !important; }"
    + "html.us-cinema body { overflow:hidden !important; }"
    // le reste de la page s'efface (marqué par le script), jamais le lecteur ni ses parents
    + "html.us-cinema [data-us-masque] { visibility:hidden !important; }"
    + "html.us-cinema [data-us-lecteur] { visibility:visible !important; position:fixed !important;"
    + " top:0 !important; left:0 !important; right:auto !important; bottom:auto !important;"
    + " width:100vw !important; height:100vh !important; max-width:none !important; max-height:none !important;"
    + " margin:0 !important; border:0 !important; transform:none !important;"
    + " z-index:2147483647 !important; background:#000 !important; }";
  window.__usCinemaCss = css;
  window.__usModeCinema = ${cinema ? 'true' : 'false'};
  // WebView2 (Windows) lance ce script avant que le document existe
  // (document.documentElement est null) : les règles sont posées dès qu'il
  // apparaît. Sur Android, il existe déjà.
  function poser() {
    var racine = document.documentElement;
    if (!racine) return false;
    if (!document.getElementById('us-cinema-style')) {
      var style = document.createElement('style');
      style.id = 'us-cinema-style';
      style.textContent = css;
      (document.head || racine).appendChild(style);
    }
    if (window.__usModeCinema) racine.classList.add('us-attente');
    return true;
  }
  if (!poser()) {
    var obs = new MutationObserver(function () { if (poser()) obs.disconnect(); });
    obs.observe(document, { childList: true, subtree: true });
    document.addEventListener('DOMContentLoaded', poser);
  }
})();
''';

  /// Injecté à la fin du chargement du HTML : cherche le lecteur et ses
  /// boutons pendant quelques secondes (beaucoup de sites les ajoutent en
  /// JavaScript), applique le mode cinéma et prévient l'appli.
  static String fin(SelecteursLecture selecteurs) => '''
(function(){
  if (window.__usCinema) return;
  var CONF = ${jsonEncode(selecteurs.versJson())};
  var DUREE = 6000;
  var MOTS = /lecteur|serveur|server|servidor|player|uqload|vidoza|voe|dood|streamtape|filemoon|vidmoly|sibnet|sendvid|myvi|mixdrop|netu|upstream|lulu|smooth|veev|vidguard|streamwish|vudeo|fembed|hydrax|moon|\\bvk\\b|ok\\.ru/i;
  var html = document.documentElement;
  var debut = Date.now(), fin = debut + DUREE;
  var lecteur = null, chemin = null, groupe = [], dernier = '', actif = false, minuteur = null, observateur = null, veille = null, veilleServeur = null;

  // Le pont vers l'appli (window.flutter_inappwebview) peut arriver après ce
  // script (WebView2, Windows) : le dernier message est gardé et envoyé dès
  // que le pont est prêt, au lieu d'être perdu.
  var enAttente = null, relance = null;
  function pont() {
    var b = window.flutter_inappwebview;
    return b && typeof b.callHandler === 'function' ? b : null;
  }
  function vider() {
    var b = pont();
    if (!b || !enAttente) return !enAttente;
    var o = enAttente; enAttente = null;
    try { b.callHandler('$canal', JSON.stringify(o)); } catch (e) {}
    return true;
  }
  function envoyer(o) {
    enAttente = o;
    if (vider()) return;
    if (!relance) relance = setInterval(function () {
      if (vider()) { clearInterval(relance); relance = null; }
    }, 250);
  }
  window.addEventListener('flutterInAppWebViewPlatformReady', vider);
  function texte(el) { return (el.textContent || '').replace(/\\s+/g, ' ').trim(); }
  function taille(el) { var r = el.getBoundingClientRect(); return { l: Math.round(r.width), h: Math.round(r.height) }; }
  function affiche(el) { var s = getComputedStyle(el); return s.display !== 'none'; }

  // Un vrai lecteur : la plus grande iframe ou <video> au format vidéo
  // (1,3 à 2,6 de large pour 1 de haut : une pub 300×250 ne passe pas),
  // dans toute la page ou dans [racine].
  function lecteurReel(racine) {
    var meilleur = null, aire = 0, c = (racine || document).querySelectorAll('iframe, video');
    for (var i = 0; i < c.length; i++) {
      var t = taille(c[i]);
      if (t.l < 200 || t.h < 110 || !affiche(c[i])) continue;
      var format = t.l / t.h;
      if (format < 1.3 || format > 2.6) continue;
      if (t.l * t.h > aire) { aire = t.l * t.h; meilleur = c[i]; }
    }
    return meilleur;
  }

  // Emplacement d'un lecteur chargé au clic (JustStream : une affiche et un
  // bouton play, l'iframe n'arrive qu'après) : le bloc le plus profond dont
  // l'id ou la classe évoque un lecteur, hors pubs, listes et commandes.
  var NOM_LECTEUR = /player|lecteur|video|iframe/i;
  var NOM_EXCLU = /over|under|\bads?\b|pub|banner|popup|modal|list|menu|nav|control|tabs?\b|thumb|related|comment/i;
  function emplacement() {
    if (CONF.emplacement) {
      try { var e = document.querySelector(CONF.emplacement); if (e) return e; } catch (x) {}
    }
    var c = [], tous = document.querySelectorAll('[id],[class]');
    for (var i = 0; i < tous.length; i++) {
      var el = tous[i];
      if (el === document.body || el === html) continue;
      var nom = (el.id || '') + ' ' + (typeof el.className === 'string' ? el.className : '');
      if (!NOM_LECTEUR.test(nom) || NOM_EXCLU.test(nom)) continue;
      var t = taille(el);
      if (t.l < 200 || t.h < 110 || !affiche(el)) continue;
      c.push(el);
    }
    c = c.filter(function (el) { return !c.some(function (o) { return o !== el && el.contains(o); }); });
    var meilleur = null, aire = 0;
    c.forEach(function (el) { var t = taille(el); if (t.l * t.h > aire) { aire = t.l * t.h; meilleur = el; } });
    return meilleur;
  }

  // Efface tout sauf le chemin qui mène au lecteur : à chaque niveau, de
  // lui jusqu'à <body>, ses voisins sont masqués (menus fixés, bannières,
  // calques). Ses parents ne le sont jamais : un lecteur dans une page
  // masquée reste figé.
  function masquerAutour() {
    var anciens = document.querySelectorAll('[data-us-masque]');
    for (var i = 0; i < anciens.length; i++) anciens[i].removeAttribute('data-us-masque');
    if (!lecteur) return;
    for (var a = lecteur; a && a !== document.body && a !== html; a = a.parentElement) {
      var p = a.parentElement;
      if (!p) break;
      for (var c = p.firstElementChild; c; c = c.nextElementSibling) {
        if (c !== a && c.tagName !== 'SCRIPT' && c.tagName !== 'STYLE') c.setAttribute('data-us-masque', '1');
      }
    }
  }

  // Un <video> nu dans un lecteur maison (Anime-Ultime) : ses commandes sont
  // des voisins, donc masquées avec le reste. On lui rend les commandes du
  // navigateur : lecture, avance, sous-titres (<track>) et plein écran, qui
  // passe par onEnterFullscreen comme celui d'une iframe. Retirées en page
  // complète, où le site a les siennes.
  function rendreCommandes(el) {
    if (!el || el.tagName !== 'VIDEO' || el.controls) return;
    el.controls = true;
    el.setAttribute('data-us-commandes', '1');
  }
  function retirerCommandes() {
    var v = document.querySelectorAll('video[data-us-commandes]');
    for (var i = 0; i < v.length; i++) { v[i].controls = false; v[i].removeAttribute('data-us-commandes'); }
  }

  // L'emplacement cède sa place au lecteur que le site y a chargé.
  function promouvoir(reel, par) {
    if (lecteur) lecteur.removeAttribute('data-us-lecteur');
    lecteur = reel; chemin = par || 'heuristique';
    html.classList.add('us-cinema');
    html.classList.remove('us-attente');
    lecteur.setAttribute('data-us-lecteur', '1');
    rendreCommandes(lecteur);
    masquerAutour();
  }

  // Après la recherche, un emplacement reste surveillé SANS boucle : seul le
  // bloc qui le contient est observé, et seulement quand il change (clic sur
  // play). Toutes les WebView de l'appli partagent un même processus : une
  // page qui tourne en boucle ralentit aussi la collecte des liens.
  function surveillerEmplacement() {
    if (veille || !lecteur || chemin !== 'emplacement' || !window.MutationObserver) return;
    var zone = lecteur.parentElement || lecteur;
    veille = new MutationObserver(function () {
      if (!document.contains(lecteur)) {
        // le site a remplacé l'emplacement : courte nouvelle recherche
        finVeille(); lecteur = null; chercher(4000); return;
      }
      // le lecteur désigné par le serveur d'abord (créé après l'appui sur ▶)
      var srv = parServeur();
      if (srv && srv !== lecteur) { finVeille(); finVeilleServeur(); promouvoir(srv, 'serveur'); signaler(); return; }
      var reel = lecteurReel(zone);
      if (reel && reel !== lecteur) { finVeille(); promouvoir(reel); signaler(); }
    });
    veille.observe(zone, { childList: true, subtree: true, attributes: true, attributeFilter: ['src'] });
    setTimeout(finVeille, 600000);
  }
  function finVeille() { if (veille) { veille.disconnect(); veille = null; } }

  // Le lecteur désigné par le serveur, s'il est déjà dans la page.
  function parServeur() {
    if (!CONF.iframe) return null;
    try { return document.querySelector(CONF.iframe); } catch (x) { return null; }
  }

  function trouverLecteur() {
    var e = parServeur();
    if (e) return { el: e, chemin: 'serveur' };
    var reel = lecteurReel();
    if (reel) return { el: reel, chemin: 'heuristique' };
    var place = emplacement();
    return place ? { el: place, chemin: 'emplacement' } : null;
  }

  function estActif(el) {
    var sel = '.active,.is-active,.selected,.current,.on,[aria-selected="true"],[aria-pressed="true"]';
    return !!(el.matches(sel) || (el.parentElement && el.parentElement.matches(sel)));
  }

  // Boutons du serveur, sinon la plus grande famille de boutons qui
  // ressemblent à des lecteurs, sinon un <select> de lecteurs.
  function trouverBoutons() {
    if (CONF.boutons) {
      try {
        var b = document.querySelectorAll(CONF.boutons), l = [];
        for (var i = 0; i < b.length; i++) {
          // <option> d'un menu (VoirAnime) : un clic ne fait rien, on passe
          // par le menu (selectedIndex + événements input et change).
          if (b[i].tagName === 'OPTION') {
            var m = b[i].closest('select');
            if (m && b[i].text.trim()) l.push({ select: m, option: b[i] });
          } else if (texte(b[i])) l.push({ el: b[i] });
        }
        if (l.length) return l;
      } catch (x) {}
    }
    var sels = document.querySelectorAll('select');
    for (var s = 0; s < sels.length; s++) {
      var opts = [], o = sels[s].options;
      for (var k = 0; k < o.length; k++) if (MOTS.test(o[k].text) && o[k].text.length <= 40) opts.push({ select: sels[s], option: o[k] });
      if (opts.length >= 2) return opts;
    }
    var cand = [], tous = document.querySelectorAll('a, button, li, span, div, label');
    for (var j = 0; j < tous.length && cand.length < 300; j++) {
      var el = tous[j], t = texte(el);
      if (!t || t.length > 30 || !MOTS.test(t) || !affiche(el)) continue;
      cand.push(el);
    }
    // le plus « bas » seulement : pas un conteneur qui contient un autre candidat
    cand = cand.filter(function (el) { return !cand.some(function (o) { return o !== el && el.contains(o); }); });
    for (var niveau = 1; niveau <= 3; niveau++) {
      var familles = new Map();
      cand.forEach(function (el) {
        var a = el; for (var n = 0; n < niveau && a; n++) a = a.parentElement;
        if (!a) return;
        if (!familles.has(a)) familles.set(a, []);
        familles.get(a).push(el);
      });
      var mieux = [];
      familles.forEach(function (l) { if (l.length > mieux.length) mieux = l; });
      if (mieux.length >= 2) return mieux.slice(0, 12).map(function (el) { return { el: el }; });
    }
    return [];
  }

  function signaler() {
    var t = lecteur ? taille(lecteur) : { l: 0, h: 0 };
    var liste = groupe.map(function (g, i) {
      var libelle = g.option ? g.option.text : texte(g.el);
      var a = g.option ? g.select.selectedIndex === g.option.index : estActif(g.el);
      return { index: i, libelle: libelle.trim(), actif: a };
    });
    var etat = JSON.stringify({ trouve: !!lecteur, chemin: chemin, largeur: t.l, hauteur: t.h, lecteurs: liste });
    if (etat === dernier) return;
    dernier = etat;
    var o = JSON.parse(etat); o.ms = Date.now() - debut;
    envoyer(o);
  }

  function verifier() {
    if (!actif) return;
    if (lecteur && !document.contains(lecteur)) lecteur = null; // remplacé par le site
    // Le lecteur du serveur peut être inséré par le site après un premier
    // choix (Flemmix le crée en JavaScript) : il remplace alors tout autre.
    if (lecteur && chemin !== 'serveur') {
      var s = parServeur();
      if (s && s !== lecteur) promouvoir(s, 'serveur');
    }
    // Emplacement : dès que le site y charge son lecteur (après le clic sur
    // play), c'est ce lecteur qui passe en grand.
    if (lecteur && chemin === 'emplacement') {
      var reel = lecteurReel();
      if (reel && reel !== lecteur) promouvoir(reel);
    }
    if (!lecteur) {
      var r = trouverLecteur();
      if (r) {
        lecteur = r.el; chemin = r.chemin;
        lecteur.setAttribute('data-us-lecteur', '1');
        rendreCommandes(lecteur);
        html.classList.add('us-cinema');
        html.classList.remove('us-attente');
      }
    }
    groupe = trouverBoutons();
    if (lecteur) { masquerAutour(); signaler(); }
    if (Date.now() >= fin) arreter();
  }

  function arreter() {
    if (observateur) { observateur.disconnect(); observateur = null; }
    if (minuteur) { clearInterval(minuteur); minuteur = null; }
    if (!lecteur && actif) {
      // rien trouvé : la page s'affiche en entier
      html.classList.remove('us-attente');
      envoyer({ trouve: false, ms: Date.now() - debut });
    }
    // le clic sur play peut tarder : veille légère sur l'emplacement
    if (actif) surveillerEmplacement();
    if (actif) attendreServeur();
  }

  // Sélecteur du serveur pas encore trouvé à la fin de la recherche : on
  // l'attend encore 60 s au plus, en ne réagissant qu'aux changements de la
  // page (pas de boucle), puis on abandonne.
  function attendreServeur() {
    if (veilleServeur || !CONF.iframe || chemin === 'serveur' || !window.MutationObserver) return;
    var attente = null;
    veilleServeur = new MutationObserver(function () {
      if (attente) return;
      attente = setTimeout(function () {
        attente = null;
        var s = parServeur();
        if (s && s !== lecteur) { finVeille(); finVeilleServeur(); promouvoir(s, 'serveur'); signaler(); }
      }, 250);
    });
    veilleServeur.observe(html, { childList: true, subtree: true });
    setTimeout(finVeilleServeur, 60000);
  }
  function finVeilleServeur() { if (veilleServeur) { veilleServeur.disconnect(); veilleServeur = null; } }

  function chercher(duree) {
    actif = true;
    fin = Date.now() + (duree || DUREE);
    if (!minuteur) minuteur = setInterval(verifier, 500);
    if (!observateur && window.MutationObserver) {
      var attente = null;
      observateur = new MutationObserver(function () {
        if (attente) return;
        attente = setTimeout(function () { attente = null; verifier(); }, 250);
      });
      observateur.observe(document.documentElement, { childList: true, subtree: true });
    }
    verifier();
  }

  window.__usCinema = {
    // Appui sur le bouton [i] du site, puis nouvelle recherche : le site
    // remplace souvent l'iframe du lecteur.
    choisir: function (i) {
      var g = groupe[i];
      if (!g) return false;
      if (g.option) {
        g.select.selectedIndex = g.option.index;
        g.select.dispatchEvent(new Event('input', { bubbles: true }));
        g.select.dispatchEvent(new Event('change', { bubbles: true }));
      } else {
        g.el.click();
      }
      dernier = '';
      chercher(4000);
      return true;
    },
    pageComplete: function () {
      actif = false;
      finVeille();
      arreter();
      html.classList.remove('us-cinema', 'us-attente');
      retirerCommandes();
      window.__usModeCinema = false;
    },
    cinema: function () {
      window.__usModeCinema = true;
      dernier = '';
      if (lecteur && document.contains(lecteur)) {
        actif = true; html.classList.add('us-cinema'); rendreCommandes(lecteur); signaler(); return;
      }
      lecteur = null;
      html.classList.add('us-attente');
      chercher(DUREE);
    }
  };

  // Règles du mode cinéma absentes (script de début lancé trop tôt) : posées ici.
  if (!document.getElementById('us-cinema-style') && window.__usCinemaCss) {
    var st = document.createElement('style');
    st.id = 'us-cinema-style';
    st.textContent = window.__usCinemaCss;
    (document.head || html).appendChild(st);
  }

  if (window.__usModeCinema) chercher(DUREE);
})();
''';
}

/// « LECTEUR  Moon » et « lecteur moon » désignent le même lecteur : on
/// compare sans casse, sans espaces ni ponctuation.
///
/// Les dates et heures du libellé sont ignorées : JustStream écrit
/// « Lien 1 : voe Add: 26-11-2026 11:34 HDTV », et la date d'ajout change
/// d'un épisode à l'autre ; sans cela, le lecteur retenu ne serait jamais
/// retrouvé à l'épisode suivant.
String cleLecteur(String libelle) => libelle
    .toLowerCase()
    .replaceAll(RegExp(r'\badd\s*:'), ' ')
    .replaceAll(RegExp(r'\b\d{1,4}[-/.]\d{1,2}[-/.]\d{2,4}\b'), ' ')
    .replaceAll(RegExp(r'\b\d{1,2}[:h]\d{2}\b'), ' ')
    .replaceAll(RegExp(r'[^a-z0-9àâäéèêëîïôöùûüç]'), '');

/// Lecteur retenu pour ce site, s'il est dans la page et n'est pas déjà
/// celui en cours ; sinon null (rien à faire).
int? lecteurARetenir(List<LecteurSite> lecteurs, String? retenu) {
  if (retenu == null || retenu.isEmpty) return null;
  for (final l in lecteurs) {
    if (cleLecteur(l.libelle) == retenu) return l.actif ? null : l.index;
  }
  return null;
}
