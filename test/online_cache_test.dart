import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:bd2_viewer/models/online_character.dart';
import 'package:bd2_viewer/services/atlas_parser.dart';
import 'package:bd2_viewer/services/online_cache.dart';
import 'package:flutter_test/flutter_test.dart';

import 'spine_version_test.dart' show fakeSkel;

const _lathel = OnlineCharacter(
  id: '000101',
  charName: 'Lathel',
  costumeName: 'Herb Tracker',
  spine: 'char000101',
  cutscene: 'cutscene_char000101',
  dating: '',
  audio: 'Char000101_BattleReady',
);

const _lathelTwoPages = OnlineCharacter(
  id: '000102',
  charName: 'Dua Halaman',
  costumeName: 'Tes',
  spine: 'char000102',
  cutscene: '',
  dating: '',
  audio: '',
);

const _missing = OnlineCharacter(
  id: '999999',
  charName: 'Tidak Ada',
  costumeName: '?',
  spine: 'char999999',
  cutscene: '',
  dating: '',
  audio: '',
);

const _singlePageAtlas = '''
char000101.png
size:2048,512
filter:Linear,Linear
Cloak_1
bounds:1358,2,391,458
''';

const _twoPageAtlas = '''
char000102.png
size:1024,1024
filter:Linear,Linear
head
bounds:0,0,100,100
char000102_2.png
size:512,512
filter:Linear,Linear
body
bounds:0,0,50,50
''';

/// Server HTTP lokal palsu yang berperan sebagai raw.githubusercontent.com.
class _FakeRemote {
  _FakeRemote(this.server);

  final HttpServer server;
  final requestCounts = <String, int>{};

  String get baseUrl =>
      'http://127.0.0.1:${server.port}/spines';

  Future<void> handle(HttpRequest request) async {
    final path = request.uri.path;
    requestCounts.update(path, (v) => v + 1, ifAbsent: () => 1);
    final response = request.response;
    try {
      if (path == '/spines/000101/char000101.atlas') {
        response
          ..statusCode = HttpStatus.ok
          ..headers.contentType = ContentType.text
          ..write(_singlePageAtlas);
      } else if (path == '/spines/000101/char000101.skel') {
        response
          ..statusCode = HttpStatus.ok
          ..headers.contentType = ContentType.binary
          ..add(fakeSkel('4.1.11'));
      } else if (path == '/spines/000101/char000101.png') {
        response
          ..statusCode = HttpStatus.ok
          ..headers.contentType = ContentType('image', 'png')
          ..add(Uint8List.fromList(List.filled(100, 7)));
      } else if (path == '/spines/000102/char000102.atlas') {
        response
          ..statusCode = HttpStatus.ok
          ..headers.contentType = ContentType.text
          ..write(_twoPageAtlas);
      } else if (path == '/spines/000102/char000102.skel') {
        response
          ..statusCode = HttpStatus.ok
          ..headers.contentType = ContentType.binary
          ..add(fakeSkel('4.2.0'));
      } else if (path == '/spines/000102/char000102.png' ||
          path == '/spines/000102/char000102_2.png') {
        response
          ..statusCode = HttpStatus.ok
          ..headers.contentType = ContentType('image', 'png')
          ..add(Uint8List.fromList(List.filled(50, 9)));
      } else {
        response.statusCode = HttpStatus.notFound;
        response.write('tidak ada');
      }
    } finally {
      await response.close();
    }
  }

  static Future<_FakeRemote> start() async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final fake = _FakeRemote(server);
    server.listen(fake.handle);
    return fake;
  }

  Future<void> stop() => server.close(force: true);
}

