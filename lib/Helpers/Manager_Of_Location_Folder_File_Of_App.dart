import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:unistream/Services/Features/Plateforme/Capacites_Plateforme.dart';

class ManagerOfLocationFolderFileOfApp {
  /// Dossier des données de l'appli.
  ///
  /// - Téléphone et tablette : dossier « documents » privé de l'appli
  ///   (inchangé : les données existantes restent où elles sont).
  /// - PC : dossier de données d'application (Windows :
  ///   `%APPDATA%\<société>\unistream`), et non « Mes documents ». Celui-ci
  ///   peut être redirigé par OneDrive vers un dossier qui n'existe pas, et
  ///   n'est pas fait pour les fichiers internes d'une appli.
  static Future<Directory> getFolderApp() async => CapacitesPlateforme.bureau
      ? await getApplicationSupportDirectory()
      : await getApplicationDocumentsDirectory();

  static Future<Directory> getFolderPictures() =>
      _sousDossier("video posters");

  static Future<Directory> getFolderDatabase() => _sousDossier("databases");

  /// Crée aussi les dossiers parents s'ils manquent.
  static Future<Directory> _sousDossier(String nom) async {
    final Directory dossier = Directory(
        "${(await ManagerOfLocationFolderFileOfApp.getFolderApp()).path}/$nom");
    if (await dossier.exists() == false) {
      return await dossier.create(recursive: true);
    }
    return dossier;
  }
}
