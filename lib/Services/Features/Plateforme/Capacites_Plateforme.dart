import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Ce que l'appli sait faire sur la plateforme où elle tourne.
///
/// Point de vérité unique : les écrans demandent une capacité
/// (« rechercheAppareil ? ») plutôt que de tester la plateforme
/// (`Platform.isWindows`) un peu partout.
///
/// Basé sur [defaultTargetPlatform] (et non `dart:io`) : les tests peuvent
/// simuler une plateforme avec `debugDefaultTargetPlatformOverride`.
class CapacitesPlateforme {
  CapacitesPlateforme._();

  static TargetPlatform get _p => defaultTargetPlatform;

  static bool _tv = false;

  /// Développement : `--dart-define=FORCER_TV=true` affiche l'appli comme sur une TV, sur n'importe
  /// quelle plateforme (PC : flèches, Entrée, Échap remplacent la télécommande). Jamais dans un build
  /// distribué : la valeur est figée à la compilation, fausse par défaut.
  static const bool tvForcee = bool.fromEnvironment('FORCER_TV');

  /// Android TV / Google TV (`FEATURE_LEANBACK`), lu une fois au démarrage par [detecterTv].
  /// Une TV reste « mobile » pour le reste (Android) : seule la saisie change.
  static bool get tv => tvForcee || (_tv && _p == TargetPlatform.android);

  /// À appeler dans main(), avant le premier écran. Sans réponse du canal natif : pas une TV.
  static Future<void> detecterTv() async {
    if (tvForcee) debugPrint('[Plateforme] TV forcée (FORCER_TV)');
    if (kIsWeb || _p != TargetPlatform.android) return;
    try {
      _tv = await const MethodChannel('unistream/plateforme').invokeMethod<bool>('estTv') ?? false;
    } catch (e) {
      debugPrint('[Plateforme] détection de la TV impossible : $e');
    }
    debugPrint('[Plateforme] TV : $_tv');
  }

  @visibleForTesting
  static set tvPourLesTests(bool v) => _tv = v;

  /// Téléphone ou tablette (Android, iOS).
  static bool get mobile =>
      !kIsWeb && (_p == TargetPlatform.android || _p == TargetPlatform.iOS);

  /// PC (Windows, Linux, macOS) : une fenêtre, un clavier, une souris.
  static bool get bureau =>
      !kIsWeb &&
      (_p == TargetPlatform.windows ||
          _p == TargetPlatform.linux ||
          _p == TargetPlatform.macOS);

  /// Recherche des liens sur l'appareil (WebView invisibles et packages
  /// `gathering_*`) et collecte « Enregistrements ». Mobile seulement :
  /// ailleurs, les liens viennent du serveur seul.
  static bool get rechercheAppareil => mobile;

  /// Onglet de navigateur intégré à l'appli (Chrome Custom Tabs, Safari) ;
  /// sinon, le navigateur par défaut du système.
  static bool get ongletNavigateur => mobile;

  /// Comment la WebView de lecture bloque les pubs.
  ///   - Linux, iOS, macOS : règles natives de WebKit (`contentBlockers`),
  ///     compilées une fois, sans aller-retour vers Dart. Sur Linux,
  ///     `shouldInterceptRequest` ne voit que les schémas personnalisés.
  ///   - Android, Windows : `shouldInterceptRequest`. Sur Android,
  ///     `contentBlockers` faisait une requête HEAD par ressource ; sur
  ///     Windows, `ContentBlockerActionType.BLOCK` n'existe pas.
  static ModeFiltrePub get filtrePub =>
      (_p == TargetPlatform.android || _p == TargetPlatform.windows)
          ? ModeFiltrePub.parRequete
          : ModeFiltrePub.natif;

  /// La WebView indique si une navigation vise la page principale ou une
  /// iframe (`NavigationAction.isForMainFrame`). Faux sur Linux (module WPE
  /// en bêta) : les iframes des lecteurs y sont annoncées comme la page
  /// principale, et notre filtre les bloquait.
  static bool get cadreNavigationFiable =>
      !kIsWeb && _p != TargetPlatform.linux;

  /// La WebView charge les pop-ups refusées DANS la page au lieu de les
  /// ignorer (module Linux, `javaScriptCanOpenWindowsAutomatically: false`) :
  /// chaque pub remplaçait le lecteur. Elles sont alors arrêtées à la source,
  /// par un script (`FiltrePub.scriptSansPopup`).
  static bool get popupsDansLaPage => !kIsWeb && _p == TargetPlatform.linux;

  /// La fenêtre de l'appli peut passer en plein écran (window_manager).
  static bool get fenetre => bureau;

  /// Question à la voix (speech_to_text : reconnaissance vocale du système).
  /// Pas sur Linux, que le package ne gère pas. Pas sur TV : le micro de la télécommande appartient à
  /// l'Assistant Google, une appli n'en reçoit pas le son (essai du 11/12 sur le Mi TV Stick).
  static bool get voixEntree => (mobile || bureau) && _p != TargetPlatform.linux && !tv;

  /// Réponse lue à voix haute (flutter_tts : synthèse vocale du système).
  /// Pas sur Linux non plus.
  static bool get voixSortie => (mobile || bureau) && _p != TargetPlatform.linux;

  /// Raccourci sur l'icône de l'appli (quick_actions : appui long, Android et iOS ; pas les lanceurs TV).
  static bool get raccourcisIcone => mobile && !tv;
}

/// Comment la WebView de lecture bloque les régies publicitaires
/// (voir [CapacitesPlateforme.filtrePub]).
enum ModeFiltrePub {
  /// Règles compilées par le moteur (`contentBlockers`).
  natif,

  /// Chaque requête passe par `FiltrePub.intercepter`
  /// (`shouldInterceptRequest`).
  parRequete,
}
