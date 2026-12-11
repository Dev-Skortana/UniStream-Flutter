import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// Couleur dominante de chaque affiche, pour teinter ombres et dégradés.
///
/// Une seule fois par affiche et par lancement : le résultat est gardé en mémoire, et les appels
/// simultanés pour la même affiche partagent le même calcul.
///
/// 12/12 : ColorScheme.fromImageProvider (quantification de 128 couleurs) faisait geler l'Accueil
/// du Mi TV Stick au démarrage, jusqu'à l'ANR : des dizaines d'affiches calculées en même temps sur le
/// fil de l'interface, qui est aussi celui d'Android. Désormais :
/// - l'image est réduite à 24 px de large par le moteur (décodage hors du fil Dart) ;
/// - la couleur sort d'un histogramme de teintes sur ~800 pixels (une fraction de milliseconde) ;
/// - une affiche à la fois, avec une pause entre deux : l'interface garde la main.
///
/// Piste si c'est encore trop lent : stocker la couleur en base au téléchargement de l'affiche.
class CouleursAffiches {
  static final Map<String, Future<Color?>> _cache = {};

  static Future<Color?> de(String chemin) {
    if (chemin.isEmpty) return Future.value(null);
    return _cache.putIfAbsent(chemin, () => _enFile(() => _calculer(chemin)));
  }

  /// Valeur déjà connue, sans attendre (null si pas encore calculée).
  static Color? immediate(String chemin) => _connues[chemin];
  static final Map<String, Color?> _connues = {};

  // Une affiche à la fois : la suivante attend que la précédente soit finie.
  static Future<void> _dernier = Future.value();
  static Future<T> _enFile<T>(Future<T> Function() tache) {
    final resultat = _dernier.then((_) => tache());
    _dernier = resultat.then((_) => Future<void>.delayed(const Duration(milliseconds: 16)),
        onError: (_) {});
    return resultat;
  }

  static Future<Color?> _calculer(String chemin) async {
    try {
      final fichier = File(chemin);
      if (!await fichier.exists()) return _connues[chemin] = null;
      final codec = await ui.instantiateImageCodec(await fichier.readAsBytes(), targetWidth: 24);
      final image = (await codec.getNextFrame()).image;
      final pixels = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      image.dispose();
      codec.dispose();
      final dominante = pixels == null ? null : couleurDominante(pixels.buffer.asUint8List());
      if (dominante == null) return _connues[chemin] = null;
      // primary d'un schéma clair tiré de la dominante : teinte saturée de ton moyen,
      // lisible comme lueur sur fond sombre comme sur fond clair (même rendu qu'avant).
      return _connues[chemin] =
          ColorScheme.fromSeed(seedColor: dominante, brightness: Brightness.light).primary;
    } catch (_) {
      return _connues[chemin] = null;
    }
  }

  /// Couleur dominante de pixels RGBA (logique pure, testée) : histogramme de 24 teintes pondéré par
  /// la saturation ; les gris, noirs, blancs et pixels transparents ne votent pas. Moyenne des pixels
  /// de la teinte gagnante. null pour une image sans couleur (noir et blanc).
  @visibleForTesting
  static Color? couleurDominante(Uint8List rgba) {
    const cases = 24;
    final poids = List<double>.filled(cases, 0);
    final r = List<double>.filled(cases, 0), v = List<double>.filled(cases, 0), b = List<double>.filled(cases, 0);
    for (var i = 0; i + 3 < rgba.length; i += 4) {
      if (rgba[i + 3] < 128) continue;
      final hsv = HSVColor.fromColor(Color.fromARGB(255, rgba[i], rgba[i + 1], rgba[i + 2]));
      if (hsv.saturation < 0.2 || hsv.value < 0.15 || hsv.value > 0.97) continue;
      final c = (hsv.hue / 360 * cases).floor() % cases;
      final w = hsv.saturation * hsv.value;
      poids[c] += w;
      r[c] += rgba[i] * w;
      v[c] += rgba[i + 1] * w;
      b[c] += rgba[i + 2] * w;
    }
    var meilleure = -1;
    for (var c = 0; c < cases; c++) {
      if (poids[c] > 0 && (meilleure < 0 || poids[c] > poids[meilleure])) meilleure = c;
    }
    if (meilleure < 0) return null;
    final w = poids[meilleure];
    return Color.fromARGB(255, (r[meilleure] / w).round(), (v[meilleure] / w).round(), (b[meilleure] / w).round());
  }

  /// Ombres d'une vignette : une ombre courte neutre pour le relief,
  /// une ombre diffuse de la couleur de l'affiche pour la lueur.
  static List<BoxShadow> ombres(Color? teinte, Brightness luminosite,
      {double force = 1}) {
    final sombre = luminosite == Brightness.dark;
    final lueur = (teinte ?? (sombre ? Colors.black : const Color(0xFF1B1B21)))
        .withValues(alpha: (sombre ? 0.7 : 0.45) * force);
    return [
      BoxShadow(
        color: Colors.black.withValues(alpha: sombre ? 0.45 : 0.12),
        blurRadius: 4,
        offset: const Offset(0, 2),
      ),
      BoxShadow(
        color: lueur,
        blurRadius: 22 * force,
        offset: Offset(0, 10 * force),
        spreadRadius: -8,
      ),
    ];
  }
}
