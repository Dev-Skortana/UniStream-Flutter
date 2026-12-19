import 'dart:math' as math;

/// Seuils de mise en page selon la largeur disponible (en pixels logiques),
/// d'après les classes de largeur de Material 3.
///
/// | Largeur     | Exemple                                   | Navigation        |
/// |-------------|-------------------------------------------|-------------------|
/// | < 600       | téléphone en portrait                     | barre du bas      |
/// | 600 à 839   | tablette en portrait, téléphone en paysage| rail latéral      |
/// | ≥ 840       | tablette en paysage, PC, téléviseur       | rail latéral      |
class MiseEnPage {
  MiseEnPage._();

  static const double moyenne = 600;
  static const double large = 840;

  /// Rail de navigation à gauche plutôt que barre en bas : sur un écran
  /// large, la barre du bas étire trois boutons sur toute la largeur et prend
  /// de la hauteur à la vidéo et aux affiches.
  static bool navigationLaterale(double largeur) => largeur >= moyenne;

  /// Rail avec libellés à côté des icônes (place suffisante).
  static bool railEtendu(double largeur) => largeur >= 1200;

  /// Marge de chaque côté d'une page en une colonne : 16 sur téléphone ; au-delà de [contenu], ce qu'il faut pour
  /// la centrer. Une marge plutôt qu'une largeur limitée : la page entière défile à la molette, marges comprises.
  static double marge(double largeur, {double contenu = large}) => math.max(16, (largeur - contenu) / 2);
}
