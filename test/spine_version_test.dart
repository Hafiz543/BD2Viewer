import 'dart:io';
import 'dart:typed_data';

import 'package:bd2_viewer/services/spine_version.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

/// Bangun byte file .skel palsu dengan header valid:
/// 8 byte hash + varint(panjang versi + 1) + string versi.
Uint8List fakeSkel(String version) {
  final versionBytes = version.codeUnits;
  // Panjang versi <= 127 di semua kasus nyata, jadi varint 1 byte.
  return Uint8List.fromList([
    0, 0, 0, 0, 0, 0, 0, 0,
    versionBytes.length + 1,
    ...versionBytes,
    // Isi skeleton dummy.
    1, 2, 3, 4, 5,
  ]);
}

void main() {
  test('header .skel 4.1.11 terdeteksi (contoh asli: Lathel char000101)', () {
    expect(SpineVersion.detectFromBytes(fakeSkel('4.1.11')), '4.1.11');
    expect(SpineVersion.majorMinor('4.1.11'), '4.1');
  });

  test('header .skel 4.2.120 terdeteksi', () {
    expect(SpineVersion.detectFromBytes(fakeSkel('4.2.120')), '4.2.120');
    expect(SpineVersion.majorMinor('4.2.120'), '4.2');
  });

  test('header .skel terlalu pendek / rusak menghasilkan null', () {
    expect(SpineVersion.detectFromBytes(Uint8List.fromList([1, 2, 3])),
        isNull);
    expect(
        SpineVersion.detectFromBytes(
            Uint8List.fromList([0, 0, 0, 0, 0, 0, 0, 0, 7, 52])),
        isNull);
  });

  test('versi selain 4.1/4.2 ditolak', () {
    expect(SpineVersion.detectFromBytes(fakeSkel('4.3.0')), isNull);
    expect(SpineVersion.detectFromBytes(fakeSkel('3.8.99')), isNull);
    expect(SpineVersion.detectFromBytes(fakeSkel('bukan-versi')), isNull);
  });

  test('JSON skeleton.spine terdeteksi', () {
    expect(
      SpineVersion.detectFromJson({
        'skeleton': {'spine': '4.1.11', 'hash': 'abc'}
      }),
      '4.1.11',
    );
    expect(SpineVersion.detectFromJson({'skeleton': {}}), isNull);
    expect(SpineVersion.detectFromJson({}), isNull);
    expect(
      SpineVersion.detectFromJson({
        'skeleton': {'spine': '4.0.0'}
      }),
      isNull,
    );
  });

  test('detectFile membaca .skel dan .json dari disk', () async {
    final temp = Directory.systemTemp.createTempSync('bd2_version_test_');
    try {
      final skel = File(p.join(temp.path, 'char000101.skel'))
        ..writeAsBytesSync(fakeSkel('4.1.11'));
      expect(await SpineVersion.detectFile(skel), '4.1.11');

      final json = File(p.join(temp.path, 'char000102.json'))
        ..writeAsStringSync(
            '{"skeleton": {"spine": "4.2.0", "hash": "x"}}');
      expect(await SpineVersion.detectFile(json), '4.2.0');

      expect(
        await SpineVersion.detectFile(File(p.join(temp.path, 'tidak-ada.skel'))),
        isNull,
      );
    } finally {
      if (temp.existsSync()) temp.deleteSync(recursive: true);
    }
  });
}
