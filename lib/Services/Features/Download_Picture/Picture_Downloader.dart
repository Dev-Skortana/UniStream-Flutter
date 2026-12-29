import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';

class PictureDownloader {
  late Directory _folderPicture;

  Directory get folderPicture => this._folderPicture;

  late File _filePath;

  File get filePath => this._filePath;

  /// User-Agent de navigateur : beaucoup de serveurs d'images refusent (403)
  /// le User-Agent par défaut de Dio.
  static const String _userAgent =
      'Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/142.0.0.0 Mobile Safari/537.36';

  PictureDownloader({required Directory folder_app}) {
    this._folderPicture = Directory("${folder_app.path}/video posters");
    this.createFolderPicture(_folderPicture);
  }

  void createFolderPicture(Directory folder_app) {
    folder_app.createSync(recursive: true);
  }

  /// [referer] : URL de la page (ou du site) d'où vient l'affiche,
  /// par ex. "https://voirdrama.to/". Indispensable pour les serveurs qui
  /// bloquent le « hotlinking » (erreur 403). Sans valeur, on utilise
  /// l'origine de l'image elle-même ; une chaîne vide n'envoie aucun Referer.
  Future<bool> saveImage({required String url_poster, String? referer}) async {
    url_poster = adresseAbsolue(url_poster, referer);
    this._filePath =
        File("${this._folderPicture.path}/${nomFichier(url_poster)}");
    return await this._downloadImage(
        file_path: this._filePath, url_poster: url_poster, referer: referer);
  }

  /// Certains sites (JustStream) donnent une adresse d'affiche relative
  /// (« /uploads/posts/… ») : elle se lit par rapport à la page d'où elle
  /// vient ([referer]). Sans page, ou si l'adresse est déjà complète, elle est
  /// rendue telle quelle.
  static String adresseAbsolue(String url, String? referer) {
    final String u = url.trim();
    final Uri? uri = Uri.tryParse(u);
    if (uri == null || uri.hasScheme) return u;
    final Uri? page = referer == null ? null : Uri.tryParse(referer);
    if (page == null || !page.hasScheme) return u;
    return page.resolveUri(uri).toString();
  }

  /// Le Referer envoyé : [referer] s'il est donné (vide = aucun), sinon l'origine de l'image.
  static String refererAEnvoyer(String url, String? referer) {
    final Uri? uri = Uri.tryParse(url);
    return referer ?? (uri != null && uri.hasScheme ? "${uri.origin}/" : "");
  }

  /// Nom du fichier enregistré : celui de l'adresse, sans la query string
  /// (?w=300…, qui casserait le chemin), plus une empreinte de l'adresse
  /// entière. Sans elle, deux affiches de même nom s'écrasent : Kitsu nomme
  /// ses images « …/7442/original.jpg », « …/1555/original.jpg ».
  static String nomFichier(String url) {
    final Uri? uri = Uri.tryParse(url);
    final String dernier = (uri != null && uri.pathSegments.isNotEmpty)
        ? uri.pathSegments.last
        : url.split("/").last;
    final String nom = dernier.isEmpty ? "poster.jpg" : dernier;
    final int point = nom.lastIndexOf('.');
    final String base = point > 0 ? nom.substring(0, point) : nom;
    final String extension = point > 0 ? nom.substring(point) : '';
    return "${base}_${_empreinte(url)}$extension";
  }

  /// FNV-1a sur 32 bits : la même adresse donne toujours le même nom, ce que
  /// `String.hashCode` ne garantit pas d'un lancement à l'autre.
  static String _empreinte(String texte) {
    int h = 0x811c9dc5;
    for (final int octet in utf8.encode(texte)) {
      h = ((h ^ octet) * 0x01000193) & 0xffffffff;
    }
    return h.toRadixString(16).padLeft(8, '0');
  }

  Future<bool> _downloadImage(
      {required File file_path,
      required String url_poster,
      String? referer}) async {
    final response = await this
        ._getResponsePicture(url_poster: url_poster, referer: referer);
    if (response.statusCode != null) {
      if (response.statusCode! >= 200 && response.statusCode! <= 299) {
        return this._writeDataInFile(response.data);
      }
    }
    return false;
  }

  Future<Response> _getResponsePicture(
      {required String url_poster, String? referer}) async {
    late Response response_picture;
    final String referer_value = refererAEnvoyer(url_poster, referer);
    try {
      response_picture = await Dio().get(url_poster,
          options: Options(
              responseType: ResponseType.bytes,
              // Les CDN d'images redirigent souvent (301/302) : on suit.
              followRedirects: true,
              maxRedirects: 5,
              receiveTimeout: const Duration(seconds: 30),
              headers: {
                'User-Agent': _userAgent,
                'Accept': 'image/avif,image/webp,image/apng,image/*,*/*;q=0.8',
                if (referer_value.isNotEmpty) 'Referer': referer_value,
              }));
    } on DioException catch (exception_dio) {
      debugPrint(
          "Save Image Failed : Une erreur est survenue lors de l'accées à la ressource, concernant le poster ($url_poster, Referer: $referer_value) -> ${exception_dio.response?.statusCode ?? exception_dio.type}");
      return Response(requestOptions: RequestOptions());
    }
    return response_picture;
  }

  /// Écriture asynchrone : une synchronisation enregistre des centaines
  /// d'affiches, et une écriture synchrone bloquerait le fil principal à chaque
  /// fois (sensible sur le Mi TV Stick).
  Future<bool> _writeDataInFile(List<int> data_of_response) async {
    try {
      await this._filePath.writeAsBytes(data_of_response);
    } on FileSystemException catch (exception_filesystem) {
      debugPrint(
          "Save Image Failed : Une erreur est survenue lors de l'écriture des données dans le fichier -> $exception_filesystem");
      return false;
    }
    BilanAffiches.uneDePlus();
    return true;
  }
}

/// Une seule trace pour une série d'affiches enregistrées, au lieu d'une ligne
/// par affiche (≈ 400 lignes lors d'une synchronisation, qui noyaient le
/// journal et coûtaient du temps sur le stick). La trace part quand aucune
/// affiche n'a été enregistrée depuis [silence]. Les échecs restent tracés un
/// par un : ce sont eux qu'on veut lire.
class BilanAffiches {
  @visibleForTesting
  static Duration silence = const Duration(seconds: 2);

  static int _compte = 0;
  static Timer? _minuteur;

  static void uneDePlus() {
    _compte++;
    _minuteur?.cancel();
    _minuteur = Timer(silence, _ecrire);
  }

  static void _ecrire() {
    if (_compte == 0) return;
    debugPrint('[Affiches] $_compte enregistrée${_compte > 1 ? 's' : ''}');
    _compte = 0;
    _minuteur = null;
  }
}