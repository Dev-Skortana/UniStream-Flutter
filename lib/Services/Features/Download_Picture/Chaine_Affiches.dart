/// Chaîne de repli des affiches (contrat du 22/12, champ `affiche_secours`) : l'affiche du site d'abord, puis
/// l'affiche de secours (l'hôte est au choix du serveur : TMDB, AniList…), puis les initiales.
/// Le refus d'un site ne se prévoit pas (il dépend du client : le serveur se fait refuser toutes les affiches de VoirAnime, l'appli quelques-unes) : on essaie, et une
/// adresse refusée n'est plus réessayée pendant la session.
class ChaineAffiches {
  ChaineAffiches._();

  static final Set<String> _refusees = {};

  /// Adresses à essayer, dans l'ordre, sans les vides, les relatives, les doublons ni celles déjà refusées.
  static List<String> aEssayer(List<String?> adresses) {
    final vues = <String>{};
    return [
      for (final a in adresses)
        if (a != null && a.startsWith('http') && !_refusees.contains(a) && vues.add(a)) a
    ];
  }

  static void refusee(String adresse) => _refusees.add(adresse);

  static bool estRefusee(String adresse) => _refusees.contains(adresse);

  /// L'hôte d'une adresse, pour que les traces disent quelle source a servi.
  static String hote(String adresse) {
    final h = Uri.tryParse(adresse)?.host ?? '';
    return h.isEmpty ? 'hôte inconnu' : h;
  }

  static void oublierPourTest() => _refusees.clear();
}
