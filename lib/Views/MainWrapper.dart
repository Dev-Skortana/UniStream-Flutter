import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:unistream/Services/Features/Plateforme/Capacites_Plateforme.dart';
import 'package:unistream/Services/Features/Assistant/Lecteur_Vocal.dart';
import 'package:unistream/Services/Features/Assistant/Raccourci_Assistant.dart';
import 'package:unistream/ViewModels/ViewModel_Assistant.dart';
import 'package:unistream/Views/Helpers/Mise_En_Page.dart';
import 'package:unistream/Views/Templates/Bouton_Theme.dart';
import 'package:unistream/Views/Templates/Icone_Assistant.dart';
import 'package:unistream/Views/View_Accueil.dart';
import 'package:unistream/Views/View_Ajout_Oeuvre.dart';
import 'package:unistream/Views/View_Assistant.dart';
import 'package:unistream/Views/View_Bibliotheque.dart';
import 'package:unistream/Views/View_Outils.dart';

/// Écran racine : 3 onglets (Accueil · Bibliothèque · Outils).
/// Animer / Drama / Série / Film sont regroupés dans la Bibliothèque,
/// Enregistrements est dans Outils.
class MainWrapper extends StatefulWidget {
  const MainWrapper({super.key});

  @override
  State<MainWrapper> createState() => MainWrapperState();
}

class MainWrapperState extends State<MainWrapper> {
  int currentIndex = 0;

  /// Pour recharger l'Accueil et la grille après un ajout,
  /// une synchronisation ou une réinitialisation.
  final GlobalKey<ViewAccueilState> _cleAccueil = GlobalKey();
  final GlobalKey<ViewBibliothequeState> _cleBibliotheque = GlobalKey();

  static const List<String> _titres = ['UniStream', 'Bibliothèque', 'Outils'];

  /// Les trois onglets : (icône, icône choisie, libellé), communs à la barre
  /// du bas (téléphone) et au rail latéral (tablette, PC, téléviseur).
  static const List<(IconData, IconData, String)> _onglets = [
    (Icons.home_outlined, Icons.home, 'Accueil'),
    (Icons.grid_view_outlined, Icons.grid_view_rounded, 'Bibliothèque'),
    (Icons.handyman_outlined, Icons.handyman, 'Outils'),
  ];

  void _choisir(int index) => setState(() => currentIndex = index);

  void _rechargerBibliotheque() {
    _cleAccueil.currentState?.recharger();
    _cleBibliotheque.currentState?.recharger();
  }

  /// « Uni » + « Stream » dans la couleur d'accent, sur l'Accueil.
  Widget _titre(BuildContext context) {
    if (currentIndex != 0) {
      return Text(_titres[currentIndex], overflow: TextOverflow.ellipsis);
    }
    return Text.rich(TextSpan(children: [
      const TextSpan(text: 'Uni'),
      TextSpan(
          text: 'Stream',
          style: TextStyle(color: Theme.of(context).colorScheme.primary)),
    ]));
  }

  @override
  void initState() {
    super.initState();
    DisponibiliteAssistant.verifier();
    ReglageLecture.charger();
    // appui long sur l'icône de l'appli : l'assistant, écoute lancée
    RaccourciAssistant.installer(() {
      if (mounted) _ouvrir(const ViewAssistant(ecouter: true));
    });
  }

