import 'package:flutter/services.dart';

/// Ce qu'une touche demande à l'écran de lecture.
enum ActionLecture { retour, pleinEcran, precedent, suivant }

/// Raccourcis clavier de l'écran de lecture (PC), en logique pure.
///
/// Choisis pour ne pas gêner les lecteurs des sites : pas de lettre seule
/// (« F » ou « K » appartiennent déjà aux lecteurs vidéo), pas de flèche
/// seule (avance et recul dans la vidéo).
///
/// | Touche              | Action                                  |
/// |---------------------|-----------------------------------------|
/// | Échap, Alt + ←      | Retour (sort d'abord du plein écran)    |
/// | F11                 | Plein écran de la fenêtre               |
/// | Maj + N, ⏭ (média)  | Épisode suivant                         |
/// | Maj + P, ⏮ (média)  | Épisode précédent                       |
class RaccourcisLecture {
  RaccourcisLecture._();

  static ActionLecture? action(LogicalKeyboardKey touche,
      {bool maj = false, bool alt = false, bool ctrl = false}) {
    if (ctrl) return null;
    if (touche == LogicalKeyboardKey.escape ||
        touche == LogicalKeyboardKey.browserBack ||
        touche == LogicalKeyboardKey.goBack ||
        (alt && touche == LogicalKeyboardKey.arrowLeft)) {
      return ActionLecture.retour;
    }
    if (alt) return null;
    if (touche == LogicalKeyboardKey.f11) return ActionLecture.pleinEcran;
    if (touche == LogicalKeyboardKey.mediaTrackNext ||
        (maj && touche == LogicalKeyboardKey.keyN)) {
      return ActionLecture.suivant;
    }
    if (touche == LogicalKeyboardKey.mediaTrackPrevious ||
        (maj && touche == LogicalKeyboardKey.keyP)) {
      return ActionLecture.precedent;
    }
    return null;
  }
}
