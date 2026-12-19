import 'package:flutter/material.dart';

/// Carte cliquable qui se voit quand elle a le focus : contour de la couleur
/// d'accent et léger grossissement.
///
/// Sert à la télécommande (Android TV) et au clavier (PC) : les flèches
/// déplacent le focus d'une affiche à l'autre, OK / Entrée ouvre la fiche.
/// Le contour n'apparaît qu'en navigation clavier ou télécommande
/// ([FocusHighlightMode.traditional]), jamais au toucher.
///
/// Remplace un `InkWell` dont le surlignage de focus, peint SOUS l'affiche,
/// restait invisible.
class CarteFocus extends StatefulWidget {
  final Widget child;
  final VoidCallback onTap;
  final BorderRadius rayon;
  final bool autofocus;

  /// Grossissement au focus (1 = aucun).
  final double grossissement;

  /// Contour au focus même hors navigation clavier (touches du clavier TV :
  /// le focus ne doit jamais devenir invisible).
  final bool contourToujours;

  /// Pour viser la carte (requestFocus) depuis l'écran qui la contient.
  final FocusNode? focusNode;

  const CarteFocus({
    super.key,
    required this.child,
    required this.onTap,
    this.rayon = const BorderRadius.all(Radius.circular(12)),
    this.autofocus = false,
    this.grossissement = 1.06,
    this.contourToujours = false,
    this.focusNode,
  });

  @override
  State<CarteFocus> createState() => _CarteFocusState();
}

class _CarteFocusState extends State<CarteFocus> {
  bool _focus = false;

  bool get _modeClavier =>
      FocusManager.instance.highlightMode == FocusHighlightMode.traditional;

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addHighlightModeListener(_changementMode);
  }

  @override
  void dispose() {
    FocusManager.instance.removeHighlightModeListener(_changementMode);
    super.dispose();
  }

  void _changementMode(FocusHighlightMode _) {
    if (mounted && _focus) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final bool visible = _focus && (_modeClavier || widget.contourToujours);
    final Color accent = Theme.of(context).colorScheme.primary;
    return AnimatedScale(
      scale: visible ? widget.grossissement : 1,
      duration: const Duration(milliseconds: 120),
      child: InkWell(
        onTap: widget.onTap,
        focusNode: widget.focusNode,
        autofocus: widget.autofocus,
        borderRadius: widget.rayon,
        focusColor: Colors.transparent,
        onFocusChange: (f) => setState(() => _focus = f),
        child: Container(
          foregroundDecoration: visible
              ? BoxDecoration(
                  borderRadius: widget.rayon,
                  border: Border.all(color: accent, width: 3),
                )
              : null,
          child: widget.child,
        ),
      ),
    );
  }
}
