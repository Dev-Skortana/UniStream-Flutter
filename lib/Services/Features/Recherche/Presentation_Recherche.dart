import 'package:unistream/Models/Ajout_Oeuvre.dart';
import 'package:unistream/Models/Recherche_Sites.dart';
import 'package:unistream/Services/Features/Recherche/Regle_Saisie.dart';

/// De l'index et de la recherche sur les sites à ce que l'écran d'ajout montre (maquette « Chercher partout »,
/// version retenue le 15/12). Logique pure, testée.
///
/// Principe : UNE seule liste. Une œuvre trouvée sur les sites a la même carte et les mêmes puces qu'une œuvre
/// de l'index ; seule une étiquette la distingue.
class PresentationRecherche {
  /// Les œuvres trouvées sur les sites (ordre d'arrivée), puis celles de l'index (ordre inchangé).
  ///
  /// Fiches réunies sur une même carte : même œuvre de l'index, ou même entrée du catalogue (titre français
  /// sur un site, romaji sur un autre). C'est un regroupement d'AFFICHAGE : chaque puce garde son propre
  /// identifiant d'œuvre (règle du contrat). Une œuvre déjà dans la liste de l'index y reste, à sa place, et
  /// reçoit seulement ses nouvelles versions.
  static List<GroupeOeuvre> fusionner(List<GroupeOeuvre> index, EtatRecherche? etat) {
    if (etat == null || etat.fiches.isEmpty) return index;
    final catalogue = {for (final o in etat.catalogue) o.cle: o};
    final dejaVues = {for (final g in index) for (final v in g.versions) v.cle};

    // paquets de fiches, dans l'ordre d'arrivée (une Map Dart garde l'ordre d'insertion)
    final paquets = <String, List<VersionTrouvee>>{};
    final paquetDeLOeuvre = <int, String>{};
    for (final f in etat.fiches) {
      final cle = etat.groupeDe[f.cle];
      final nom = paquetDeLOeuvre[f.idOeuvre] ?? (catalogue.containsKey(cle) ? cle! : 'oeuvre:${f.idOeuvre}');
      paquetDeLOeuvre[f.idOeuvre] = nom;
      paquets.putIfAbsent(nom, () => []).add(f);
    }

    final complements = <int, (List<VersionTrouvee>, int?)>{}; // œuvre de l'index → ses nouvelles versions, son année
    final nouvelles = <GroupeOeuvre>[];
    for (final p in paquets.entries) {
      final annee = catalogue[p.key]?.annee;
      final oeuvres = {for (final f in p.value) f.idOeuvre};
      final connue = index.where((g) => oeuvres.contains(g.idOeuvre)).firstOrNull;
      if (connue != null) {
        final (versions, _) = complements[connue.idOeuvre] ?? (const <VersionTrouvee>[], null);
        complements[connue.idOeuvre] = ([...versions, ...p.value.where((f) => !dejaVues.contains(f.cle))], annee);
      } else {
        final f = p.value.first;
        nouvelles.add(GroupeOeuvre(f.idOeuvre, f.titreOeuvre, f.famille, p.value, annee: annee, trouveeSurSites: true));
      }
    }
    return [
      ...nouvelles,
      for (final g in index)
        if (complements[g.idOeuvre] case (final versions, final annee))
          g.copier(versions: [...g.versions, ...versions], annee: annee)
        else
          g
    ];
  }

  /// Versions trouvées à l'instant (point indigo sur leur puce, variante A du 20/12) : les fiches rendues
  /// par les sites que l'index n'avait pas déjà montrées. Clés « id_site|chemin ».
  static Set<String> versionsNouvelles(List<GroupeOeuvre> index, EtatRecherche? etat) {
    if (etat == null || etat.fiches.isEmpty) return const {};
    final dejaVues = {for (final g in index) for (final v in g.versions) v.cle};
    return {for (final f in etat.fiches) if (!dejaVues.contains(f.cle)) f.cle};
  }

  /// Rangée « n œuvres trouvées sur les sites » (choix B du 21/12) : ouverte d'office quand l'index n'avait
  /// rien de bon (la recherche est partie seule, ces œuvres sont la réponse), repliée quand il avait déjà un
  /// bon résultat (l'utilisateur a demandé « Chercher aussi sur les sites » : l'index reste lisible).
  static bool trouveesOuvertesParDefaut(int? meilleurScoreIndex) =>
      meilleurScoreIndex == null || meilleurScoreIndex < RegleSaisie.seuilScore;

