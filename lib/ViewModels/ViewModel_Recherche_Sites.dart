import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:unistream/Models/Assistant.dart';
import 'package:unistream/Models/Recherche_Sites.dart';
import 'package:unistream/Services/Features/Recherche/Assembleur_Recherche.dart';
import 'package:unistream/Services/Features/Recherche/Faux_Flux_Recherche.dart';
import 'package:unistream/Services/Features/Recherche/Regle_Saisie.dart';
import 'package:unistream/Services/Features/Recherche/Source_Recherche.dart';
import 'package:unistream/Services/Features/Synchronisation/Api_Unistream.dart';

/// La recherche sur les sites, sans écran (contrat du 15/12, règles de la saisie modifiée du 15/12).
///
/// - [chercher] est appelé à la VALIDATION, jamais à la frappe : même saisie (normalisée) → rien ne repart ;
///   autre saisie → arrêt de la recherche en cours et nouvelle recherche ; champ vide → tout s'efface.
/// - Les fiches trouvées sont déjà dans l'index du serveur : une recherche arrêtée ne perd rien, l'index
///   les rendra à la prochaine recherche qui leur correspond.
/// - « Réessayer » n'a de sens que si un site n'a pas répondu, et pas tout de suite (chaque essai compte
///   dans les 20 recherches par heure).
class ViewmodelRechercheSites {
  final SourceRecherche _source;
  final DateTime Function() _maintenant;
  /// Sans évènement pendant ce délai, la recherche est abandonnée (le serveur envoie une veille à 8 s et
  /// finit en 15 s au plus).
  final Duration silenceMax;
  /// « Réessayer » reste grisé ce temps après une fin avec un site injoignable (conseil du serveur).
  final Duration pauseReessai;

  ViewmodelRechercheSites({
    SourceRecherche? source,
    DateTime Function()? maintenant,
    this.silenceMax = const Duration(seconds: 15),
    this.pauseReessai = const Duration(seconds: 30),
  })  : _source = source ?? (ConfigRecherche.fauxFlux ? FauxFluxRecherche() : SourceRechercheServeur()),
        _maintenant = maintenant ?? DateTime.now;

  /// La saisie de la recherche affichée (pas le texte du champ, qui peut avoir changé depuis).
  final ValueNotifier<String?> saisieValidee = ValueNotifier(null);
  final ValueNotifier<EtatRecherche?> etat = ValueNotifier(null);
  /// Refus avant le flux (limite, clé, serveur injoignable) : un message à afficher, la liste reste vide.
  final ValueNotifier<String?> refus = ValueNotifier(null);
  /// Avant cette heure, « Réessayer » est grisé.
  final ValueNotifier<DateTime?> reessaiPossibleA = ValueNotifier(null);

  StreamSubscription<EvenementSse>? _abonnement;
  Timer? _silence;
  int _requete = 0; // une réponse d'une recherche abandonnée ne doit rien toucher

  bool get enCours => etat.value != null && !etat.value!.terminee;

  /// « Réessayer » est proposé (même grisé) : la recherche est finie et au moins un site n'a pas répondu.
  bool get reessaiPropose => etat.value != null && etat.value!.terminee && etat.value!.injoignables > 0;

  bool get peutReessayer {
    if (!reessaiPropose) return false;
    final a = reessaiPossibleA.value;
    return a == null || !_maintenant().isBefore(a);
  }

  /// Le texte du champ diffère-t-il de la recherche affichée ? Pour le libellé « Résultats pour « … » ».
  bool saisieModifiee(String texteDuChamp) =>
      saisieValidee.value != null && RegleSaisie.normaliser(texteDuChamp) != RegleSaisie.normaliser(saisieValidee.value!);

  /// À la validation de la saisie. Rend la décision prise (pour les traces et les tests).
  Future<DecisionSaisie> chercher(String saisie) async {
    final d = RegleSaisie.decider(saisieValidee: saisieValidee.value, saisie: saisie);
    switch (d) {
      case DecisionSaisie.vider:
        effacer();
      case DecisionSaisie.garder:
        // même saisie : une recherche en cours continue, une recherche finie reste affichée
        if (_relancerMemeSaisie) await _lancer(saisie);
      case DecisionSaisie.relancer:
        await _lancer(saisie);
    }
    return d;
  }

  /// Même saisie revalidée : on ne relance que si la recherche n'a jamais tourné, ou si l'utilisateur
  /// l'avait annulée lui-même. Après un refus (429), non : on ne martèle pas le serveur.
  bool get _relancerMemeSaisie {
    final e = etat.value;
    if (e == null) return refus.value == null;
    return e.raisonFin == 'annulee';
  }

