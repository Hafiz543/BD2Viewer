import 'dart:io';

import 'package:bd2_viewer/services/online_catalog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// Cuplikan format ASLI character_list.ts Jelosus2/BD2-L2D-Viewer
/// (struktur + contoh entri nyata, dipotong jadi 3 entri), termasuk
/// daftar angka di awal file yang harus diabaikan parser.
const _fixture = '''
1, 2, 3, 4, 5, 6, 7, 8, 9, 10,
export default {
  "000101": {
    "charName": "Lathel",
    "costumeName": "Herb Tracker",
    "spine": "char000101",
    "cutscene": "cutscene_char000101",
    "dating": "",
    "audio": "Char000101_BattleReady"
  },
  "101101_c": {
    "charName": "Seir",
    "costumeName": "Demon's Daughter (Censored)",
    "spine": "char101101_c",
    "cutscene": "",
    "dating": "",
    "audio": "Char101101_BattleReady"
  },
  "400056": {
    "charName": "Eleanor (Npc)",
    "costumeName": "???",
    "spine": "npc000005",
    "cutscene": "",
    "dating": "",
    "audio": ""
  }
}
''';

void main() {
  test('parse cuplikan character_list.ts: 3 entri ter-parse benar', () {
    final list = OnlineCatalog.parseCharacterList(_fixture);

    expect(list, hasLength(3));

    final lathel = list.firstWhere((c) => c.id == '000101');
    expect(lathel.charName, 'Lathel');
    expect(lathel.costumeName, 'Herb Tracker');
    expect(lathel.spine, 'char000101');
    expect(lathel.cutscene, 'cutscene_char000101');
    expect(lathel.dating, isEmpty);
    expect(lathel.isNpc, isFalse);
    // Lathel punya varian Utama + Cutscene.
    expect(lathel.variants.map((v) => v.label).toList(),
        ['Utama', 'Cutscene']);
    expect(lathel.variants.first.baseName, 'char000101');
    expect(lathel.variants[1].baseName, 'cutscene_char000101');
    expect(lathel.variants[1].subfolder, 'cutscene');
  });

  test('parse: ID dengan suffix _c dipertahankan, NPC terdeteksi', () {
    final list = OnlineCatalog.parseCharacterList(_fixture);

    final seir = list.firstWhere((c) => c.id == '101101_c');
    expect(seir.spine, 'char101101_c');
    expect(seir.costumeName, "Demon's Daughter (Censored)");

    final eleanor = list.firstWhere((c) => c.id == '400056');
    expect(eleanor.isNpc, isTrue);
    expect(eleanor.spine, 'npc000005');
    expect(eleanor.variants, hasLength(1));
  });

  test('parse: daftar angka di awal file diabaikan, entri tanpa spine dibuang',
      () {
    const source = '''
1, 2, 3,
export default {
  "000001": {
    "charName": "Tanpa Spine",
    "costumeName": "?",
    "spine": "",
    "cutscene": "",
    "dating": "",
    "audio": ""
  },
  "000002": {
    "charName": "Ada Spine",
    "costumeName": "?",
    "spine": "char000002",
    "cutscene": "",
    "dating": "",
    "audio": ""
  }
}
''';
    final list = OnlineCatalog.parseCharacterList(source);
    expect(list.map((c) => c.id).toList(), ['000002']);
  });

  test('fetchFresh memakai MockClient lalu loadCached membaca cache', () async {
    final temp = Directory.systemTemp.createTempSync('bd2_catalog_test_');
    try {
      final client = MockClient((request) async {
        expect(request.url.toString(), OnlineCatalog.catalogUrl);
        return http.Response(_fixture, 200);
      });

      final fresh = await OnlineCatalog.fetchFresh(
        client: client,
        cacheDir: temp,
      );
      expect(fresh.fromCache, isFalse);
      expect(fresh.characters, hasLength(3));

      final cached = await OnlineCatalog.loadCached(temp);
      expect(cached, isNotNull);
      expect(cached!.fromCache, isTrue);
      expect(cached.characters, hasLength(3));
      expect(cached.fetchedAt, isNotNull);
    } finally {
      if (temp.existsSync()) temp.deleteSync(recursive: true);
    }
  });

  test('fetchFresh HTTP 404 melempar OnlineCatalogException', () async {
    final temp = Directory.systemTemp.createTempSync('bd2_catalog_test_');
    try {
      final client = MockClient((_) async => http.Response('Not Found', 404));
      expect(
        () => OnlineCatalog.fetchFresh(client: client, cacheDir: temp),
        throwsA(isA<OnlineCatalogException>()),
      );
      expect(await OnlineCatalog.loadCached(temp), isNull);
    } finally {
      if (temp.existsSync()) temp.deleteSync(recursive: true);
    }
  });
}
