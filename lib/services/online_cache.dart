import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

import '../models/mod_entry.dart';
import '../models/online_character.dart';
import 'atlas_parser.dart';
import 'spine_version.dart';

/// Cache + downloader aset Spine online dari repo
/// Jelosus2/BD2-L2D-Viewer.
///
/// Pola URL yang terbukti (dicek langsung ke raw.githubusercontent.com,
/// 2026-12-01):
/// - Folder aset = ID karakter: `src/assets/spines/<id>/`
///   (termasuk varian `_c`, mis. folder `101101_c`).
/// - File utama: `<spine>.skel` + `<spine>.atlas` + PNG yang disebut
///   di atlas (mis. folder `000101`, file `char000101.*`).
/// - Cutscene: `<id>/cutscene/<cutscene>.skel/.atlas/.png`.
/// - Dating: `<id>/dating/<dating>.skel/.atlas/.png`.
/// - NPC: folder tetap ID (mis. `400056`), file bernama sesuai field
///   `spine` (mis. `npc000005.*`).
///
/// Kalau folder `<id>` tidak ketemu (404), downloader mencoba folder
/// `<spine>` sebagai fallback. Skeleton dicoba `.skel` dulu, lalu
/// `.json`.
///
/// File tersimpan permanen di `[rootDir]/<cacheKey>/` (biasanya di
/// dalam getApplicationDocumentsDirectory()/online). Akses kedua tidak
/// download ulang: kalau metadata + semua file sudah lengkap, cache
/// langsung dipakai. Download baru ditulis ke folder `.tmp` dulu, baru
/// dipindah ke folder final kalau semua file berhasil — jadi cache lama
/// tidak rusak kalau download gagal di tengah jalan. Tidak pernah
/// menulis ke folder mod lokal user.
class OnlineCache {
  OnlineCache({
    required this.rootDir,
    this.baseUrl = defaultBaseUrl,
    this._client,
  });

  static const String defaultBaseUrl =
      'https://raw.githubusercontent.com/Jelosus2/BD2-L2D-Viewer/main/'
      'src/assets/spines';

  final Directory rootDir;
  final String baseUrl;
  final http.Client? _client;

  static const String _metadataFileName = 'metadata.json';

  Directory dirFor(OnlineCharacter character, OnlineVariant variant) {
    return Directory(
      p.join(rootDir.path, variant.cacheKey(character.id)),
    );
  }

  /// Kembalikan set yang sudah tersimpan lengkap, atau `null` kalau
  /// belum di-download / tidak lengkap / metadata rusak.
  Future<CachedSet?> cached(
    OnlineCharacter character,
    OnlineVariant variant,
  ) async {
    final dir = dirFor(character, variant);
    final metaFile = File(p.join(dir.path, _metadataFileName));
    if (!await metaFile.exists()) return null;
    try {
      final meta = jsonDecode(await metaFile.readAsString());
      if (meta is! Map<String, dynamic>) return null;
      final files = (meta['files'] as List?)?.cast<String>() ?? [];
      if (files.isEmpty) return null;
      var total = 0;
      for (final name in files) {
        final file = File(p.join(dir.path, name));
        if (!await file.exists()) return null;
        final size = await file.length();
        if (size == 0) return null;
        total += size;
      }
      final skeletonName = files.firstWhere(
        (f) => f.toLowerCase().endsWith('.skel') ||
            f.toLowerCase().endsWith('.json'),
        orElse: () => '',
      );
      if (skeletonName.isEmpty) return null;
      final atlasName = files.firstWhere(
        (f) => f.toLowerCase().endsWith('.atlas'),
        orElse: () => '',
      );
      final pngNames =
          files.where((f) => f.toLowerCase().endsWith('.png')).toList();
      return CachedSet(
        character: character,
        variant: variant,
        spineVersion: meta['spineVersion'] as String?,
        downloadedAt: meta['downloadedAt'] != null
            ? DateTime.tryParse(meta['downloadedAt'] as String)
            : null,
        modEntry: ModEntry(
          name: _displayName(character, variant),
          folderPath: dir.path,
          skeletonPath: p.join(dir.path, skeletonName),
          atlasPath: atlasName.isEmpty ? null : p.join(dir.path, atlasName),
          pngPath: pngNames.isEmpty ? null : p.join(dir.path, pngNames.first),
          totalBytes: total,
        ),
      );
    } catch (_) {
      return null;
    }
  }