  /// « Réessayer la recherche » : même saisie, forcée. Le serveur sert les sites déjà connus depuis son
  /// cache (trouve 24 h, rien 1 h) et ne réinterroge que ceux qui n'avaient pas répondu.
  Future<bool> reessayer() async {
    if (!peutReessayer) return false;
    await _lancer(saisieValidee.value!);
    return true;
  }

  /// Bouton « Annuler » : la recherche s'arrête, ce qui est trouvé reste affiché.
  void annuler() {
    if (!enCours) return;
    _arreter();
    etat.value = AssembleurRecherche.terminer(etat.value!, 'annulee');
    debugPrint('[Recherche] annulée');
  }

  /// Bouton × du champ, ou champ vidé : arrêt et liste vide.
  void effacer() {
    _arreter();
    saisieValidee.value = null;
    etat.value = null;
    refus.value = null;
    reessaiPossibleA.value = null;
  }

  Future<void> _lancer(String saisie) async {
    _arreter();
    final n = ++_requete;
    final q = saisie.trim();
    saisieValidee.value = q;
    refus.value = null;
    reessaiPossibleA.value = null;
    final motif = RegleSaisie.motifRefus(q);
    if (motif != null) {
      etat.value = null;
      refus.value = motif;
      return;
    }
    etat.value = EtatRecherche(saisie: q);
    debugPrint('[Recherche] « $q » sur les sites');
    final Stream<EvenementSse> flux;
    try {
      flux = await _source.chercher(q);
    } on ApiUnistreamException catch (e) {
      if (n != _requete) return;
      etat.value = null;
      refus.value = messageRefus(e);
      debugPrint('[Recherche] refusée : $e');
      return;
    }
    if (n != _requete) return;
    _armerSilence(n);
    _abonnement = flux.listen(
      (ev) {
        if (n != _requete) return;
        _armerSilence(n);
        etat.value = AssembleurRecherche.appliquer(etat.value!, ev, trace: (m) => debugPrint('[Recherche] $m'));
        if (etat.value!.terminee) _finir(n);
      },
      onError: (Object err) {
        if (n != _requete) return;
        debugPrint('[Recherche] flux interrompu : $err');
        etat.value = AssembleurRecherche.terminer(etat.value!, 'coupure');
        _finir(n);
      },
      onDone: () {
        if (n != _requete || etat.value == null || etat.value!.terminee) return;
        debugPrint('[Recherche] flux fermé sans « fin »');
        etat.value = AssembleurRecherche.terminer(etat.value!, 'coupure');
        _finir(n);
      },
    );
  }

  void _armerSilence(int n) {
    _silence?.cancel();
    _silence = Timer(silenceMax, () {
      if (n != _requete || !enCours) return;
      debugPrint('[Recherche] aucun évènement depuis ${silenceMax.inSeconds} s : abandon');
      etat.value = AssembleurRecherche.terminer(etat.value!, 'silence');
      _finir(n);
    });
  }

  void _finir(int n) {
    _silence?.cancel();
    _abonnement?.cancel();
    _abonnement = null;
    final e = etat.value!;
    if (e.injoignables > 0) reessaiPossibleA.value = _maintenant().add(pauseReessai);
    debugPrint('[Recherche] fin (${e.raisonFin}) : ${e.fiches.length} fiche(s), '
        '${e.injoignables} site(s) sans réponse${e.cache ? ', depuis le cache' : ''}');
  }

  void _arreter() {
    _requete++;
    _silence?.cancel();
    _silence = null;
    _abonnement?.cancel();
    _abonnement = null;
  }

  /// Un refus avant le flux, en clair. Sur un 429, le délai du serveur (Retry-After) plutôt qu'une erreur.
  static String messageRefus(ApiUnistreamException e) {
    if (e.statut == 429) {
      final d = e.reessayerDans;
      if (d == null) return 'Trop de recherches pour l\'instant. Réessaie plus tard.';
      final min = (d.inSeconds / 60).ceil();
      return min <= 1 ? 'Trop de recherches : réessaie dans une minute.' : 'Trop de recherches : réessaie dans $min min.';
    }
    if (e.statut == 401) return 'Le serveur a refusé la clé de l\'appli.';
    if (e.statut == 422) return 'Le serveur ne peut pas chercher ce texte : essaie avec le titre en lettres ou en chiffres.';
    return 'Le serveur UniStream ne répond pas.';
  }

  void dispose() {
    _arreter();
    for (final n in [saisieValidee, etat, refus, reessaiPossibleA]) {
      n.dispose();
    }
  }
}
