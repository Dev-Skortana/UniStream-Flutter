import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:unistream/Services/Features/Plateforme/Capacites_Plateforme.dart';
import 'package:unistream/Services/Features/Plateforme/Clavier_Tv.dart';
import 'package:unistream/Views/Templates/Carte_Focus.dart';

/// Un champ de saisie utilisable à la télécommande.
///
/// Hors TV : [champ] tel quel. Sur TV : le champ s'affiche à l'identique
/// mais ne prend jamais le focus (donc ni clavier du système, ni flèches
/// capturées par le curseur) ; il devient une carte qu'on atteint au D-pad,
/// et OK ouvre le clavier de l'appli ([ClavierTvFeuille]).
///
/// [controleur] doit être celui du champ : le texte tapé s'y écrit, le champ
/// l'affiche. [onChanged] remplace le `onChanged` du champ (changer le texte
/// par programme ne l'appelle pas), [onValider] son `onSubmitted`.
class SaisieTv extends StatelessWidget {
  final TextEditingController controleur;
  final Widget champ;

  /// Rappel du champ dans le clavier (« Rechercher un titre »).
  final String titre;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onValider;

  /// Libellé de la touche de validation.
  final String libelleValider;
  final bool actif;
  final bool autofocus;
  final BorderRadius rayon;

  const SaisieTv({
    super.key,
    required this.controleur,
    required this.champ,
    required this.titre,
    this.onChanged,
    this.onValider,
    this.libelleValider = 'Valider',
    this.actif = true,
    this.autofocus = false,
    this.rayon = const BorderRadius.all(Radius.circular(12)),
  });

  @override
  Widget build(BuildContext context) {
    if (!CapacitesPlateforme.tv) return champ;
    return CarteFocus(
      grossissement: 1,
      rayon: rayon,
      autofocus: autofocus,
      onTap: () {
        if (actif) _ouvrir(context);
      },
      child: ExcludeFocus(child: IgnorePointer(child: champ)),
    );
  }

  Future<void> _ouvrir(BuildContext context) async {
    final bool valide = await ouvrirClavierTv(context,
        controleur: controleur, titre: titre, onChanged: onChanged, libelleValider: libelleValider);
    if (valide) onValider?.call(controleur.text);
  }
}

/// Ouvre le clavier de l'appli ([ClavierTvFeuille]) sur [controleur].
/// Rend true si l'utilisateur a validé, false s'il a fermé (Retour).
Future<bool> ouvrirClavierTv(
  BuildContext context, {
  required TextEditingController controleur,
  required String titre,
  ValueChanged<String>? onChanged,
  String libelleValider = 'Valider',
}) async {
  final bool? valide = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: false,
    // Material 3 limite une feuille à 640 px : trop étroit pour la rangée
    // de commandes (environ 700 px).
    constraints: const BoxConstraints(maxWidth: 760),
    builder: (_) => ClavierTvFeuille(
      controleur: controleur,
      titre: titre,
      onChanged: onChanged,
      libelleValider: libelleValider,
    ),
  );
  return valide == true;
}

/// Le clavier de l'appli sur TV : aperçu du texte, grille de touches,
/// rangée de commandes. Retour ferme sans valider (le texte tapé reste).
class ClavierTvFeuille extends StatefulWidget {
  final TextEditingController controleur;
  final String titre;
  final ValueChanged<String>? onChanged;
  final String libelleValider;

  const ClavierTvFeuille({
    super.key,
    required this.controleur,
    required this.titre,
    this.onChanged,
    this.libelleValider = 'Valider',
  });

  @override
  State<ClavierTvFeuille> createState() => _ClavierTvFeuilleState();
}

class _ClavierTvFeuilleState extends State<ClavierTvFeuille> {
  bool _accents = false;
  bool _majuscules = false;

  /// Le focus ne quitte jamais la feuille : s'il part ailleurs (écran du
  /// dessous qui se reconstruit, nœud détruit), il est rendu à la dernière
  /// touche visitée.
  final FocusScopeNode _zone = FocusScopeNode(debugLabel: 'clavier TV');
  FocusNode? _derniere;
  bool _aEuFocus = false; // pas de garde avant le premier focus (autofocus)

