import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// « Revenir à l'écran précédent » demandé au clavier ou à la télécommande.
class RetourIntent extends Intent {
  const RetourIntent();
}

/// Échap, Retour du navigateur / de la souris et Alt + ← reviennent à l'écran
/// précédent dans toute l'appli (PC, émulateur, télécommande branchée en
/// clavier). Le bouton Retour d'Android le faisait déjà ; Échap, par défaut,
/// ne fermait que les menus et boîtes de dialogue.
///
/// L'écran de lecture garde sa propre gestion (il sort d'abord du plein
/// écran) : son gestionnaire clavier passe avant.
class RetourClavier extends StatelessWidget {
  final GlobalKey<NavigatorState> navigateur;
  final Widget child;

  const RetourClavier({super.key, required this.navigateur, required this.child});

  static const Map<ShortcutActivator, Intent> raccourcis = {
    SingleActivator(LogicalKeyboardKey.escape): RetourIntent(),
    SingleActivator(LogicalKeyboardKey.browserBack): RetourIntent(),
    SingleActivator(LogicalKeyboardKey.goBack): RetourIntent(),
    SingleActivator(LogicalKeyboardKey.arrowLeft, alt: true): RetourIntent(),
  };

  @override
  Widget build(BuildContext context) {
    return Shortcuts(
      shortcuts: raccourcis,
      child: Actions(
        actions: {
          // maybePop : ferme aussi une boîte de dialogue ou une feuille (ce
          // sont des routes) ; sur l'écran principal, ne fait rien.
          RetourIntent: CallbackAction<RetourIntent>(onInvoke: (_) {
            debugPrint('[Retour] touche Retour reçue par Flutter');
            navigateur.currentState?.maybePop();
            return null;
          }),
        },
        child: child,
      ),
    );
  }
}
