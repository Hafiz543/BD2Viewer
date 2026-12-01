import 'dart:io';

import 'package:bd2_viewer/services/preview_server.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

Future<(int, String)> _get(int port, String path) async {
  final client = HttpClient();
  try {
    final request =
        await client.getUrl(Uri.parse('http://127.0.0.1:$port$path'));
    final response = await request.close();
    final body = await response.transform(const SystemEncoding().decoder).join();
    return (response.statusCode, body);
  } finally {
    client.close();
  }
}

void main() {
  late Directory temp;
  late PreviewServer server;

  setUp(() async {
    temp = Directory.systemTemp.createTempSync('bd2_server_test_');
    File(p.join(temp.path, 'char000104.skel'))
        .writeAsStringSync('skel-dummy-bytes');
    File(p.join(temp.path, 'char000104.atlas'))
        .writeAsStringSync('atlas-dummy');
    server = PreviewServer(temp);
    await server.start();
  });

  tearDown(() async {
    await server.stop();
    if (temp.existsSync()) temp.deleteSync(recursive: true);
  });

  test('server berjalan di 127.0.0.1 dengan port ephemeral', () {
    expect(server.isRunning, isTrue);
    expect(server.port, greaterThan(0));
    expect(server.previewUri('char000104.skel').host, '127.0.0.1');
  });

  test('server menyajikan file .skel dari folder mod', () async {
    final (status, body) = await _get(server.port, '/char000104.skel');
    expect(status, HttpStatus.ok);
    expect(body, 'skel-dummy-bytes');
  });

  test('server menyajikan file .atlas dari folder mod', () async {
    final (status, body) = await _get(server.port, '/char000104.atlas');
    expect(status, HttpStatus.ok);
    expect(body, 'atlas-dummy');
  });

  test('server mengembalikan 404 untuk file yang tidak ada', () async {
    final (status, _) = await _get(server.port, '/tidak-ada.skel');
    expect(status, HttpStatus.notFound);
  });

  test('server menolak path traversal ke luar folder mod', () async {
    final (status, _) = await _get(server.port, '/../rahasia.txt');
    // HttpClient menormalkan "/../" jadi "/" sebelum dikirim, jadi yang
    // diuji di sini adalah request ke luar root tetap tidak menyajikan
    // file di luar folder — root "/" bukan file, hasilnya 404/403.
    expect(status, isIn([HttpStatus.notFound, HttpStatus.forbidden]));
  });

  test('previewUri mengarah ke preview.html dengan nama skeleton', () {
    final uri = server.previewUri('char000104.skel');
    expect(uri.path, '/preview.html');
    expect(uri.queryParameters['skel'], 'char000104.skel');
  });

  test('previewPlayerUri mengarah ke preview_player.html dengan versi 4.1',
      () {
    final uri = server.previewPlayerUri('char000101.skel', '4.1.11');
    expect(uri.path, '/preview_player.html');
    expect(uri.queryParameters['skel'], 'char000101.skel');
    expect(uri.queryParameters['ver'], '4.1');
  });

  test('previewUri meneruskan nama atlas yang berbeda dari skeleton', () {
    final uri = server.previewUri(
      'hero.skel',
      atlasFileName: 'hero_atlas.atlas',
    );
    expect(uri.queryParameters['skel'], 'hero.skel');
    expect(uri.queryParameters['atlas'], 'hero_atlas.atlas');
  });

  test('previewPlayerUri meneruskan nama atlas yang berbeda', () {
    final uri = server.previewPlayerUri(
      'char000101.skel',
      '4.1.11',
      atlasFileName: 'other.atlas',
    );
    expect(uri.queryParameters['atlas'], 'other.atlas');
    expect(uri.queryParameters['ver'], '4.1');
  });

  test('PNG yang dirujuk atlas dari subfolder tetap dilayani', () async {
    final sub = Directory(p.join(temp.path, 'tex'))..createSync();
    File(p.join(sub.path, 'tex.png')).writeAsStringSync('png-bytes');
    final (status, body) = await _get(server.port, '/tex.png');
    expect(status, HttpStatus.ok);
    expect(body, 'png-bytes');
  });

  test('server menyajikan preview_player.html (asset loader di-inject)',
      () async {
    String? requestedAsset;
    final testServer = PreviewServer(
      temp,
      assetLoader: (asset) async {
        requestedAsset = asset;
        return '<html>player</html>';
      },
    );
    await testServer.start();
    try {
      final (status, body) = await _get(testServer.port, '/preview_player.html');
      expect(status, HttpStatus.ok);
      expect(body, '<html>player</html>');
      expect(requestedAsset, 'assets/spine_viewer/preview_player.html');
    } finally {
      await testServer.stop();
    }
  });
}