  /// L'écran du dessous (filtre de la Bibliothèque) n'est prévenu qu'une
  /// fois la frappe arrêtée : chaque lettre reconstruisait toute la grille,
  /// trop lourd pour le stick.
  Timer? _attente;
  static const Duration _delaiFiltre = Duration(milliseconds: 350);

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addListener(_surveillerFocus);
    FocusManager.instance.addHighlightModeListener(_surveillerMode);
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_surveillerFocus);
    FocusManager.instance.removeHighlightModeListener(_surveillerMode);
    // Texte final transmis tout de suite, même si la frappe vient de finir.
    if (_attente?.isActive ?? false) {
      _attente!.cancel();
      widget.onChanged?.call(widget.controleur.text);
    }
    _zone.dispose();
    super.dispose();
  }

  void _surveillerMode(FocusHighlightMode mode) =>
      debugPrint('[Clavier] mode de surlignage : ${mode.name}');

  void _surveillerFocus() {
    if (!mounted) return;
    final FocusNode? f = FocusManager.instance.primaryFocus;
    if (_zone.hasFocus) {
      _aEuFocus = true;
      if (f != null && f != _zone && f != _derniere) {
        _derniere = f;
        // Position de la touche : dit où le focus se trouve à l'écran.
        debugPrint('[Clavier] focus sur la touche en ${f.rect.center.dx.round()},${f.rect.center.dy.round()}');
      }
      return;
    }
    if (!_aEuFocus) return;
    // Feuille en train de se fermer : rien à reprendre.
    if (!(ModalRoute.of(context)?.isCurrent ?? false)) return;
    debugPrint('[Clavier] focus parti hors du clavier (${f?.debugLabel ?? f?.toString() ?? 'aucun'}), repris');
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _zone.hasFocus) return;
      final FocusNode? cible = _derniere;
      if (cible != null && cible.context != null && cible.canRequestFocus) {
        cible.requestFocus();
      } else {
        _zone.requestFocus();
      }
    });
  }

  void _changer(String Function(String) edition) {
    final String avant = widget.controleur.text;
    final String apres = edition(avant);
    if (apres == avant) return;
    widget.controleur.value = TextEditingValue(
      text: apres,
      selection: TextSelection.collapsed(offset: apres.length),
    );
    if (widget.onChanged == null) return;
    _attente?.cancel();
    _attente = Timer(_delaiFiltre, () => widget.onChanged?.call(widget.controleur.text));
  }

  /// Le filtre en attente part avant la validation (ordre : saisir, puis
  /// valider, comme avec le clavier du système).
  void _valider() {
    if (_attente?.isActive ?? false) {
      _attente!.cancel();
      widget.onChanged?.call(widget.controleur.text);
    }
    Navigator.of(context).pop(true);
  }

  /// Un vrai clavier branché à la TV écrit aussi (rare, mais gratuit).
  /// OK, Entrée, Espace et les flèches restent aux touches à l'écran.
  KeyEventResult _clavierPhysique(FocusNode _, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) return KeyEventResult.ignored;
    final LogicalKeyboardKey k = event.logicalKey;
    // Retour ferme la feuille ici même, sans dépendre du reste de l'appli.
    if (k == LogicalKeyboardKey.goBack ||
        k == LogicalKeyboardKey.escape ||
        k == LogicalKeyboardKey.browserBack) {
      Navigator.of(context).maybePop();
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.backspace) {
      _changer(ClavierTv.effacer);
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.space ||
        k == LogicalKeyboardKey.enter ||
        k == LogicalKeyboardKey.numpadEnter ||
        k == LogicalKeyboardKey.select) {
      return KeyEventResult.ignored;
    }
    final String? c = ClavierTv.caractereImprimable(event.character);
    if (c == null) return KeyEventResult.ignored;
    _changer((t) => ClavierTv.ajouter(t, c));
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme c = Theme.of(context).colorScheme;
    final TextTheme tt = Theme.of(context).textTheme;
    final List<List<String>> page =
        ClavierTv.page(accents: _accents, majuscules: _majuscules);
    return FocusScope(
      node: _zone,
      // canRequestFocus false : ce Focus ne sert qu'à écouter les touches.
      // Focusable, il couvrait toute la feuille et les flèches pouvaient s'y
      // poser (son centre était « la touche la plus proche » à droite des
      // touches du milieu) : contour invisible, plus aucune touche atteinte.
      child: Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: _clavierPhysique,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _apercu(c, tt),
              const SizedBox(height: 14),
              for (int l = 0; l < page.length; l++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (int i = 0; i < page[l].length; i++)
                        _Touche(
                          libelle: page[l][i],
                          // 1re touche au focus à l'ouverture
                          autofocus: l == 0 && i == 0,
                          onTap: () {
                            final String t = page[l][i];
                            _changer((s) => ClavierTv.ajouter(s, t));
                          },
                        ),
                    ],
                  ),
                ),
              const SizedBox(height: 4),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _Touche(
                    icone: Icons.keyboard_capslock_rounded,
                    libelle: 'Maj',
                    largeur: 84,
                    actif: _majuscules,
                    onTap: () => setState(() => _majuscules = !_majuscules),
                  ),
                  _Touche(
                    libelle: _accents ? 'abc' : 'àé&',
                    largeur: 84,
                    onTap: () => setState(() => _accents = !_accents),
                  ),
                  _Touche(
                    icone: Icons.space_bar_rounded,
                    libelle: 'Espace',
                    largeur: 168,
                    onTap: () => _changer(ClavierTv.espace),
                  ),
                  _Touche(
                    icone: Icons.backspace_outlined,
                    libelle: 'Effacer',
                    largeur: 96,
                    onTap: () => _changer(ClavierTv.effacer),
                  ),
                  _Touche(
                    libelle: 'Tout effacer',
                    largeur: 112,
                    onTap: () => _changer((_) => ''),
                  ),
                  _Touche(
                    icone: Icons.check_rounded,
                    libelle: widget.libelleValider,
                    largeur: 120,
                    principal: true,
                    onTap: _valider,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      ),
    );
  }

  Widget _apercu(ColorScheme c, TextTheme tt) {
    return ListenableBuilder(
      listenable: widget.controleur,
      builder: (context, _) {
        final String texte = widget.controleur.text;
        return Container(
          width: 640,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: c.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(widget.titre,
                  style: tt.labelMedium?.copyWith(color: c.onSurfaceVariant)),
              const SizedBox(height: 4),
              Text(
                // « ▏ » : où s'écrira la prochaine lettre
                texte.isEmpty ? '▏' : '$texte▏',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: tt.titleMedium,
              ),
            ],
          ),
        );
      },
    );
  }
}

