import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lottie/lottie.dart';
import 'package:unistream/Views/MainWrapper.dart';

/// Écran d'ouverture : l'animation Lottie, puis l'appli en fondu.
///
/// Remplace le package `animated_splash_screen` (abandonné) : sa dépendance
/// `page_transition` ne compile plus avec les versions récentes de Flutter
/// (`CupertinoPageTransitionsBuilder` a quitté la bibliothèque material).
class AnimatedSplashScreenWidget extends StatefulWidget {
  const AnimatedSplashScreenWidget({super.key});

  /// Durée d'affichage de l'animation, comme avant (3 s).
  static const Duration duree = Duration(milliseconds: 3000);

  @override
  State<AnimatedSplashScreenWidget> createState() => _AnimatedSplashScreenWidgetState();
}

class _AnimatedSplashScreenWidgetState extends State<AnimatedSplashScreenWidget>
    with SingleTickerProviderStateMixin {
  late final AnimationController _apparition = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 600),
  )..forward();

  Timer? _minuteur;

  @override
  void initState() {
    super.initState();
    _minuteur = Timer(AnimatedSplashScreenWidget.duree, _ouvrirAppli);
  }

  void _ouvrirAppli() {
    if (!mounted) return;
    Navigator.of(context).pushReplacement(PageRouteBuilder<void>(
      transitionDuration: const Duration(milliseconds: 400),
      pageBuilder: (_, __, ___) => const MainWrapper(),
      transitionsBuilder: (_, animation, __, child) =>
          FadeTransition(opacity: animation, child: child),
    ));
  }

  @override
  void dispose() {
    _minuteur?.cancel();
    _apparition.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.surface,
      body: Center(
        child: FadeTransition(
          opacity: _apparition,
          child: SizedBox.square(
            dimension: 300,
            child: Lottie.asset("assets/SplashSCreen UniStream.json"),
          ),
        ),
      ),
    );
  }
}
