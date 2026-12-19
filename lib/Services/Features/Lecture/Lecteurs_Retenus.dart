import 'package:shared_preferences/shared_preferences.dart';
import 'package:unistream/Services/Features/Lecture/Mode_Cinema.dart';

/// Le lecteur qui marche, retenu par site (« JustStream » → « lecteur2 »).
///
/// L'appli ne voit pas si une vidéo joue (le lecteur est dans une iframe
/// d'un autre domaine) : un lecteur choisi à la main est considéré comme
/// celui qui marche. Il est choisi d'office la fois suivante.
class LecteursRetenus {
  static String _cle(String site) => 'lecteur_retenu.${site.toLowerCase()}';

  /// Clé normalisée du lecteur retenu pour [site] (voir [cleLecteur]).
  static Future<String?> lire(String site) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString(_cle(site));
    } catch (_) {
      return null;
    }
  }

  static Future<void> retenir(String site, String libelle) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_cle(site), cleLecteur(libelle));
    } catch (_) {
      // mémoire de confort : un échec ne gêne pas la lecture
    }
  }
}