  /// Download satu set Spine. Kalau sudah tersimpan lengkap dan
  /// [force] false, langsung kembalikan cache tanpa download ulang.
  /// [onProgress] dipanggil dengan (byte diterima kumulatif,
  /// total byte kalau diketahui dari Content-Length).
  Future<CachedSet> download(
    OnlineCharacter character,
    OnlineVariant variant, {
    bool force = false,
    void Function(int received, int? total)? onProgress,
  }) async {
    if (!force) {
      final existing = await cached(character, variant);
      if (existing != null) return existing;
    }

    final client = _client ?? http.Client();
    final ownedClient = _client == null;
    try {
      // 1) Cari folder yang benar: <id> dulu, lalu <spine>.
      String? folder;
      String? atlasText;
      for (final candidate in [character.id, character.spine]) {
        final url = _fileUrl(character, variant, candidate, 'atlas');
        final text = await _getText(client, url);
        if (text != null) {
          folder = candidate;
          atlasText = text;
          break;
        }
      }
      if (folder == null || atlasText == null) {
        throw OnlineDownloadException(
          'File .atlas untuk ${character.displayName} tidak ditemukan '
          'di GitHub (dicoba folder ${character.id} dan '
          '${character.spine}). Mungkin karakter ini belum ada '
          'asetnya di repo Jelosus2.',
        );
      }

      final pngNames = AtlasParser.pageImages(atlasText);
      if (pngNames.isEmpty) {
        throw OnlineDownloadException(
          'File .atlas ${character.displayName} tidak menyebut file PNG.',
        );
      }

      // 2) Skeleton: .skel dulu, lalu .json.
      Uint8List? skeletonBytes;
      String? skeletonName;
      for (final ext in ['skel', 'json']) {
        final url = _fileUrl(character, variant, folder, ext);
        final bytes = await _getBytes(client, url);
        if (bytes != null) {
          skeletonBytes = bytes;
          skeletonName = '${variant.baseName}.$ext';
          break;
        }
      }
      if (skeletonBytes == null || skeletonName == null) {
        throw OnlineDownloadException(
          'File skeleton ${variant.baseName}.skel/.json tidak ditemukan.',
        );
      }
      final spineVersion = skeletonName.toLowerCase().endsWith('.skel')
          ? SpineVersion.detectFromBytes(skeletonBytes)
          : SpineVersion.detectFromJson(
              jsonDecode(utf8.decode(skeletonBytes)) as Map<String, dynamic>,
            );

      // 3) Download semua PNG dari atlas (dengan progress).
      final atlasBytes = utf8.encode(atlasText);
      final files = <String, List<int>>{
        skeletonName: skeletonBytes,
        '${variant.baseName}.atlas': atlasBytes,
      };
      var received = skeletonBytes.length + atlasBytes.length;
      var knownTotal = received;
      for (final pngName in pngNames) {
        final url = _fileUrl(character, variant, folder, null,
            fileName: pngName);
        final result = await _getBytesWithProgress(
          client,
          url,
          baseReceived: received,
          onProgress: onProgress,
        );
        if (result == null) {
          throw OnlineDownloadException(
            'File gambar $pngName tidak bisa di-download (HTTP bukan 200).',
          );
        }
        files[pngName] = result.bytes;
        received += result.bytes.length;
        knownTotal += result.total ?? result.bytes.length;
      }
      onProgress?.call(received, knownTotal);

      // 4) Tulis ke folder .tmp, lalu pindah ke folder final.
      final tmpDir = Directory(
        p.join(rootDir.path,
            '${variant.cacheKey(character.id)}.tmp-${DateTime.now().millisecondsSinceEpoch}'),
      );
      await tmpDir.create(recursive: true);
      try {
        for (final entry in files.entries) {
          await File(p.join(tmpDir.path, entry.key))
              .writeAsBytes(entry.value);
        }
        final fileNames = files.keys.toList();
        await File(p.join(tmpDir.path, _metadataFileName)).writeAsString(
          jsonEncode({
            'id': character.id,
            'charName': character.charName,
            'costumeName': character.costumeName,
            'spine': character.spine,
            'variant': variant.kind.name,
            'variantLabel': variant.label,
            'baseName': variant.baseName,
            'spineVersion': spineVersion,
            'downloadedAt': DateTime.now().toIso8601String(),
            'files': fileNames,
          }),
        );
        final finalDir = dirFor(character, variant);
        if (await finalDir.exists()) {
          await finalDir.delete(recursive: true);
        }
        await tmpDir.rename(finalDir.path);
      } catch (e) {
        if (await tmpDir.exists()) {
          await tmpDir.delete(recursive: true);
        }
        rethrow;
      }

      final done = await cached(character, variant);
      if (done == null) {
        throw OnlineDownloadException(
          'Download selesai tapi cache tidak bisa dibaca kembali.',
        );
      }
      return done;
    } finally {
      if (ownedClient) client.close();
    }
  }

  /// Hapus satu set yang tersimpan.
  Future<void> delete(
    OnlineCharacter character,
    OnlineVariant variant,
  ) async {
    final dir = dirFor(character, variant);
    if (await dir.exists()) await dir.delete(recursive: true);
  }

  /// Hapus semua cache online (katalog ikut terhapus? tidak — hanya
  /// folder aset; katalog ada di file catalog.json di rootDir).
  Future<void> deleteAll() async {
    if (!await rootDir.exists()) return;
    await for (final entity in rootDir.list()) {
      if (entity is Directory) {
        await entity.delete(recursive: true);
      }
    }
  }