  Future<void> _ouvrir(Widget ecran) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => ecran));
    _rechargerBibliotheque();
    DisponibiliteAssistant.verifier();
  }

  DateTime _dernierRetour = DateTime.fromMillisecondsSinceEpoch(0);

  void _retourSurEcranPrincipal() {
    final DateTime maintenant = DateTime.now();
    if (maintenant.difference(_dernierRetour) < const Duration(seconds: 2)) {
      debugPrint('[Retour] écran principal : second appui, sortie de l\'appli');
      SystemNavigator.pop();
      return;
    }
    _dernierRetour = maintenant;
    debugPrint('[Retour] écran principal : premier appui, appli gardée');
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(
        content: Text('Appuie encore sur Retour pour quitter'),
        duration: Duration(seconds: 2),
      ));
  }

  @override
  Widget build(BuildContext context) {
    final couleurs = Theme.of(context).colorScheme;
    final surAccueil = currentIndex == 0;
    final double largeur = MediaQuery.sizeOf(context).width;
    final bool lateral = MiseEnPage.navigationLaterale(largeur);
    final Widget pages = IndexedStack(
      index: currentIndex,
      children: [
        // Pas de SafeArea : l'Accueil place lui-même son contenu sous la
        // barre (MediaQuery.paddingOf(context).top inclut sa hauteur).
        ViewAccueil(key: _cleAccueil),
        SafeArea(child: ViewBibliotheque(key: _cleBibliotheque)),
        SafeArea(
            child: ViewOutils(onBibliothequeModifiee: _rechargerBibliotheque)),
      ],
    );
    return PopScope(
      // TV : Retour sur l'écran principal ne quitte l'appli qu'au second
      // appui (2 s). Un Retour de trop (double livraison de la touche, ou
      // appui répété en sortant d'une fiche) ne ferme plus l'appli.
      canPop: !CapacitesPlateforme.tv,
      onPopInvokedWithResult: (bool sorti, Object? _) {
        if (!sorti) _retourSurEcranPrincipal();
      },
      child: Scaffold(
      // Sur l'Accueil, le dégradé de la vedette passe sous la barre du haut ;
      // la barre redevient opaque dès que la page défile.
      extendBodyBehindAppBar: surAccueil,
      appBar: AppBar(
        backgroundColor: surAccueil
            ? WidgetStateColor.resolveWith((etats) =>
                etats.contains(WidgetState.scrolledUnder)
                    ? couleurs.surface
                    : Colors.transparent)
            : null,
        // Un seul texte, qui se coupe proprement s'il manque de place
        // (l'ancienne Row « UniStream + onglet » débordait).
        title: _titre(context),
        actions: [
          IconButton(
            icon: const Icon(Icons.library_add_outlined),
            tooltip: 'Ajouter depuis le serveur',
            onPressed: () => _ouvrir(const ViewAjoutOeuvre()),
          ),
          // Synchronisation est dans Outils (décision du 11/12) : sa place va à l'assistant.
          ValueListenableBuilder<bool>(
            valueListenable: DisponibiliteAssistant.disponible,
            builder: (context, disponible, _) => disponible
                ? IconButton(
                    icon: const IconeAssistant(),
                    tooltip: 'Assistant',
                    onPressed: () => _ouvrir(const ViewAssistant()),
                  )
                : const SizedBox.shrink(),
          ),
          const BoutonTheme(),
        ],
      ),
      body: lateral
          ? Row(children: [
              // SafeArea : sur l'Accueil, le corps passe sous la barre du
              // haut ; le rail commence en dessous.
              SafeArea(
                right: false,
                child: NavigationRail(
                  selectedIndex: currentIndex,
                  onDestinationSelected: _choisir,
                  extended: MiseEnPage.railEtendu(largeur),
                  labelType: MiseEnPage.railEtendu(largeur)
                      ? NavigationRailLabelType.none
                      : NavigationRailLabelType.all,
                  groupAlignment: -1,
                  destinations: [
                    for (final (icone, choisie, libelle) in _onglets)
                      NavigationRailDestination(
                          icon: Icon(icone),
                          selectedIcon: Icon(choisie),
                          label: Text(libelle)),
                  ],
                ),
              ),
              const VerticalDivider(width: 1, thickness: 1),
              Expanded(child: pages),
            ])
          : pages,
      bottomNavigationBar: lateral
          ? null
          : NavigationBar(
              selectedIndex: currentIndex,
              onDestinationSelected: _choisir,
              destinations: [
                for (final (icone, choisie, libelle) in _onglets)
                  NavigationDestination(
                      icon: Icon(icone),
                      selectedIcon: Icon(choisie),
                      label: libelle),
              ],
            ),
    ),
    );
  }
}