void main() {
  late _FakeRemote remote;
  late Directory temp;
  late OnlineCache cache;

  setUp(() async {
    remote = await _FakeRemote.start();
    temp = Directory.systemTemp.createTempSync('bd2_online_cache_test_');
    cache = OnlineCache(rootDir: temp, baseUrl: remote.baseUrl);
  });

  tearDown(() async {
    await remote.stop();
    if (temp.existsSync()) temp.deleteSync(recursive: true);
  });

  test('AtlasParser: satu halaman + dua halaman + nama region .png diabaikan',
      () {
    expect(AtlasParser.pageImages(_singlePageAtlas), ['char000101.png']);
    expect(
      AtlasParser.pageImages(_twoPageAtlas),
      ['char000102.png', 'char000102_2.png'],
    );
    // Nama region yang berakhiran .png tapi tidak diikuti "size:"
    // bukan halaman texture.
    const tricky = '''
char000103.png
size:512,512
filter:Linear,Linear
icon.png
bounds:0,0,10,10
''';
    expect(AtlasParser.pageImages(tricky), ['char000103.png']);
  });

  test('download sukses: file lengkap, versi Spine 4.1.11 terdeteksi',
      () async {
    final variant = _lathel.variants.first;
    var progressCalls = 0;
    final done = await cache.download(
      _lathel,
      variant,
      onProgress: (_, _) => progressCalls++,
    );

    expect(done.spineVersion, '4.1.11');
    expect(done.modEntry.isComplete, isTrue);
    expect(done.modEntry.name, contains('Lathel'));
    expect(File(done.modEntry.skeletonPath).existsSync(), isTrue);
    expect(File(done.modEntry.atlasPath!).existsSync(), isTrue);
    expect(File(done.modEntry.pngPath!).existsSync(), isTrue);
    expect(progressCalls, greaterThan(0));

    final metaFile = File('${cache.dirFor(_lathel, variant).path}/metadata.json');
    expect(metaFile.existsSync(), isTrue);
    final meta = jsonDecode(metaFile.readAsStringSync());
    expect(meta['spineVersion'], '4.1.11');
    expect(meta['id'], '000101');
  });

  test('download kedua tanpa force tidak memanggil server lagi', () async {
    final variant = _lathel.variants.first;
    await cache.download(_lathel, variant);
    final countsAfterFirst = Map<String, int>.from(remote.requestCounts);

    final done = await cache.download(_lathel, variant);
    expect(done.spineVersion, '4.1.11');
    expect(remote.requestCounts, countsAfterFirst);
  });

  test('download dengan force memanggil server lagi', () async {
    final variant = _lathel.variants.first;
    await cache.download(_lathel, variant);
    final before = remote.requestCounts['/spines/000101/char000101.atlas'] ?? 0;

    await cache.download(_lathel, variant, force: true);
    expect(
      remote.requestCounts['/spines/000101/char000101.atlas'],
      greaterThan(before),
    );
  });

  test('atlas dua halaman: kedua PNG ikut ter-download', () async {
    final variant = _lathelTwoPages.variants.first;
    final done = await cache.download(_lathelTwoPages, variant);

    expect(done.spineVersion, '4.2.0');
    final dir = cache.dirFor(_lathelTwoPages, variant);
    expect(File('${dir.path}/char000102.png').existsSync(), isTrue);
    expect(File('${dir.path}/char000102_2.png').existsSync(), isTrue);
  });

  test('karakter tidak ada (404) melempar dan tidak meninggalkan folder',
      () async {
    final variant = _missing.variants.first;
    expect(
      () => cache.download(_missing, variant),
      throwsA(isA<OnlineDownloadException>()),
    );
    expect(cache.dirFor(_missing, variant).existsSync(), isFalse);
    expect(await cache.cached(_missing, variant), isNull);
  });

  test('delete dan deleteAll menghapus cache', () async {
    final variant = _lathel.variants.first;
    await cache.download(_lathel, variant);
    expect(await cache.cached(_lathel, variant), isNotNull);

    await cache.delete(_lathel, variant);
    expect(await cache.cached(_lathel, variant), isNull);

    await cache.download(_lathel, variant);
    await cache.download(_lathelTwoPages, _lathelTwoPages.variants.first);
    expect((await cache.listCached()).length, 2);
    await cache.deleteAll();
    expect(await cache.listCached(), isEmpty);
  });
}
