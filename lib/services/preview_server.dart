import 'dart:io';

import 'package:flutter/services.dart' show rootBundle;
import 'package:path/path.dart' as p;

/// Server HTTP lokal (127.0.0.1, port ephemeral) yang menyajikan file mod
/// + halaman preview Spine ke WebView.
///
/// Kenapa perlu server: WebView tidak bisa load file lokal `.skel`/`.atlas`
/// lewat `file://` secara andal (CORS + akses file). Dengan server lokal,
/// halaman preview bisa fetch `.skel`, `.atlas`, dan `.png` lewat URL
/// relatif biasa, persis seperti website.
///
/// Server ini read-only: hanya melayani GET untuk file di dalam [rootDir]
/// (folder mod) dan halaman preview dari asset. Tidak pernah menulis file.
class PreviewServer {
  PreviewServer(this.rootDir, {this.assetLoader});

  final Directory rootDir;

  /// Loader halaman HTML preview. Default-nya rootBundle; bisa
  /// di-inject di tes (di lingkungan `flutter test`, asset bundle
  /// tidak tersedia sehingga rootBundle.loadString gagal).
  final Future<String> Function(String asset)? assetLoader;
  HttpServer? _server;

  int get port => _server?.port ?? 0;

  bool get isRunning => _server != null;

  /// URL halaman preview untuk satu mod (runtime Pixi, Spine 4.2).
  ///
  /// [skeletonFileName] adalah nama file skeleton saja (mis.
  /// `char000104.skel`). [atlasFileName] adalah nama file `.atlas`
  /// kalau namanya tidak sama dengan skeleton (scanner toleran) —
  /// halaman preview memakainya langsung, bukan menebak `base.atlas`.
  Uri previewUri(String skeletonFileName, {String? atlasFileName}) {
    var url =
        'http://127.0.0.1:$port/preview.html?skel=${Uri.encodeComponent(skeletonFileName)}';
    if (atlasFileName != null) {
      url += '&atlas=${Uri.encodeComponent(atlasFileName)}';
    }
    return Uri.parse(url);
  }

  /// URL halaman preview spine-player (Spine 4.1, atau 4.2 sebagai
  /// alternatif). [version] adalah string versi lengkap, mis. `4.1.11`;
  /// yang dipakai untuk memilih runtime hanyalah major.minor-nya.
  Uri previewPlayerUri(
    String skeletonFileName,
    String version, {
    String? atlasFileName,
  }) {
    final mm = version.split('.').take(2).join('.');
    var url =
        'http://127.0.0.1:$port/preview_player.html?skel=${Uri.encodeComponent(skeletonFileName)}&ver=${Uri.encodeComponent(mm)}';
    if (atlasFileName != null) {
      url += '&atlas=${Uri.encodeComponent(atlasFileName)}';
    }
    return Uri.parse(url);
  }

  Future<void> start() async {
    if (_server != null) return;
    _server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _server!.listen(_handleRequest);
  }

  Future<void> stop() async {
    await _server?.close(force: true);
    _server = null;
  }

  Future<void> _handleRequest(HttpRequest request) async {
    try {
      if (request.method != 'GET') {
        await _respond(request, HttpStatus.methodNotAllowed,
            'Method tidak didukung');
        return;
      }
      final path = request.uri.path;
      if (path == '/preview.html' || path == '/preview_player.html') {
        final assetName = path == '/preview_player.html'
            ? 'assets/spine_viewer/preview_player.html'
            : 'assets/spine_viewer/preview.html';
        final loader = assetLoader ?? rootBundle.loadString;
        final html = await loader(assetName);
        await _respond(request, HttpStatus.ok, html,
            contentType: ContentType.html);
        return;
      }

      // Hanya layani file di dalam folder mod (cegah path traversal).
      final decoded = Uri.decodeComponent(path);
      final relative = decoded.startsWith('/')
          ? decoded.substring(1)
          : decoded;
      if (relative.contains('..')) {
        await _respond(request, HttpStatus.forbidden, 'Akses ditolak');
        return;
      }
      var file = File(p.join(rootDir.path, relative));
      final canonicalRoot = p.normalize(rootDir.absolute.path);
      final canonicalFile = p.normalize(file.absolute.path);
      if (!canonicalFile.startsWith(canonicalRoot)) {
        await _respond(request, HttpStatus.forbidden, 'Akses ditolak');
        return;
      }
      if (!await file.exists()) {
        // Fallback: file yang dirujuk atlas (biasanya PNG) kadang ada
        // di subfolder, sementara atlas hanya menulis nama file-nya.
        // Cari file dengan basename yang sama di bawah folder mod.
        final fallback = await _findByBasename(
          rootDir,
          p.basename(relative),
        );
        if (fallback == null) {
          await _respond(
              request, HttpStatus.notFound, 'File tidak ditemukan');
          return;
        }
        file = fallback;
      }
      final bytes = await file.readAsBytes();
      await _respond(request, HttpStatus.ok, bytes,
          contentType: _contentTypeFor(file.path));
    } catch (e) {
      await _respond(
          request, HttpStatus.internalServerError, 'Error server: $e');
    }
  }

  /// Cari file dengan [basename] yang sama (case-insensitive) di
  /// bawah [root], rekursif. Dipakai fallback saat path yang diminta
  /// tidak ada (mis. PNG yang dirujuk atlas tapi tersimpan di
  /// subfolder). Tetap di dalam root — tidak pernah keluar folder mod.
  static Future<File?> _findByBasename(
    Directory root,
    String basename,
  ) async {
    final wanted = basename.toLowerCase();
    try {
      await for (final entity
          in root.list(recursive: true, followLinks: false)) {
        if (entity is File &&
            p.basename(entity.path).toLowerCase() == wanted) {
          return entity;
        }
      }
    } catch (_) {
      return null;
    }
    return null;
  }

  static ContentType _contentTypeFor(String filePath) {
    final lower = filePath.toLowerCase();
    if (lower.endsWith('.png')) return ContentType('image', 'png');
    if (lower.endsWith('.json')) return ContentType.json;
    if (lower.endsWith('.atlas')) return ContentType.text;
    if (lower.endsWith('.html')) return ContentType.html;
    if (lower.endsWith('.skel')) {
      return ContentType('application', 'octet-stream');
    }
    return ContentType.binary;
  }

  Future<void> _respond(
    HttpRequest request,
    int status,
    Object body, {
    ContentType? contentType,
  }) async {
    final response = request.response;
    response.statusCode = status;
    if (contentType != null) response.headers.contentType = contentType;
    response.headers.set('Access-Control-Allow-Origin', '*');
    if (body is List<int>) {
      response.add(body);
    } else {
      response.write(body);
    }
    await response.close();
  }
}