  /// La légende du point n'est utile que s'il marque une version sur une carte de l'index : sur une carte
  /// « trouvé à l'instant », l'étiquette dit déjà tout.
  static bool legendePoint(List<GroupeOeuvre> affiches, Set<String> nouvelles) =>
      nouvelles.isNotEmpty &&
      affiches.any((g) => !g.trouveeSurSites && g.versions.any((v) => nouvelles.contains(v.cle)));

  /// Nombre de fiches rendues par un site (à côté de son nom dans la progression).
  static int fichesDuSite(EtatRecherche e, String idSite) => e.fiches.where((f) => f.idSite == idSite).length;

  /// Nombre d'œuvres trouvées sur les sites, comptées comme la liste les montre (une carte = une œuvre).
  static int oeuvresTrouvees(EtatRecherche e) => fusionner(const [], e).length;

  /// L'écran « Introuvable » : recherche allée au bout sans aucune fiche, et index pauvre. Si l'index a déjà
  /// une bonne réponse (recherche lancée par le lien), dire « introuvable » serait faux : le résumé suffit.
  static bool introuvable(EtatRecherche? e, int? meilleurScoreIndex) =>
      e != null &&
      e.terminee &&
      e.raisonFin != 'annulee' &&
      e.fiches.isEmpty &&
      RegleSaisie.chercherSurSites(meilleurScoreIndex);

  /// Résumé en une ligne, une fois la recherche finie : (ce qui compte, le détail).
  /// Ne compte que ce que l'index ne montrait pas : nouvelles œuvres, et nouvelles versions d'œuvres de
  /// l'index (« 1 œuvre et 2 versions trouvées », maquette du 20/12). Une recherche refaite, dont les fiches
  /// sont depuis entrées dans l'index, n'annonce donc plus « 14 œuvres trouvées » sans rien marquer.
  static (String, String) resume(EtatRecherche e, {List<GroupeOeuvre> index = const []}) {
    final affiches = fusionner(index, e);
    final n = affiches.where((g) => g.trouveeSurSites).length;
    final nouvelles = versionsNouvelles(index, e);
    final m = affiches
        .where((g) => !g.trouveeSurSites)
        .expand((g) => g.versions)
        .where((v) => nouvelles.contains(v.cle))
        .length;
    final parts = [
      if (n > 0) '$n œuvre${n > 1 ? 's' : ''}',
      if (m > 0) '$m version${m > 1 ? 's' : ''}',
    ];
    final trouve = parts.isEmpty
        ? 'Rien de plus sur les sites'
        : '${parts.join(' et ')} trouvée${n + m > 1 ? 's' : ''} sur les sites';
    final total = n + m;
    if (e.raisonFin == 'annulee') return ('Recherche arrêtée', total == 0 ? '' : ' · $trouve');
    final muets = e.injoignables;
    return (
      trouve,
      '${e.sites.isEmpty ? '' : ' · ${e.sites.length} interrogé${e.sites.length > 1 ? 's' : ''}'}'
          '${muets == 0 ? '' : ' · $muets sans réponse'}'
    );
  }

  /// « Réessayer JustStream » quand un seul site est resté muet.
  static String libelleReessai(EtatRecherche e) {
    final muets = e.sitesAvec(StatutSite.injoignable);
    return muets.length == 1 ? 'Réessayer ${muets.single.nom}' : 'Réessayer la recherche';
  }

  static final _latin = RegExp(r'^[\u0000-\u024F\u1E00-\u1EFF\u2010-\u2027]+$');

  /// Un autre titre de l'œuvre à proposer quand elle existe mais que les sites ne l'ont pas sous ce nom :
  /// de préférence en lettres latines (les sites de la v1 sont francophones), sinon le titre d'origine.
  /// null s'il n'y a rien de différent à essayer.
  static String? titreAEssayer(OeuvreCatalogue o, String saisie) {
    final dejaCherche = RegleSaisie.normaliser(saisie);
    final autres = [
      for (final t in [o.titre, ...o.titresAlternatifs])
        if (RegleSaisie.valable(t) && RegleSaisie.normaliser(t) != dejaCherche) t.trim()
    ];
    return autres.where(_latin.hasMatch).firstOrNull ?? autres.firstOrNull;
  }
}
