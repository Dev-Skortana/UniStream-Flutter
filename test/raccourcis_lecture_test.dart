import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unistream/Services/Features/Lecture/Raccourcis_Lecture.dart';

void main() {
  ActionLecture? a(LogicalKeyboardKey k, {bool maj = false, bool alt = false, bool ctrl = false}) =>
      RaccourcisLecture.action(k, maj: maj, alt: alt, ctrl: ctrl);

  test('Échap, Alt + ← et Retour du navigateur : retour', () {
    expect(a(LogicalKeyboardKey.escape), ActionLecture.retour);
    expect(a(LogicalKeyboardKey.arrowLeft, alt: true), ActionLecture.retour);
    expect(a(LogicalKeyboardKey.browserBack), ActionLecture.retour);
  });

  test('F11 : plein écran ; F seul est laissé au lecteur du site', () {
    expect(a(LogicalKeyboardKey.f11), ActionLecture.pleinEcran);
    expect(a(LogicalKeyboardKey.keyF), isNull);
  });

  test('Maj + N / Maj + P et touches média : épisodes voisins', () {
    expect(a(LogicalKeyboardKey.keyN, maj: true), ActionLecture.suivant);
    expect(a(LogicalKeyboardKey.keyP, maj: true), ActionLecture.precedent);
    expect(a(LogicalKeyboardKey.mediaTrackNext), ActionLecture.suivant);
    expect(a(LogicalKeyboardKey.mediaTrackPrevious), ActionLecture.precedent);
  });

  test('lettres et flèches seules : rien (avance, recul, saisie dans la page)', () {
    expect(a(LogicalKeyboardKey.keyN), isNull);
    expect(a(LogicalKeyboardKey.keyP), isNull);
    expect(a(LogicalKeyboardKey.arrowLeft), isNull);
    expect(a(LogicalKeyboardKey.arrowRight), isNull);
    expect(a(LogicalKeyboardKey.space), isNull);
  });

  test('avec Ctrl : rien (copier, coller… restent à la page)', () {
    expect(a(LogicalKeyboardKey.keyN, maj: true, ctrl: true), isNull);
    expect(a(LogicalKeyboardKey.escape, ctrl: true), isNull);
  });
}
