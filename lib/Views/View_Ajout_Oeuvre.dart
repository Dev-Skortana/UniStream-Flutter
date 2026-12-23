import 'package:flutter/material.dart';
import 'package:unistream/Views/Helpers/Defilement_Focus.dart';
import 'package:unistream/Views/Helpers/Mise_En_Page.dart';
import 'package:unistream/Views/Templates/Bouton_Theme.dart';
import 'package:unistream/Views/Templates/Rangee_Puces.dart';
import 'package:unistream/Views/Templates/Image_Repli.dart';
import 'package:unistream/Views/Templates/Recherche_Sites_Widgets.dart';
import 'package:unistream/Views/Templates/Saisie_Tv.dart';
import 'package:gathering_datas_videos_from_web/gathering_datas_videos_from_web.dart';
import 'package:unistream/Models/Ajout_Oeuvre.dart';
import 'package:unistream/Services/Features/Plateforme/Capacites_Plateforme.dart';
import 'package:unistream/Services/Features/Recherche/Presentation_Recherche.dart';
import 'package:unistream/Services/Features/Recherche/Source_Recherche.dart';
import 'package:unistream/ViewModels/ViewModel_Ajout_Oeuvre.dart';

/// Écran « Ajouter » : rechercher une œuvre dans l'index et, s'il est pauvre, sur les sites ; choisir la version
/// (site, VF/VOSTFR), vérifier ce qui sera ajouté, puis l'ajouter. Une seule liste, d'où que viennent les œuvres.
/// Toute la logique est dans ViewmodelAjoutOeuvre.
class ViewAjoutOeuvre extends StatefulWidget {
  /// Recherche lancée à l'ouverture (bouton « Ajouter » de l'assistant) ; l'utilisateur choisit
  /// ensuite la version et confirme, comme d'habitude.
  final String? rechercheInitiale;
  const ViewAjoutOeuvre({super.key, this.rechercheInitiale});

  @override
  State<ViewAjoutOeuvre> createState() => ViewAjoutOeuvreState();
}

class ViewAjoutOeuvreState extends State<ViewAjoutOeuvre> {
  late final Future<ViewmodelAjoutOeuvre> _viewmodel;
  ViewmodelAjoutOeuvre? _vm;
  final _recherche = TextEditingController();
  final _titre = TextEditingController();
  String? _cleAffichee; // version dont le titre est dans _titre

  // TV : écran « Introuvable », focus donné d'office une fois par recherche (maquette TV3)
  final _focusReessai = FocusNode(debugLabel: 'Réessayer');
  final _focusAutreTitre = FocusNode(debugLabel: 'Chercher un autre titre');
  String? _introuvableFocalise;
  final _defilement = ScrollController();

  // Rangée « œuvres trouvées sur les sites » : ouverte ou repliée, choisi à chaque nouvelle recherche
  String? _trouveesPour;
  bool _trouveesOuvertes = true;
  int _nbCartes = 0;

  static const Map<EnumerationFulltypeVideo, String> _libelles = {
    EnumerationFulltypeVideo.Film_Film: 'Film',
    EnumerationFulltypeVideo.Film_Anime: 'Film d\'animation',
    EnumerationFulltypeVideo.Film_Drama: 'Film (drama)',
    EnumerationFulltypeVideo.Serie_Serie: 'Série',
    EnumerationFulltypeVideo.Serie_Anime: 'Série animée',
    EnumerationFulltypeVideo.Serie_Drama: 'Série (drama)',
  };

  @override
  void initState() {
    super.initState();
    _viewmodel = ViewmodelAjoutOeuvre.create();
    _viewmodel.then((vm) {
      _vm = vm;
      vm.message.addListener(() => _afficherMessage(vm));
      final q = widget.rechercheInitiale?.trim();
      if (q != null && q.isNotEmpty) {
        _recherche.text = q;
        vm.valider(q);
      }
    });
  }

  @override
  void dispose() {
    _vm?.dispose();
    _recherche.dispose();
    _titre.dispose();
    _focusReessai.dispose();
    _focusAutreTitre.dispose();
    _defilement.dispose();
    super.dispose();
  }

