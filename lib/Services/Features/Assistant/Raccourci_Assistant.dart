import 'package:flutter/foundation.dart';
import 'package:quick_actions/quick_actions.dart';
import 'package:unistream/Services/Features/Plateforme/Capacites_Plateforme.dart';
import 'package:unistream/ViewModels/ViewModel_Assistant.dart';

/// Raccourci « Demander à l'assistant » sur l'icône de l'appli (appui long, Android et iOS).
/// Il suit [DisponibiliteAssistant] comme les autres entrées : présent quand l'assistant l'est.
class RaccourciAssistant {
  static const type = 'assistant';
  static const _actions = QuickActions();
  static bool _installe = false;

  /// [ouvrir] : ce que fait l'appli quand on touche le raccourci (ouvrir l'assistant, écoute lancée).
  static void installer(VoidCallback ouvrir) {
    if (!CapacitesPlateforme.raccourcisIcone || _installe) return;
    _installe = true;
    _actions.initialize((t) {
      debugPrint('[Assistant] raccourci de l\'icône : $t');
      if (t == type) ouvrir();
    });
    void suivre() {
      final items = DisponibiliteAssistant.disponible.value
          ? const [ShortcutItem(type: type, localizedTitle: 'Demander à l\'assistant')]
          : const <ShortcutItem>[];
      _actions.setShortcutItems(items).catchError((Object e) => debugPrint('[Assistant] raccourci : $e'));
    }

    DisponibiliteAssistant.disponible.addListener(suivre);
    suivre();
  }
}