class _Touche extends StatelessWidget {
  final String libelle;
  final IconData? icone;
  final double largeur;
  final bool autofocus;
  final bool actif;
  final bool principal;
  final VoidCallback onTap;

  const _Touche({
    required this.libelle,
    required this.onTap,
    this.icone,
    this.largeur = 52,
    this.autofocus = false,
    this.actif = false,
    this.principal = false,
  });

  @override
  Widget build(BuildContext context) {
    final ColorScheme c = Theme.of(context).colorScheme;
    final Color fond = principal
        ? c.primary
        : actif
            ? c.secondaryContainer
            : c.surfaceContainerHighest;
    final Color texte = principal
        ? c.onPrimary
        : actif
            ? c.onSecondaryContainer
            : c.onSurface;
    const BorderRadius rayon = BorderRadius.all(Radius.circular(10));
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 3),
      child: CarteFocus(
        rayon: rayon,
        autofocus: autofocus,
        grossissement: 1.1,
        contourToujours: true,
        onTap: onTap,
        child: Container(
          width: largeur,
          height: 46,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          decoration: BoxDecoration(color: fond, borderRadius: rayon),
          // FittedBox : le libellé rétrécit plutôt que de déborder (texte
          // agrandi dans l'accessibilité, police plus large).
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: icone != null && largeur >= 84
              ? Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(icone, size: 18, color: texte),
                  const SizedBox(width: 6),
                  Text(libelle, style: TextStyle(color: texte, fontWeight: FontWeight.w600)),
                ])
              : Text(libelle,
                  style: TextStyle(color: texte, fontSize: 18, fontWeight: FontWeight.w600)),
          ),
        ),
      ),
    );
  }
}
