import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';

enum EtatEcoute { pret, ecoute, termine, erreur }

/// Question à la voix : enveloppe de speech_to_text (reconnaissance vocale du système).
///
/// La voix n'est qu'une FAÇON DE SAISIR : elle produit un texte, que l'écran d'écoute fait relire puis
/// envoie comme une question tapée (avec `saisie: voix`). Rien d'autre dans l'assistant ne dépend d'elle.
class SaisieVocale {
  final SpeechToText _stt = SpeechToText();
  bool _initialise = false;
  String? _langue;

  final ValueNotifier<EtatEcoute> etat = ValueNotifier(EtatEcoute.pret);
  final ValueNotifier<String> texte = ValueNotifier('');
  /// Niveau sonore, de 0 à 1 : la jauge dit si le micro entend quelque chose.
  final ValueNotifier<double> niveau = ValueNotifier(0);
  final ValueNotifier<String?> erreur = ValueNotifier(null);

  /// Silence au bout duquel l'écoute s'arrête d'elle-même.
  static const pauseSilence = Duration(seconds: 3);
  static const dureeMax = Duration(seconds: 30);

  Future<void> demarrer() async {
    erreur.value = null;
    texte.value = '';
    niveau.value = 0;
    try {
      if (!_initialise) {
        _initialise = await _stt.initialize(onStatus: _surStatut, onError: _surErreur);
        if (!_initialise) {
          _echec('La reconnaissance vocale n\'est pas disponible (micro refusé ou service absent).');
          return;
        }
        _langue = choisirLangue(
          (await _stt.locales()).map((l) => l.localeId).toList(),
          (await _stt.systemLocale())?.localeId,
        );
        debugPrint('[Voix] reconnaissance prête, langue $_langue');
      }
      etat.value = EtatEcoute.ecoute;
      await _stt.listen(
        onResult: _surResultat,
        localeId: _langue,
        listenFor: dureeMax,
        pauseFor: pauseSilence,
        onSoundLevelChange: (n) => niveau.value = normaliserNiveau(n),
        listenOptions: SpeechListenOptions(partialResults: true, cancelOnError: true, listenMode: ListenMode.search),
      );
    } catch (e) {
      _echec('Écoute impossible : $e');
    }
  }

  /// Fin d'écoute demandée (toucher du micro) : le texte entendu est gardé.
  Future<void> arreter() async {
    if (_stt.isListening) await _stt.stop();
    if (etat.value == EtatEcoute.ecoute) etat.value = EtatEcoute.termine;
  }

  /// Fermeture de l'écran : rien n'est gardé.
  Future<void> annuler() async {
    if (_stt.isListening) await _stt.cancel();
  }

  void _surResultat(SpeechRecognitionResult r) {
    texte.value = r.recognizedWords;
    if (r.finalResult && etat.value == EtatEcoute.ecoute) etat.value = EtatEcoute.termine;
  }

  void _surStatut(String s) {
    // « done » / « notListening » : fin d'écoute (silence, durée max). Un texte vide n'est pas une question.
    if ((s == 'done' || s == 'notListening') && etat.value == EtatEcoute.ecoute) {
      etat.value = texte.value.trim().isEmpty ? EtatEcoute.pret : EtatEcoute.termine;
      niveau.value = 0;
    }
  }

  void _surErreur(SpeechRecognitionError e) {
    debugPrint('[Voix] erreur ${e.errorMsg} (permanente : ${e.permanent})');
    _echec(messageErreur(e.errorMsg));
  }

  void _echec(String message) {
    erreur.value = message;
    etat.value = EtatEcoute.erreur;
    niveau.value = 0;
  }

  void dispose() {
    unawaited(annuler());
    for (final n in [etat, texte, niveau, erreur]) {
      n.dispose();
    }
  }

  // ─── logique pure (testée) ────────────────────────────────────────────

  /// fr_FR si la reconnaissance l'a, sinon un autre français, sinon la langue du système.
  static String? choisirLangue(List<String> disponibles, String? systeme) {
    String norm(String s) => s.replaceAll('-', '_').toLowerCase();
    for (final l in disponibles) {
      if (norm(l) == 'fr_fr') return l;
    }
    for (final l in disponibles) {
      if (norm(l).startsWith('fr')) return l;
    }
    return systeme;
  }

  /// Le niveau rendu par Android va à peu près de -2 (silence) à 10 (voix forte) : ramené à 0..1.
  static double normaliserNiveau(double brut) => ((brut + 2) / 12).clamp(0.0, 1.0);

  /// Les codes d'erreur Android en phrases.
  static String messageErreur(String code) => switch (code) {
        'error_no_match' || 'error_speech_timeout' => 'Je n\'ai rien entendu. Réessaie en parlant près du micro.',
        'error_permission' || 'error_insufficient_permissions' => 'Le micro n\'est pas autorisé pour UniStream.',
        'error_network' || 'error_network_timeout' || 'error_server' =>
          'La reconnaissance vocale demande une connexion, qui ne répond pas.',
        'error_busy' => 'Le micro est déjà utilisé. Réessaie dans un instant.',
        _ => 'La reconnaissance vocale a échoué ($code).',
      };
}