  void _afficherMessage(ViewmodelAjoutOeuvre vm) {
    final m = vm.message.value;
    if (m == null || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m), duration: const Duration(seconds: 6)));
    vm.message.value = null;
  }

  /// Retour (geste, touche, télécommande) : ferme d'abord l'aperçu, puis, sur TV, arrête la recherche sur les
  /// sites en cours (maquette TV : Retour annule) ; sinon quitte l'écran.
  void _retour() {
    final vm = _vm;
    if (vm != null && vm.apercu.value != null && !vm.occupe.value) {
      vm.fermerApercu();
    } else if (vm != null && CapacitesPlateforme.tv && vm.sites.enCours) {
      debugPrint('[Retour] ajout : recherche sur les sites arrêtée');
      vm.sites.annuler();
    } else {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (dejaFait, _) {
        if (!dejaFait) _retour();
      },
      child: _ecran(context),
    );
  }

  Widget _ecran(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Ajouter une œuvre'),
        actions: const [BoutonTheme()],
      ),
      body: FutureBuilder<ViewmodelAjoutOeuvre>(
        future: _viewmodel,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError || snapshot.data == null) {
            return Center(child: Text('Impossible d\'ouvrir l\'ajout : ${snapshot.error}'));
          }
          final vm = snapshot.data!;
          return ListenableBuilder(
            listenable: Listenable.merge([
              vm.occupe, vm.chercheEnCours, vm.etape, vm.erreur, vm.intitule, vm.groupes, vm.bibliotheque,
              vm.filtres, vm.apercu, vm.peutRelier, vm.languesApprises, vm.saisieIndex,
              vm.sites.saisieValidee, vm.sites.etat, vm.sites.refus, vm.sites.reessaiPossibleA,
              DisponibiliteRecherche.disponible,
              _recherche, // bouton « effacer » : visible dès qu'il y a du texte
            ]),
            builder: (context, _) => _contenu(context, vm),
          );
        },
      ),
    );
  }

  /// Sur PC, tablette et TV, la page reste une colonne centrée au lieu de s'étirer.
  double _marge(BuildContext context) => MiseEnPage.marge(MediaQuery.sizeOf(context).width);

  Widget _contenu(BuildContext context, ViewmodelAjoutOeuvre vm) {
    final occupe = vm.occupe.value;
    final marge = _marge(context);
    final a = vm.apercu.value;
    if (a == null) _cleAffichee = null;
    if (a != null && a.version.cle != _cleAffichee) {
      _cleAffichee = a.version.cle;
      _titre.text = a.titre;
    }
    return Column(children: [
      Padding(
        padding: EdgeInsets.fromLTRB(marge, 12, marge, 0),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (!vm.apiConfiguree)
            const ListTile(
              leading: Icon(Icons.settings_outlined),
              title: Text('API non configurée'),
              subtitle: Text('Ajoute UNISTREAM_API_URL et UNISTREAM_API_CLE dans config.json'),
            ),
          // la saisie n'est jamais bloquée par une recherche en cours (seulement par une lecture ou un ajout)
          SaisieTv(
            controleur: _recherche,
            titre: 'Titre à chercher',
            libelleValider: 'Chercher',
            actif: !occupe,
            onChanged: vm.saisir,
            onValider: vm.valider,
            rayon: BorderRadius.circular(16),
            champ: TextField(
            controller: _recherche,
            enabled: !occupe,
            textInputAction: TextInputAction.search,
            onChanged: vm.saisir,
            onSubmitted: vm.valider,
            decoration: InputDecoration(
              hintText: 'Titre à chercher',
              filled: true,
              fillColor: Theme.of(context).colorScheme.surfaceContainer,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
              prefixIcon: const Icon(Icons.search),
              suffixIcon: _recherche.text.isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.clear),
                      tooltip: 'Effacer (revenir aux nouveautés)',
                      onPressed: () {
                        _recherche.clear();
                        vm.saisir('');
                      }),
            ),
          ),
          ),
        ]),
      ),
      const SizedBox(height: 4),
      // bord à bord, comme dans la Bibliothèque : la rangée défile sous les marges
      _filtres(vm, occupe, marge),
      SizedBox(height: 4, child: vm.chercheEnCours.value ? const LinearProgressIndicator() : null),
      if (vm.erreur.value != null)
        ListTile(
            dense: true,
            leading: Icon(Icons.error_outline, color: Theme.of(context).colorScheme.error),
            title: Text(vm.erreur.value!, style: TextStyle(color: Theme.of(context).colorScheme.error))),
      if (occupe) ListTile(dense: true, leading: const CircularProgressIndicator(), title: Text(vm.etape.value ?? '')),
      if (a != null)
        Expanded(child: ListView(
                padding: EdgeInsets.symmetric(horizontal: marge, vertical: 16),
                children: [_apercu(context, vm, a, occupe)]))
      else ...[
        _intitule(context, vm),
        Expanded(child: _liste(context, vm, occupe)),
        if (vm.proposerSites) _lienSites(context, vm),
      ],
    ]);
  }

  /// Langue │ format │ famille, sur une rangée qui défile, comme dans la
  /// Bibliothèque. Dès qu'un filtre est actif, « n filtres ✕ » s'affiche en
  /// tête : visible même si les puces cochées sont hors de l'écran.
  /// Une langue ou une catégorie inconnue reste affichée (voir FiltresAjout).
  Widget _filtres(ViewmodelAjoutOeuvre vm, bool occupe, double marge) {
    final f = vm.filtres.value;
    final int n = f.langues.length + f.categories.length + f.familles.length;
    Widget puce(String libelle, bool choisi, VoidCallback action) => FilterChip(
        label: Text(libelle), selected: choisi, onSelected: occupe ? null : (_) => action());
    return RangeePuces(marge: marge, children: [
      if (n > 0)
        InputChip(
          label: Text(n == 1 ? '1 filtre' : '$n filtres'),
          onDeleted: occupe ? null : vm.effacerFiltres,
          deleteButtonTooltipMessage: 'Retirer les filtres',
          shape: const StadiumBorder(),
          backgroundColor: Theme.of(context).colorScheme.secondaryContainer,
          side: BorderSide.none,
        ),
      puce('VF', f.langues.contains('vf'), () => vm.basculerLangue('vf')),
      puce('VOSTFR', f.langues.contains('vostfr'), () => vm.basculerLangue('vostfr')),
      const SeparateurPuces(),
      puce('Séries', f.categories.contains('Serie'), () => vm.basculerCategorie('Serie')),
      puce('Films', f.categories.contains('Film'), () => vm.basculerCategorie('Film')),
      const SeparateurPuces(),
      puce('Anime', f.familles.contains('Anime'), () => vm.basculerFamille('Anime')),
      puce('Drama', f.familles.contains('Drama'), () => vm.basculerFamille('Drama')),
      puce(familleLiveAction, f.familles.contains(familleLiveAction),
          () => vm.basculerFamille(familleLiveAction)),
    ]);
  }

  /// « Résultats pour « dandadan » ». Pendant qu'une recherche sur les sites est affichée, le champ peut dire autre
  /// chose : l'écran rappelle alors de quelle saisie viennent les résultats, et propose de valider la nouvelle.
  Widget _intitule(BuildContext context, ViewmodelAjoutOeuvre vm) {
    final texte = vm.intitule.value;
    if (texte == null) return const SizedBox.shrink();
    final nouvelle = _recherche.text.trim();
    final modifiee = nouvelle.isNotEmpty && vm.sites.saisieModifiee(nouvelle);
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: _marge(context), vertical: 4),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Text(texte,
              style: Theme.of(context)
                  .textTheme
                  .labelLarge
                  ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant)),
          if (modifiee)
            TextButton(onPressed: () => vm.valider(nouvelle), child: Text('Valider pour chercher « $nouvelle »')),
        ]),
      ),
    );
  }

  /// Écran A : l'index a répondu, mais ce n'est peut-être pas l'œuvre cherchée.
  Widget _lienSites(BuildContext context, ViewmodelAjoutOeuvre vm) {
    final c = Theme.of(context).colorScheme;
    return SafeArea(
      top: false,
      child: Container(
        margin: EdgeInsets.symmetric(horizontal: _marge(context)),
        decoration: BoxDecoration(border: Border(top: BorderSide(color: c.outlineVariant))),
        child: Row(children: [
          Expanded(
            child: Text('Pas ce que tu cherches ?',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(color: c.onSurfaceVariant)),
          ),
          TextButton.icon(
            onPressed: vm.chercherSurLesSites,
            icon: const Icon(Icons.language, size: 18),
            label: const Text('Chercher sur les sites'),
          ),
        ]),
      ),
    );
  }

  /// Une seule liste : l'état de la recherche sur les sites, puis les œuvres. L'état fait partie de la liste
  /// (et défile avec elle) : en paysage, clavier ouvert, il ne resterait sinon aucune place pour les résultats.
  Widget _liste(BuildContext context, ViewmodelAjoutOeuvre vm, bool occupe) {
    final groupes = vm.resultats;
    final etat = vm.sites.etat.value;
    final refus = vm.sites.refus.value;
    final introuvable = PresentationRecherche.introuvable(etat, vm.meilleurScoreIndex);
    final nouvelles = PresentationRecherche.versionsNouvelles(vm.groupes.value, etat);
    if (introuvable && CapacitesPlateforme.tv && _introuvableFocalise != etat!.saisie) {
      _introuvableFocalise = etat.saisie;
      final noeud = etat.injoignables > 0 ? _focusReessai : _focusAutreTitre;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && noeud.context != null) noeud.requestFocus();
      });
    }
    // Chaque élément porte une clé : sur TV, une œuvre trouvée sur les sites s'insère EN TÊTE de liste ; sans
    // clé, la liste réutiliserait les éléments par position et le focus passerait d'une œuvre à une autre.
    final elements = <Widget>[
      if (refus != null) KeyedSubtree(key: const ValueKey('refus'), child: _refus(context, refus)),
      if (etat != null)
        if (!etat.terminee)
          ProgressionSites(
              key: const ValueKey('etat'),
              etat: etat,
              saisieModifiee: vm.sites.saisieModifiee(_recherche.text),
              onAnnuler: vm.sites.annuler)
        else if (introuvable)
          IntrouvableSites(
              key: const ValueKey('etat'),
              etat: etat,
              focusReessai: _focusReessai,
              focusAutreTitre: _focusAutreTitre,
              suggestions: groupes.isNotEmpty,
              reessaiPossibleA: vm.sites.reessaiPossibleA.value,
              onReessayer: vm.sites.reessayer,
              onChercher: (titre) {
                _recherche.text = titre;
                vm.valider(titre);
              })
        else
          ResumeSites(
              key: const ValueKey('etat'),
              etat: etat,
              legendePoint: PresentationRecherche.legendePoint(groupes, nouvelles),
              index: vm.groupes.value,
              reessaiPossibleA: vm.sites.reessaiPossibleA.value,
              onReessayer: vm.sites.reessayer,
              onRelancer: () => vm.sites.chercher(etat.saisie)),
      if (etat != null && !etat.terminee && etat.fiches.isEmpty) const CarteAttendue(key: ValueKey('attendue')),
    ];
    // Les correspondances partielles (milieu / fin de mot) arrivent du serveur APRÈS les autres : un simple
    // intertitre les sépare, sans rien déplacer de ce qui est au-dessus.
    final premierePartielle = groupes.indexWhere((g) => g.partielle && !g.trouveeSurSites);
    final nbTrouvees = groupes.where((g) => g.trouveeSurSites).length;
    if (etat != null && _trouveesPour != etat.saisie) {
      _trouveesPour = etat.saisie;
      _trouveesOuvertes = PresentationRecherche.trouveesOuvertesParDefaut(vm.meilleurScoreIndex);
    }
    if (nbTrouvees > 0) {
      elements.add(EnTeteTrouvees(
          key: const ValueKey('trouvees'),
          nombre: nbTrouvees,
          ouverte: _trouveesOuvertes,
          onBascule: () => setState(() => _trouveesOuvertes = !_trouveesOuvertes)));
    }
    final cles = <int>{};
    for (final (i, g) in groupes.indexed) {
      if (g.trouveeSurSites && !_trouveesOuvertes) continue;
      if (i == premierePartielle) {
        elements.add(KeyedSubtree(
            key: const ValueKey('intertitre'),
            child: _intertitre(context, 'Autres correspondances (${groupes.length - i})')));
      }
      // une même œuvre ne fait qu'une carte ; par prudence, une clé en double reçoit sa position
      final cle = cles.add(g.idOeuvre) ? 'oeuvre:${g.idOeuvre}' : 'oeuvre:${g.idOeuvre}:$i';
      elements.add(KeyedSubtree(key: ValueKey(cle), child: _groupe(context, vm, g, occupe, nouvelles)));
    }
    if (groupes.isEmpty && !introuvable && (etat == null || etat.terminee)) {
      elements.add(KeyedSubtree(key: const ValueKey('vide'), child: _vide(vm)));
    }
    if (groupes.length != _nbCartes) {
      _nbCartes = groupes.length;
      if (CapacitesPlateforme.tv) WidgetsBinding.instance.addPostFrameCallback((_) => _garderFocusVisible());
    }
    // ListView à enfants (et non .separated) : sa liste retrouve un enfant par sa clé quand il change de place
    return ListView(
      controller: _defilement,
      padding: EdgeInsets.fromLTRB(_marge(context), 4, _marge(context), 6),
      children: [
        for (final e in elements)
          KeyedSubtree(key: e.key, child: Padding(padding: const EdgeInsets.only(bottom: 10), child: e)),
      ],
    );
  }

  /// TV : une carte insérée au-dessus pousse vers le bas la puce qui a le focus ; la liste défile juste assez
  /// pour qu'elle reste à l'écran (le focus, lui, ne bouge pas).
  void _garderFocusVisible() {
    final contexte = FocusManager.instance.primaryFocus?.context;
    if (!mounted || contexte == null || Scrollable.maybeOf(contexte)?.widget.controller != _defilement) return;
    Scrollable.ensureVisible(contexte,
        duration: DefilementFocus.duree,
        curve: DefilementFocus.courbe,
        alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd);
  }

  Widget _vide(ViewmodelAjoutOeuvre vm) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 48),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(vm.chercheEnCours.value ? 'Recherche…' : 'Aucune œuvre ne correspond.', textAlign: TextAlign.center),
          // une liste vide à cause des filtres doit le dire, sinon on croit que le serveur n'a rien
          if (vm.filtres.value.actifs && !vm.chercheEnCours.value)
            TextButton(onPressed: vm.effacerFiltres, child: const Text('Effacer les filtres')),
        ]),
      );

  Widget _refus(BuildContext context, String texte) {
    final couleurs = couleursMuet(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(color: couleurs.fond, borderRadius: BorderRadius.circular(14)),
      child: Text('Recherche sur les sites impossible. $texte',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(color: couleurs.texte)),
    );
  }

  Widget _intertitre(BuildContext context, String texte) => Padding(
        padding: const EdgeInsets.fromLTRB(0, 8, 0, 0),
        child: Row(children: [
          Text(texte, style: Theme.of(context).textTheme.labelMedium?.copyWith(color: Theme.of(context).hintColor)),
          const SizedBox(width: 8),
          const Expanded(child: Divider()),
        ]),
      );

  /// Une œuvre, ses versions en puces : un seul toucher pour choisir (✓ = déjà dans la bibliothèque).
  Widget _groupe(BuildContext context, ViewmodelAjoutOeuvre vm, GroupeOeuvre g, bool occupe, Set<String> nouvelles) {
    final c = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    // la version qui fournit l'affiche fournit aussi son Referer (sa fiche)
    final avecAffiche = g.versions.where((v) => v.urlPoster != null).firstOrNull;
    final affiche = avecAffiche?.urlPoster;
    final secours = g.versions.map((v) => v.afficheSecours).whereType<String>().firstOrNull;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: c.surfaceContainer, borderRadius: BorderRadius.circular(20)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        AfficheOeuvre(url: affiche, referer: avecAffiche?.urlFiche, secours: secours, titre: g.titreOeuvre),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (g.trouveeSurSites)
              _etiquette(context, 'TROUVÉ À L\'INSTANT', (fond: c.primaryContainer, texte: c.onPrimaryContainer))
            else if (vm.dansBibliotheque(g))
              _etiquette(context, 'DANS TA BIBLIOTHÈQUE', couleursTrouve(context)),
            Text(g.titreOeuvre, style: t.bodyLarge?.copyWith(fontWeight: FontWeight.w700)),
            if (vm.titreTrouve(g) case final trouve?)
              Text('trouvé : $trouve', style: t.bodySmall?.copyWith(fontStyle: FontStyle.italic)),
            const SizedBox(height: 2),
            Text([libelleFamille(g.famille, g.nature), if (g.annee != null) '${g.annee}'].join(' · '),
                style: t.bodySmall?.copyWith(color: c.onSurfaceVariant)),
            const SizedBox(height: 8),
            Wrap(spacing: 6, runSpacing: 4, children: [
              for (final v in g.versions)
                KeyedSubtree(key: ValueKey(v.cle), child: _puce(context, vm, g, v, occupe, nouvelles.contains(v.cle)))
            ]),
          ]),
        ),
      ]),
    );
  }

  Widget _etiquette(BuildContext context, String texte, ({Color fond, Color texte}) couleurs) => Container(
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
        decoration: BoxDecoration(color: couleurs.fond, borderRadius: BorderRadius.circular(10)),
        child: Text(texte,
            style: Theme.of(context)
                .textTheme
                .labelSmall
                ?.copyWith(color: couleurs.texte, fontWeight: FontWeight.w700, letterSpacing: .4)),
      );

  /// Une version : ✓ déjà dans la bibliothèque, lien barré si elle n'est pas reliée au serveur, sinon + pour ajouter.
  /// Point de l'accent après le libellé : version trouvée à l'instant sur les sites.
  Widget _puce(BuildContext context, ViewmodelAjoutOeuvre vm, GroupeOeuvre g, VersionTrouvee v, bool occupe,
      bool nouvelle) {
    final texte = Text(vm.libelleVersion(v, g));
    final Widget libelle = nouvelle
        ? Row(mainAxisSize: MainAxisSize.min, children: [
            Flexible(child: texte),
            const SizedBox(width: 6),
            const PointNouveau(),
          ])
        : texte;
    if (!vm.possedee(v)) {
      return ActionChip(
          avatar: const Icon(Icons.add, size: 18),
          label: libelle,
          shape: const StadiumBorder(),
          tooltip: nouvelle ? '${v.titre} · trouvée sur le site à l\'instant' : v.titre,
          onPressed: occupe ? null : () => vm.choisir(v));
    }
    // présente par son titre mais œuvre non reliée : la puce s'ouvre pour proposer « Relier »
    if (!vm.bibliotheque.value.oeuvres.contains(v.idOeuvre)) {
      return ActionChip(
          avatar: const Icon(Icons.link_off, size: 18),
          label: libelle,
          shape: const StadiumBorder(),
          tooltip: '${v.titre} : dans la bibliothèque, pas relié au serveur',
          onPressed: occupe ? null : () => vm.choisir(v));
    }
    final couleurs = couleursTrouve(context);
    return Chip(
        avatar: Icon(Icons.check, size: 18, color: couleurs.texte),
        label: libelle,
        labelStyle: TextStyle(color: couleurs.texte),
        backgroundColor: couleurs.fond,
        side: BorderSide.none,
        shape: const StadiumBorder());
  }

  /// Aperçu : même chaîne de repli que les cartes et que le téléchargement de l'ajout
  Widget _vignette(BuildContext context, String? url, String? referer, String? secours, String titre, double largeur) => SizedBox(
        width: largeur,
        height: largeur * 1.5,
        child: ImageRepli(
            adresseSite: url,
            adresseSecours: secours,
            enTetesSite: referer == null ? null : {'Referer': referer},
            cacheWidth: ImageRepli.largeurPour(context, largeur * 1.5),
            titre: titre,
            repli: const Icon(Icons.image_not_supported_outlined)),
      );

  Widget _ligne(String libelle, String valeur) => valeur.isEmpty
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Text.rich(TextSpan(children: [
            TextSpan(text: '$libelle : ', style: const TextStyle(fontWeight: FontWeight.bold)),
            TextSpan(text: valeur),
          ])),
        );

  Widget _apercu(BuildContext context, ViewmodelAjoutOeuvre vm, ApercuAjout a, bool occupe) {
    final d = a.dureeMinutes;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      TextButton.icon(
          onPressed: occupe ? null : vm.fermerApercu, icon: const Icon(Icons.arrow_back), label: const Text('Résultats')),
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _vignette(context, a.urlPoster, a.version.urlFiche, a.afficheSecours, a.titre, 100),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${a.version.site} · ${a.version.libelleLangues}', style: Theme.of(context).textTheme.titleSmall),
            _ligne('Sortie', a.dateParution == null ? '' : '${a.dateParution!.year}'),
            _ligne('Durée', d == null ? '' : '$d min'),
            _ligne('Genres', a.genres.join(', ')),
            _ligne('Pays', a.pays.join(', ')),
            _ligne('Studio', a.studio),
            _ligne('Réalisation', a.realisateurs.join(', ')),
          ]),
        ),
      ]),
      const SizedBox(height: 12),
      SaisieTv(
        controleur: _titre,
        titre: 'Titre dans la bibliothèque',
        actif: !occupe,
        onValider: vm.changerTitre,
        rayon: BorderRadius.circular(4),
        champ: TextField(
          controller: _titre,
          enabled: !occupe,
          onSubmitted: vm.changerTitre,
          decoration: const InputDecoration(labelText: 'Titre dans la bibliothèque', border: OutlineInputBorder()),
        ),
      ),
      if (a.dejaPresent && vm.peutRelier.value) ...[
        ListTile(
          dense: true,
          leading: const Icon(Icons.link_off, color: Colors.orange),
          title: Text('« ${a.titre} » est déjà dans ta bibliothèque, mais relié à aucune œuvre du serveur : '
              'pas de liens de lecture sur PC ni sur TV. Relie-le à cette fiche plutôt que de l\'ajouter.'),
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            onPressed: occupe ? null : vm.relier,
            icon: const Icon(Icons.link),
            label: Text('Relier mon « ${a.titre} » à cette fiche'),
          ),
        ),
      ] else if (a.dejaPresent)
        const ListTile(
          dense: true,
          leading: Icon(Icons.warning_amber, color: Colors.orange),
          title: Text('Ce titre est déjà dans la bibliothèque. Change-le pour ajouter cette version à part ; '
              'pour mettre l\'existant à jour, passe par Synchronisation.'),
        ),
      const SizedBox(height: 12),
      DropdownButtonFormField<EnumerationFulltypeVideo>(
        key: ValueKey(a.typeComplet), // reconstruit le champ quand le ViewModel change le type
        value: a.typeComplet,
        decoration: InputDecoration(
          labelText: 'Type',
          border: const OutlineInputBorder(),
          helperText: a.typeDeduit ? null : 'Catégorie inconnue du serveur : vérifie le type',
        ),
        items: [
          for (final t in ViewmodelAjoutOeuvre.typesProposes)
            DropdownMenuItem(value: t, child: Text(_libelles[t] ?? t.name))
        ],
        onChanged: occupe
            ? null
            : (t) {
                if (t != null) vm.changerType(t);
              },
      ),
      if (a.estSerie) ...[
        const SizedBox(height: 12),
        if (a.episodesParSaison.isEmpty)
          const Text('Aucun épisode lisible pour l\'instant : la synchronisation les ajoutera.')
        else
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final e in a.episodesParSaison.entries) Chip(label: Text('S${e.key} : ${e.value} ép.'))
          ]),
      ],
      if (a.avertissement != null)
        ListTile(dense: true, leading: const Icon(Icons.info_outline), title: Text(a.avertissement!)),
      if (a.synopsis.isNotEmpty) ...[
        const SizedBox(height: 12),
        Text(a.synopsis),
      ],
      const SizedBox(height: 16),
      FilledButton.icon(
        onPressed: occupe
            ? null
            : () async {
                await vm.changerTitre(_titre.text); // titre modifié sans « Entrée »
                await vm.ajouter();
              },
        icon: const Icon(Icons.library_add),
        label: const Text('Ajouter à la bibliothèque'),
      ),
    ]);
  }
}
