import 'package:flutter_inappwebview/flutter_inappwebview.dart' show WebUri;
import 'package:unistream/Services/Features/Chrome_Safari/Chrome_Safari_Custom.dart';
import 'package:unistream/Services/Features/Plateforme/Capacites_Plateforme.dart';
import 'package:url_launcher/url_launcher.dart';

/// « Ouvrir dans le navigateur », quelle que soit la plateforme : onglet
/// intégré sur téléphone et tablette, navigateur par défaut sur PC
/// (ChromeSafariBrowser n'existe que sur Android et iOS).
class NavigateurExterne {
  NavigateurExterne._();

  /// Lève une exception si aucun navigateur ne peut ouvrir [lien].
  static Future<void> ouvrir(String lien) async {
    if (CapacitesPlateforme.ongletNavigateur) {
      await ChromeSafariCustom().open(url: WebUri(lien));
      return;
    }
    final Uri? uri = Uri.tryParse(lien);
    if (uri == null || !await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      throw Exception("aucun navigateur n'a pu ouvrir $lien");
    }
  }
}
