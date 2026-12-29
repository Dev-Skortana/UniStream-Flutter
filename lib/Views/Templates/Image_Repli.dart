import 'package:flutter/material.dart';
import 'package:unistream/Services/Features/Download_Picture/Chaine_Affiches.dart';

/// Une affiche qui suit la chaîne de repli (`ChaineAffiches`) : chaque adresse refusée passe la main à la
/// suivante, et [repli] s'affiche quand il n'en reste aucune. Les en-têtes ([enTetesSite], le Referer de la
/// fiche) ne vont qu'à l'affiche du site, la première adresse : jamais à l'affiche de secours.
class ImageRepli extends StatefulWidget {
  final String? adresseSite;
  final String? adresseSecours;
  final Map<String, String>? enTetesSite;
  final Widget repli;
  final String titre; // pour les traces
  final BoxFit fit;

  /// Largeur de décodage en pixels, obligatoire : certaines sources donnent des originaux (Kitsu : 2482×3510,
  /// soit 35 Mo une fois décodés). Une image plus petite n'est pas agrandie.
  final int cacheWidth;

  const ImageRepli({
    super.key,
    required this.adresseSite,
    required this.adresseSecours,
    required this.repli,
    required this.titre,
    this.enTetesSite,
    this.fit = BoxFit.cover,
    required this.cacheWidth,
  });

  // une trace par adresse ou par titre, pas une par image construite
  static final Set<String> _tracees = {};
  static void tracer(String m) {
    if (_tracees.add(m)) debugPrint('[Affiche] $m');
  }

  /// Largeur de décodage pour un cadre de [hauteur] (pixels logiques). On part de la hauteur, le grand côté : en
  /// `BoxFit.cover`, une image jusqu'au format carré reste nette.
  static int largeurPour(BuildContext context, double hauteur) =>
      (hauteur * MediaQuery.devicePixelRatioOf(context)).ceil();

  @override
  State<ImageRepli> createState() => _ImageRepliState();
}

class _ImageRepliState extends State<ImageRepli> {
  late List<String> _adresses;

  @override
  void initState() {
    super.initState();
    _calculer();
  }

  @override
  void didUpdateWidget(ImageRepli ancien) {
    super.didUpdateWidget(ancien);
    if (ancien.adresseSite != widget.adresseSite || ancien.adresseSecours != widget.adresseSecours) _calculer();
  }

  void _calculer() {
    _adresses = ChaineAffiches.aEssayer([widget.adresseSite, widget.adresseSecours]);
    if (_adresses.isEmpty) {
      final rien = widget.adresseSite == null && widget.adresseSecours == null;
      ImageRepli.tracer(rien ? 'aucune adresse pour « ${widget.titre} »' : 'plus d\'adresse pour « ${widget.titre} »');
    } else if (_adresses.first != widget.adresseSite) {
      ImageRepli.tracer('secours (${ChaineAffiches.hote(_adresses.first)}) pour « ${widget.titre} »');
    }
  }

  void _echec(String adresse, Object erreur) {
    ImageRepli.tracer('échec $adresse : $erreur');
    ChaineAffiches.refusee(adresse);
    // errorBuilder est appelé pendant la construction : passer à l'adresse suivante après l'image
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(_calculer);
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_adresses.isEmpty) return widget.repli;
    final adresse = _adresses.first;
    return Image.network(
      adresse,
      key: ValueKey(adresse),
      fit: widget.fit,
      cacheWidth: widget.cacheWidth,
      headers: adresse == widget.adresseSite ? widget.enTetesSite : null,
      errorBuilder: (_, erreur, __) {
        _echec(adresse, erreur);
        return widget.repli;
      },
    );
  }
}
