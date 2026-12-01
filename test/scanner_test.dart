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
}
