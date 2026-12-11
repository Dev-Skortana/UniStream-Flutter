import 'package:flutter/foundation.dart';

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

  /// La fenêtre de l'appli peut passer en plein écran (window_manager).
  static bool get fenetre => bureau;

  /// Question à la voix (speech_to_text : reconnaissance vocale du système).
  /// Pas sur Linux, que le package ne gère pas.
  static bool get voixEntree => (mobile || bureau) && _p != TargetPlatform.linux;

  /// Réponse lue à voix haute (flutter_tts : synthèse vocale du système).
  /// Pas sur Linux non plus.
  static bool get voixSortie => (mobile || bureau) && _p != TargetPlatform.linux;

  /// Raccourci sur l'icône de l'appli (quick_actions : appui long, Android et iOS).
  static bool get raccourcisIcone => mobile;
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
