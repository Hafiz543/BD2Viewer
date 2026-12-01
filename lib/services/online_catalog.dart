import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

import '../models/online_character.dart';

/// Katalog karakter online dari repo Jelosus2/BD2-L2D-Viewer.
///
/// Sumber: `src/utils/character_list.ts` di repo itu — file TypeScript
/// berisi `export default { "id": { "charName": ..., ... }, ... }`.
/// File ini diambil langsung dari GitHub (raw) setiap kali daftar
/// di-refresh, jadi selalu mengikuti update owner-nya. Kalau tidak ada
/// internet / fetch gagal, daftar terakhir yang tersimpan dipakai
/// (cache) dan UI menandainya sebagai "offline".
class OnlineCatalog {
  static const String catalogUrl =
      'https://raw.githubusercontent.com/Jelosus2/BD2-L2D-Viewer/main/'
      'src/utils/character_list.ts';

  static const String _cacheFileName = 'catalog.json';

  /// Ambil katalog segar dari GitHub, lalu simpan ke cache.
  /// Mengembalikan [CatalogResult] dengan `fromCache == false`.
  /// Melempar [OnlineCatalogException] kalau HTTP gagal / isi tidak
  /// bisa di-parse.
  static Future<CatalogResult> fetchFresh({
    http.Client? client,
    required Directory cacheDir,
  }) async {
    final ownedClient = client == null;
    final httpClient = client ?? http.Client();
    try {
      final response = await httpClient
          .get(Uri.parse(catalogUrl))
          .timeout(const Duration(seconds: 30));
      if (response.statusCode != 200) {
        throw OnlineCatalogException(
          'GitHub mengembalikan HTTP ${response.statusCode} '
          'saat mengambil daftar karakter.',
        );
      }
      final characters = parseCharacterList(response.body);
      if (characters.isEmpty) {
        throw OnlineCatalogException(
          'Daftar karakter dari GitHub kosong / tidak bisa dibaca.',
        );
      }
      final fetchedAt = DateTime.now();
      await _saveCache(cacheDir, response.body, fetchedAt);
      return CatalogResult(
        characters: characters,
        fetchedAt: fetchedAt,
        fromCache: false,
      );
    } finally {
      if (ownedClient) httpClient.close();
    }
  }

  /// Muat katalog dari cache lokal (kalau ada). `null` kalau belum
  /// pernah berhasil mengambil daftar.
  static Future<CatalogResult?> loadCached(Directory cacheDir) async {
    try {
      final file = File(p.join(cacheDir.path, _cacheFileName));
      if (!await file.exists()) return null;
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map<String, dynamic>) return null;
      final source = decoded['source'] as String?;
      final fetchedAtRaw = decoded['fetchedAt'] as String?;
      if (source == null || fetchedAtRaw == null) return null;
      final characters = parseCharacterList(source);
      if (characters.isEmpty) return null;
      return CatalogResult(
        characters: characters,
        fetchedAt: DateTime.parse(fetchedAtRaw),
        fromCache: true,
      );
    } catch (_) {
      return null;
    }
  }

  static Future<void> _saveCache(
    Directory cacheDir,
    String source,
    DateTime fetchedAt,
  ) async {
    await cacheDir.create(recursive: true);
    final file = File(p.join(cacheDir.path, _cacheFileName));
    await file.writeAsString(jsonEncode({
      'fetchedAt': fetchedAt.toIso8601String(),
      'source': source,
    }));
  }

  /// Parse isi `character_list.ts` menjadi daftar karakter.
  ///
  /// File itu diawali daftar angka (`1, 2, 3, ...`) lalu
  /// `export default { "id": { ... }, ... }`. Entri dikenali dari pola
  /// `"id": { ... }` (satu baris kunci + isi kurung kurawal); daftar
  /// angka di awal tidak cocok dengan pola ini sehingga terabaikan.
  /// Field yang kosong (`"cutscene": ""`) menjadi string kosong.
  static List<OnlineCharacter> parseCharacterList(String source) {
    final characters = <OnlineCharacter>[];
    final entryPattern =
        RegExp(r'"([^"]+)"\s*:\s*\{([^}]*)\}', multiLine: true);
    final fieldPattern =
        RegExp(r'"(\w+)"\s*:\s*"((?:[^"\\]|\\.)*)"');
    for (final match in entryPattern.allMatches(source)) {
      final id = match.group(1)!;
      final body = match.group(2)!;
      final fields = <String, String>{};
      for (final field in fieldPattern.allMatches(body)) {
        fields[field.group(1)!] = field.group(2)!;
      }
      final spine = fields['spine'] ?? '';
      // Entri tanpa spine bukan karakter Spine (abaikan).
      if (spine.isEmpty) continue;
      characters.add(OnlineCharacter(
        id: id,
        charName: fields['charName'] ?? '',
        costumeName: fields['costumeName'] ?? '',
        spine: spine,
        cutscene: fields['cutscene'] ?? '',
        dating: fields['dating'] ?? '',
        audio: fields['audio'] ?? '',
      ));
    }
    characters.sort((a, b) =>
        a.charName.toLowerCase().compareTo(b.charName.toLowerCase()));
    return characters;
  }
}

class CatalogResult {
  const CatalogResult({
    required this.characters,
    required this.fetchedAt,
    required this.fromCache,
  });

  final List<OnlineCharacter> characters;
  final DateTime fetchedAt;
  final bool fromCache;
}

class OnlineCatalogException implements Exception {
  OnlineCatalogException(this.message);
  final String message;

  @override
  String toString() => message;
}
