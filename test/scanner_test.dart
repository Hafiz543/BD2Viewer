import 'dart:io';

import 'package:bd2_viewer/services/mod_scanner.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

Directory _makeModDir(Directory root, String folder, String base) {
  final dir = Directory(p.join(root.path, folder))..createSync(recursive: true);
  return dir;
}

void _write(File file, String content) => file.writeAsStringSync(content);

void main() {
  late Directory temp;

  setUp(() {
    temp = Directory.systemTemp.createTempSync('bd2_scanner_test_');
  });

  tearDown(() {
    if (temp.existsSync()) temp.deleteSync(recursive: true);
  });

  test('set lengkap .skel + .atlas + .png terdeteksi sebagai mod Lengkap', () async {
    final dir = _makeModDir(temp, 'Lathel', 'char000104');
    _write(File(p.join(dir.path, 'char000104.skel')), 'skel-dummy');
    _write(File(p.join(dir.path, 'char000104.atlas')), 'atlas-dummy');
    _write(File(p.join(dir.path, 'char000104.png')), 'png-dummy');

    final mods = await ModScanner.scan(temp.path);

    expect(mods, hasLength(1));
    expect(mods.first.name, 'Lathel');
    expect(mods.first.isComplete, isTrue);
    expect(mods.first.missingFiles, isEmpty);
    expect(mods.first.statusLabel, 'Lengkap');
    expect(mods.first.totalBytes, greaterThan(0));
  });

  test('set kurang .atlas terdeteksi dengan status Kurang', () async {
    final dir = _makeModDir(temp, 'Other', 'char000200');
    _write(File(p.join(dir.path, 'char000200.skel')), 'skel-dummy');
    _write(File(p.join(dir.path, 'char000200.png')), 'png-dummy');

    final mods = await ModScanner.scan(temp.path);

    expect(mods, hasLength(1));
    expect(mods.first.isComplete, isFalse);
    expect(mods.first.missingFiles, contains('.atlas'));
    expect(mods.first.missingFiles, isNot(contains('.png')));
    expect(mods.first.statusLabel, contains('.atlas'));
  });

  test('set .json dihitung sebagai mod', () async {
    final dir = _makeModDir(temp, 'Ketiga', 'char000300');
    _write(File(p.join(dir.path, 'char000300.json')), '{"skeleton":{}}');
    _write(File(p.join(dir.path, 'char000300.atlas')), 'atlas-dummy');
    _write(File(p.join(dir.path, 'char000300.png')), 'png-dummy');

    final mods = await ModScanner.scan(temp.path);

    expect(mods, hasLength(1));
    expect(mods.first.isSkeletonBinary, isFalse);
    expect(mods.first.isComplete, isTrue);
  });

  test('beberapa mod di-scan dan diurutkan berdasarkan nama', () async {
    for (final entry in {
      'Zeta': 'char000900',
      'Alpha': 'char000100',
    }.entries) {
      final dir = _makeModDir(temp, entry.key, entry.value);
      _write(File(p.join(dir.path, '${entry.value}.skel')), 'x');
      _write(File(p.join(dir.path, '${entry.value}.atlas')), 'x');
      _write(File(p.join(dir.path, '${entry.value}.png')), 'x');
    }

    final mods = await ModScanner.scan(temp.path);

    expect(mods.map((m) => m.name).toList(), ['Alpha', 'Zeta']);
  });

  test('folder kosong menghasilkan daftar kosong', () async {
    final mods = await ModScanner.scan(temp.path);
    expect(mods, isEmpty);
  });

  test('Buka 1 File: dari satu .skel ketemu atlas + png saudaranya', () async {
    final dir = _makeModDir(temp, 'Solo', 'char000400');
    final skel = File(p.join(dir.path, 'char000400.skel'))
      ..writeAsStringSync('skel');
    _write(File(p.join(dir.path, 'char000400.atlas')), 'atlas');
    _write(File(p.join(dir.path, 'char000400.png')), 'png');

    final mod = await ModScanner.fromSingleSkeleton(skel.path);

    expect(mod, isNotNull);
    expect(mod!.name, 'char000400');
    expect(mod.isComplete, isTrue);
    expect(mod.atlasPath, isNotNull);
    expect(mod.pngPath, isNotNull);
  });

  test('Buka 1 File: file bukan skeleton menghasilkan null', () async {
    final file = File(p.join(temp.path, 'bukan.txt'))
      ..writeAsStringSync('hello');
    expect(await ModScanner.fromSingleSkeleton(file.path), isNull);
  });

  test('atlas beda basename tetap terdeteksi sebagai mod Lengkap', () async {
    final dir = _makeModDir(temp, 'Diana', 'x');
    _write(File(p.join(dir.path, 'diana_main.skel')), 'skel');
    _write(File(p.join(dir.path, 'diana_other.atlas')), 'atlas');
    _write(File(p.join(dir.path, 'diana_main.png')), 'png');

    final mods = await ModScanner.scan(temp.path);

    expect(mods, hasLength(1));
    expect(mods.first.isComplete, isTrue);
    expect(mods.first.atlasPath, endsWith('diana_other.atlas'));
  });

  test('PNG yang dirujuk atlas di subfolder tetap ketemu', () async {
    final dir = _makeModDir(temp, 'Eclipse', 'x');
    final sub = Directory(p.join(dir.path, 'textures'))..createSync();
    _write(File(p.join(dir.path, 'eclipse.skel')), 'skel');
    _write(
      File(p.join(dir.path, 'eclipse.atlas')),
      'tex.png\nsize:512,512\nfilter:Linear,Linear\nregion\n',
    );
    _write(File(p.join(sub.path, 'tex.png')), 'png');

    final mods = await ModScanner.scan(temp.path);

    expect(mods, hasLength(1));
    expect(mods.first.isComplete, isTrue);
    expect(mods.first.pngPath, contains('textures'));
  });

  test('ekstensi huruf besar .SKEL tetap terdeteksi', () async {
    final dir = _makeModDir(temp, 'Caps', 'x');
    _write(File(p.join(dir.path, 'CHAR001.SKEL')), 'skel');
    _write(File(p.join(dir.path, 'CHAR001.atlas')), 'atlas');
    _write(File(p.join(dir.path, 'CHAR001.png')), 'png');

    final mods = await ModScanner.scan(temp.path);

    expect(mods, hasLength(1));
    expect(mods.first.isComplete, isTrue);
  });

  test('beberapa skeleton dalam satu folder masing-masing 1 mod',
      () async {
    final dir = _makeModDir(temp, 'Bundle', 'x');
    for (final base in ['a_one', 'a_two']) {
      _write(File(p.join(dir.path, '$base.skel')), 'skel');
      _write(File(p.join(dir.path, '$base.atlas')), 'atlas');
      _write(File(p.join(dir.path, '$base.png')), 'png');
    }

    final mods = await ModScanner.scan(temp.path);

    expect(mods, hasLength(2));
    expect(mods.map((m) => m.name).toSet(), {'a_one', 'a_two'});
  });

  test('scanDetailed: folder kosong memberi diagnosa, bukan diam-diam []',
      () async {
    final result = await ModScanner.scanDetailed(temp.path);

    expect(result.mods, isEmpty);
    expect(result.rootExists, isTrue);
    expect(result.listable, isTrue);
    expect(result.filesSeen, 0);
    expect(result.error, isNull);
  });

  test('scanDetailed: folder tidak ada dilaporkan rootExists false',
      () async {
    final result =
        await ModScanner.scanDetailed(p.join(temp.path, 'tidak-ada'));

    expect(result.mods, isEmpty);
    expect(result.rootExists, isFalse);
    expect(result.listable, isFalse);
  });

  test('scanDetailed menghitung file yang terlihat', () async {
    final dir = _makeModDir(temp, 'Satu', 'x');
    _write(File(p.join(dir.path, 'a.skel')), 'skel');
    _write(File(p.join(dir.path, 'b.txt')), 'bukan mod');

    final result = await ModScanner.scanDetailed(temp.path);

    expect(result.mods, hasLength(1));
    expect(result.filesSeen, 2);
  });

  test('Buka 1 File: atlas beda basename tetap ketemu', () async {
    final dir = _makeModDir(temp, 'Solo2', 'x');
    final skel = File(p.join(dir.path, 'hero.skel'))
      ..writeAsStringSync('skel');
    _write(File(p.join(dir.path, 'hero_atlas.atlas')), 'atlas');
    _write(File(p.join(dir.path, 'hero.png')), 'png');

    final mod = await ModScanner.fromSingleSkeleton(skel.path);

    expect(mod, isNotNull);
    expect(mod!.isComplete, isTrue);
    expect(mod.atlasPath, endsWith('hero_atlas.atlas'));
  });
}
