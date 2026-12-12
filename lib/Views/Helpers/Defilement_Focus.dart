import 'package:flutter/widgets.dart';

/// Déplacement du focus aux flèches (télécommande, clavier) : la liste défile
/// en douceur jusqu'à l'élément qui reçoit le focus, au lieu d'y sauter.
///
/// Par défaut, Flutter appelle `Scrollable.ensureVisible` avec une durée
/// nulle : la rangée suivante de l'Accueil apparaît d'un coup. La politique
/// ci-dessous garde le même calcul (lecture dans l'ordre, défilement minimal)
/// et lui donne seulement une durée et une courbe.
///
/// Respecte le réglage d'accessibilité « supprimer les animations ».
class DefilementFocus {
  DefilementFocus._();

  static const Duration duree = Duration(milliseconds: 280);
  static const Curve courbe = Curves.easeOutCubic;

  /// Politique de parcours de toute l'appli (voir `MyApp.builder`).
  static FocusTraversalPolicy politique() =>
      ReadingOrderTraversalPolicy(requestFocusCallback: demander);

  static void demander(
    FocusNode noeud, {
    ScrollPositionAlignmentPolicy? alignmentPolicy,
    double? alignment,
    Duration? duration,
    Curve? curve,
  }) {
    final BuildContext? contexte = noeud.context;
    final bool sansAnimation = contexte != null &&
        (MediaQuery.maybeDisableAnimationsOf(contexte) ?? false);
    FocusTraversalPolicy.defaultTraversalRequestFocusCallback(
      noeud,
      alignmentPolicy: alignmentPolicy,
      alignment: alignment,
      duration: sansAnimation ? Duration.zero : (duration ?? duree),
      curve: curve ?? courbe,
    );
  }
}
