import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:unistream/Services/Features/Assistant/Narration.dart';

/// Lit des phrases à voix haute, une à la fois, avec la synthèse vocale du système (flutter_tts).
/// File d'attente maison plutôt que celle du moteur : elle se comporte pareil partout et se vide
/// d'un coup quand on coupe la parole.
class LecteurVocal {
  final FlutterTts _tts = FlutterTts();
  final List<String> _file = [];
  bool _pret = false;
  bool _boucle = false;
  int _generation = 0; // un arrêt invalide la lecture en cours

  /// Vrai pendant que la voix parle : le bouton haut-parleur devient « Stop ».
  final ValueNotifier<bool> parle = ValueNotifier(false);

  Future<void> _preparer() async {
    if (_pret) return;
    _pret = true;
    try {
      await _tts.awaitSpeakCompletion(true);
      final langues = (await _tts.getLanguages as List?)?.map((e) => '$e').toList() ?? const [];
      final fr = langues.firstWhere((l) => l.toLowerCase().replaceAll('_', '-') == 'fr-fr',
          orElse: () => langues.firstWhere((l) => l.toLowerCase().startsWith('fr'), orElse: () => 'fr-FR'));
      await _tts.setLanguage(fr);
      debugPrint('[Voix] synthèse prête, langue $fr');
    } catch (e) {
      debugPrint('[Voix] synthèse : réglages impossibles ($e)');
    }
  }

  /// Ajoute une phrase à la file ; la lecture démarre si elle ne tournait pas.
  void dire(String phrase) {
    if (phrase.trim().isEmpty) return;
    _file.add(phrase);
    if (!_boucle) unawaited(_lire());
  }

  Future<void> _lire() async {
    _boucle = true;
    final generation = _generation;
    await _preparer();
    parle.value = true;
    while (_file.isNotEmpty && generation == _generation) {
      final p = _file.removeAt(0);
      try {
        await _tts.speak(p);
      } catch (e) {
        debugPrint('[Voix] lecture impossible : $e');
        break;
      }
    }
    // une boucle coupée par arreter() ne touche plus à rien : une nouvelle a peut-être déjà démarré
    if (generation == _generation) {
      parle.value = false;
      _boucle = false;
    }
  }

  /// Coupe la parole tout de suite et vide la file (nouvelle question, micro, Arrêter, sortie d'écran).
  Future<void> arreter() async {
    _generation++;
    _file.clear();
    _boucle = false;
    parle.value = false;
    try {
      await _tts.stop();
    } catch (_) {}
  }

  void dispose() {
    unawaited(arreter());
    parle.dispose();
  }
}

/// Réglage « Lire les réponses à voix haute » (Outils), gardé dans shared_preferences.
class ReglageLecture {
  static const _cle = 'assistant_lecture';
  static final ValueNotifier<LectureReponses> mode = ValueNotifier(LectureReponses.quandJeParle);
  static bool _charge = false;

  static Future<void> charger() async {
    if (_charge) return;
    _charge = true;
    try {
      final nom = (await SharedPreferences.getInstance()).getString(_cle);
      mode.value = LectureReponses.values.firstWhere((m) => m.name == nom, orElse: () => LectureReponses.quandJeParle);
    } catch (_) {}
  }

  static Future<void> choisir(LectureReponses m) async {
    mode.value = m;
    try {
      await (await SharedPreferences.getInstance()).setString(_cle, m.name);
    } catch (_) {}
  }

  static String libelle(LectureReponses m) => switch (m) {
        LectureReponses.quandJeParle => 'Quand je parle',
        LectureReponses.toujours => 'Toujours',
        LectureReponses.jamais => 'Jamais',
      };
}
