import 'package:flutter/material.dart';

/// Couleurs des perles du logo (animes · dramas · live action).
/// À rapprocher des constantes de `Logo_UniStream.dart` à la fusion de `logo-splash` : une seule source.
const Color perlePeche = Color(0xFFFFC2A6);
const Color perleMenthe = Color(0xFF9FEBD3);
const Color perleBeurre = Color(0xFFFFE596);

/// Icône de l'assistant : la « bulle à perles » (décidée le 11/12). Une bulle de conversation dont les
/// points de saisie sont les trois perles du logo, qui montent comme sur le U.
///
/// [monochrome] : contour et perles d'une seule couleur ([couleur], sinon celle de l'IconTheme), pour
/// les raccourcis Android et les endroits où la couleur n'est pas permise.
/// À poser sur un fond sombre ou clair neutre, jamais sur l'indigo de la marque.
class IconeAssistant extends StatelessWidget {
  final double taille;
  final bool monochrome;
  final Color? couleur;
  const IconeAssistant({super.key, this.taille = 24, this.monochrome = false, this.couleur});

  @override
  Widget build(BuildContext context) => SizedBox.square(
        dimension: taille,
        child: CustomPaint(
          painter: _PeintreBulle(
            monochrome: monochrome,
            couleur: couleur ?? IconTheme.of(context).color ?? Theme.of(context).colorScheme.onSurface,
          ),
        ),
      );
}

class _PeintreBulle extends CustomPainter {
  final bool monochrome;
  final Color couleur;
  const _PeintreBulle({required this.monochrome, required this.couleur});

  static const _degradeDebut = Color(0xFF6B7BE0);
  static const _degradeFin = Color(0xFFA07BFF);

  /// La bulle dans un repère de 24 × 24 (même tracé que le SVG de la maquette).
  static Path _bulle() {
    const r = Radius.circular(5);
    return Path()
      ..moveTo(7, 3)
      ..lineTo(17, 3)
      ..arcToPoint(const Offset(22, 8), radius: r)
      ..lineTo(22, 13)
      ..arcToPoint(const Offset(17, 18), radius: r)
      ..lineTo(10.5, 18)
      ..lineTo(6, 21.5)
      ..lineTo(6, 18.4)
      ..arcToPoint(const Offset(2, 13.5), radius: r)
      ..lineTo(2, 8)
      ..arcToPoint(const Offset(7, 3), radius: r)
      ..close();
  }

  static const _perles = [(Offset(7.5, 12.6), perlePeche), (Offset(12, 10.9), perleMenthe), (Offset(16.5, 9.2), perleBeurre)];

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24, size.height / 24);
    final bulle = _bulle();
    if (monochrome) {
      canvas.drawPath(
          bulle,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.8
            ..strokeJoin = StrokeJoin.round
            ..color = couleur);
      for (final (centre, _) in _perles) {
        canvas.drawCircle(centre, 1.6, Paint()..color = couleur);
      }
      return;
    }
    canvas.drawPath(
        bulle,
        Paint()
          ..shader = const LinearGradient(
                  begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [_degradeDebut, _degradeFin])
              .createShader(const Rect.fromLTWH(2, 3, 20, 18.5)));
    for (final (centre, teinte) in _perles) {
      canvas.drawCircle(centre, 1.7, Paint()..color = teinte);
    }
  }

  @override
  bool shouldRepaint(_PeintreBulle o) => o.monochrome != monochrome || o.couleur != couleur;
}