  /// Daftar semua set yang tersimpan (dibaca dari metadata.json).
  /// Karakter/varian yang metadata-nya tidak lengkap diabaikan.
  Future<List<CachedSet>> listCached() async {
    final result = <CachedSet>[];
    if (!await rootDir.exists()) return result;
    await for (final entity in rootDir.list()) {
      if (entity is! Directory) continue;
      final metaFile =
          File(p.join(entity.path, _metadataFileName));
      if (!await metaFile.exists()) continue;
      try {
        final meta = jsonDecode(await metaFile.readAsString());
        if (meta is! Map<String, dynamic>) continue;
        final character = OnlineCharacter(
          id: meta['id'] as String? ?? '',
          charName: meta['charName'] as String? ?? '',
          costumeName: meta['costumeName'] as String? ?? '',
          spine: meta['spine'] as String? ?? '',
          cutscene: '',
          dating: '',
          audio: '',
        );
        final kindName = meta['variant'] as String? ?? 'main';
        final kind = OnlineVariantKind.values.firstWhere(
          (k) => k.name == kindName,
          orElse: () => OnlineVariantKind.main,
        );
        final variant = OnlineVariant(
          kind: kind,
          label: meta['variantLabel'] as String? ?? 'Utama',
          baseName: meta['baseName'] as String? ?? character.spine,
          subfolder: kind == OnlineVariantKind.cutscene
              ? 'cutscene'
              : kind == OnlineVariantKind.dating
                  ? 'dating'
                  : '',
        );
        final set = await cached(character, variant);
        if (set != null) result.add(set);
      } catch (_) {
        continue;
      }
    }
    return result;
  }

  /// Total ukuran semua cache online (byte).
  Future<int> totalCacheBytes() async {
    var total = 0;
    for (final set in await listCached()) {
      total += set.modEntry.totalBytes;
    }
    return total;
  }

  static String _displayName(
    OnlineCharacter character,
    OnlineVariant variant,
  ) {
    final base = character.displayName;
    if (variant.kind == OnlineVariantKind.main) return base;
    return '$base (${variant.label})';
  }

  /// URL satu file aset. [ext] = 'atlas'/'skel'/'json' (dibangun dari
  /// baseName), atau null kalau [fileName] sudah lengkap (mis. PNG).
  String _fileUrl(
    OnlineCharacter character,
    OnlineVariant variant,
    String folder,
    String? ext, {
    String? fileName,
  }) {
    final name = fileName ??
        (ext != null ? '${variant.baseName}.$ext' : variant.baseName);
    final segments = <String>[baseUrl, folder];
    if (variant.subfolder.isNotEmpty) segments.add(variant.subfolder);
    segments.add(name);
    return segments.join('/');
  }

  /// GET teks; `null` kalau status bukan 200.
  Future<String?> _getText(http.Client client, String url) async {
    try {
      final response = await client
          .get(Uri.parse(url))
          .timeout(const Duration(seconds: 60));
      if (response.statusCode != 200) return null;
      if (response.bodyBytes.isEmpty) return null;
      return utf8.decode(response.bodyBytes);
    } catch (_) {
      return null;
    }
  }

  /// GET byte; `null` kalau status bukan 200 / kosong / error.
  Future<Uint8List?> _getBytes(http.Client client, String url) async {
    try {
      final response = await client
          .get(Uri.parse(url))
          .timeout(const Duration(seconds: 120));
      if (response.statusCode != 200) return null;
      if (response.bodyBytes.isEmpty) return null;
      return response.bodyBytes;
    } catch (_) {
      return null;
    }
  }

  /// GET byte dengan progress streaming. `null` kalau gagal.
  Future<_DownloadedFile?> _getBytesWithProgress(
    http.Client client,
    String url, {
    required int baseReceived,
    void Function(int received, int? total)? onProgress,
  }) async {
    try {
      final request = http.Request('GET', Uri.parse(url));
      final streamed = await client
          .send(request)
          .timeout(const Duration(seconds: 120));
      if (streamed.statusCode != 200) return null;
      final total = streamed.contentLength;
      final chunks = <int>[];
      var received = 0;
      await for (final chunk in streamed.stream) {
        chunks.addAll(chunk);
        received += chunk.length;
        onProgress?.call(
          baseReceived + received,
          total != null && total >= 0 ? baseReceived + total : null,
        );
      }
      if (chunks.isEmpty) return null;
      return _DownloadedFile(
        bytes: Uint8List.fromList(chunks),
        total: total != null && total >= 0 ? total : null,
      );
    } catch (_) {
      return null;
    }
  }
}

class _DownloadedFile {
  const _DownloadedFile({required this.bytes, required this.total});
  final Uint8List bytes;
  final int? total;
}

/// Satu set Spine online yang tersimpan di cache lokal.
class CachedSet {
  const CachedSet({
    required this.character,
    required this.variant,
    required this.spineVersion,
    required this.downloadedAt,
    required this.modEntry,
  });

  final OnlineCharacter character;
  final OnlineVariant variant;

  /// Versi Spine lengkap (mis. `4.1.11`) atau null kalau tidak
  /// terdeteksi dari file skeleton.
  final String? spineVersion;
  final DateTime? downloadedAt;

  /// Entri mod yang bisa langsung dibuka di PreviewScreen.
  final ModEntry modEntry;
}

class OnlineDownloadException implements Exception {
  OnlineDownloadException(this.message);
  final String message;

  @override
  String toString() => message;
}
