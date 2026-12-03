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

  /// La WebView sait bloquer des adresses (`contentBlockers` : publicités) :
  /// Android, iOS et macOS. Ailleurs, `ContentBlockerActionType.BLOCK` n'a
  /// pas de valeur et le simple fait de le lire lève une erreur.
  static bool get bloqueursContenu =>
      !kIsWeb &&
      (_p == TargetPlatform.android ||
          _p == TargetPlatform.iOS ||
          _p == TargetPlatform.macOS);

  /// La WebView indique si une navigation vise la page principale ou une
  /// iframe (`NavigationAction.isForMainFrame`). Faux sur Linux (module WPE
  /// en bêta) : les iframes des lecteurs y sont annoncées comme la page
  /// principale, et notre filtre les bloquait.
  static bool get cadreNavigationFiable =>
      !kIsWeb && _p != TargetPlatform.linux;

  /// La fenêtre de l'appli peut passer en plein écran (window_manager).
  static bool get fenetre => bureau;
}
