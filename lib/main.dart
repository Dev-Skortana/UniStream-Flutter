import 'dart:io';
import 'package:path/path.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:sqflite/sqflite.dart';
import 'package:window_manager/window_manager.dart';
import 'package:gathering_urls_videos_from_web/gathering_urls_videos_from_web.dart'
    show WebViewUserAgent;
import 'package:unistream/Database/Data_Initialize.dart';
import 'package:unistream/Helpers/Manager_Of_Location_Folder_File_Of_App.dart';
import 'package:unistream/Services/Databases/Reboot_Database_Manager.dart';
import 'package:unistream/Services/Features/Plateforme/Capacites_Plateforme.dart';
import 'package:unistream/Services/Features/Synchronisation/Api_Unistream.dart';
import 'package:unistream/Views/Helpers/Defilement_Focus.dart';
import 'package:unistream/Views/Helpers/Retour_Clavier.dart';
import 'package:unistream/Views/Helpers/Son_Demarrage.dart';
import 'package:unistream/Views/Helpers/Theme.dart';
import 'package:unistream/Views/Helpers/Theme_Controller.dart';
import 'package:unistream/Views/Splash/View_Splash.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // PC : plein écran de la fenêtre depuis l'écran de lecture.
  if (CapacitesPlateforme.fenetre) await windowManager.ensureInitialized();
  // Android TV : pas de micro pour l'assistant (voir CapacitesPlateforme.voixEntree).
  await CapacitesPlateforme.detecterTv();
  // Config passée au lancement (--dart-define-from-file=config.json) : sans
  // elle, l'appli bascule en silence sur la recherche du téléphone.
  debugPrint("[Config] ${ApiUnistreamConfig.resume()}");
  // Son d'ouverture : préparé pendant l'écran natif, en parallèle du reste.
  final sonDemarrage = await SonDemarrage.charger();
  final prechauffage = sonDemarrage.prechauffer();
  await saveFilesIntoApp();
  // Pré-charge le User-Agent de la WebView (facultatif : launch() le fait aussi).
  // Lancé sans await pour ne pas retarder l'affichage. Seulement là où la
  // recherche sur l'appareil existe (sur PC, les liens viennent du serveur).
  if (CapacitesPlateforme.rechercheAppareil) WebViewUserAgent.init();
  // Thème choisi par l'utilisateur, lu avant le premier affichage
  // (sinon l'appli s'ouvrirait en clair puis basculerait).
  final themeController = await ThemeController.charger();
  // On attend le son au plus 800 ms : s'il n'est pas prêt, l'appli s'ouvre
  // sans lui plutôt que d'allonger l'écran natif.
  await prechauffage.timeout(const Duration(milliseconds: 800), onTimeout: () {});
  runApp(MultiProvider(
    providers: [
      ChangeNotifierProvider<ThemeController>.value(value: themeController),
      ChangeNotifierProvider<SonDemarrage>.value(value: sonDemarrage),
    ],
    child: const MyApp(),
  ));
}

Future<void> saveFilesIntoApp() async {
  //await RebootDatabaseManager().reboot();

  await saveFileFromAssetIntoFolderApp(
      path_file_from_asset:
          "assets/images/video_posters/visuals-NotFound-unsplash.jpg",
      directory_where_save:
          await ManagerOfLocationFolderFileOfApp.getFolderPictures(),
      file_fullname: "visuals-NotFound-unsplash.jpg");
  await saveFileFromAssetIntoFolderApp(
      path_file_from_asset: "assets/raw/Database_UniStream.db",
      directory_where_save:
          await ManagerOfLocationFolderFileOfApp.getFolderDatabase(),
      file_fullname: "Database_UniStream.db");
}

Future<void> saveFileFromAssetIntoFolderApp(
    {required String path_file_from_asset,
    required Directory directory_where_save,
    required String file_fullname}) async {
  File file_to_save = File("${directory_where_save.path}/${file_fullname}");
  if (file_to_save.existsSync() == false) {
    try {
      final ByteData database_bytes =
          await rootBundle.load(path_file_from_asset);
      List<int> bytes = database_bytes.buffer.asUint8List(
          database_bytes.offsetInBytes, database_bytes.lengthInBytes);
      await file_to_save.writeAsBytes(bytes, flush: true);
    } on FileSystemException catch (exception_filesystem) {
      debugPrint(
          "Une erreure est survenue lors de la sauvegarde du fichier -> $exception_filesystem");
    }
  }
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  /// Navigateur de l'appli : Échap et Retour (clavier, télécommande) y
  /// remontent d'un écran (RetourClavier).
  static final GlobalKey<NavigatorState> navigateur = GlobalKey();

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'UniStream',
      theme: lightMode,
      darkTheme: darkMode,
      themeMode: context.watch<ThemeController>().value,
      navigatorKey: navigateur,
      navigatorObservers: [_TraceNavigation()],
      // Flèches : défilement en douceur jusqu'à l'élément qui prend le focus.
      builder: (context, enfant) => FocusTraversalGroup(
        policy: DefilementFocus.politique(),
        child: RetourClavier(
            navigateur: navigateur, child: enfant ?? const SizedBox()),
      ),
      home: const ViewSplash(),
    );
  }
}

/// Trace chaque écran retiré : deux lignes pour un seul Retour signalent une
/// touche livrée deux fois.
class _TraceNavigation extends NavigatorObserver {
  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      debugPrint('[Navigation] écran retiré : ${route.runtimeType}');
}
