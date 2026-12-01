import 'dart:io';

import 'package:path/path.dart' as p;

import '../models/mod_entry.dart';

/// Scan folder mod BrownDust 2 secara rekursif (read-only, tidak pernah
/// menulis atau mengubah file di folder mod).
///
/// Aturan: tiap file skeleton `.skel` atau `.json` di satu folder, yang
/// punya (atau seharusnya punya) file `.atlas` dan `.png` dengan basename
/// yang sama di folder yang sama, dihitung sebagai 1 mod.
class ModScanner {
  /// Scan [rootPath] secara rekursif. Kembalikan daftar mod, diurutkan
  /// berdasarkan nama (A–Z).
  static Future<List<ModEntry>> scan(String rootPath) async {
    final root = Directory(rootPath);
    if (!await root.exists()) return const [];

    final entries = <ModEntry>[];
    await for (final entity in root.list(recursive: true, followLinks: false)) {
      if (entity is! File) continue;
      final lower = entity.path.toLowerCase();
      if (!lower.endsWith('.skel') && !lower.endsWith('.json')) continue;
      // Abaikan file .json yang jelas bukan skeleton Spine: file json
      // tanpa pasangan .atlas di folder yang sama tetap dihitung (status
      // "Kurang"), tapi file json yang namanya umum seperti
      // `characters.json` di folder root aplikasi bukan mod — itu hanya
      // relevan kalau user memilih folder game, bukan folder mod.
      // Aturan praktis: skeleton .json harus punya basename yang sama
      // dengan setidaknya satu kandidat .atlas/.png, ATAU namanya diawali
      // `char`/mengandung angka. Supaya tidak membuang mod .json yang
      // atlas-nya hilang, tetap hitung semua .json — status Kurang akan
      // menjelaskan ke user. Pengecualian: file bernama persis
      // `characters.json` diabaikan karena itu file indeks, bukan skeleton.
      if (p.basename(lower) == 'characters.json') continue;

      final dir = p.dirname(entity.path);
      final base = p.withoutExtension(entity.path);
      final atlasFile = File('$base.atlas');
      final pngFile = File('$base.png');
      final atlasExists = await atlasFile.exists();
      final pngExists = await pngFile.exists();

      var total = await _fileSize(entity);
      if (atlasExists) total += await _fileSize(atlasFile);
      if (pngExists) total += await _fileSize(pngFile);

      // Nama mod = nama folder tempat file berada, kecuali folder itu
      // adalah folder root yang dipilih — pakai basename skeleton.
      final folderName = p.basename(dir);
      final name = p.equals(p.normalize(dir), p.normalize(rootPath))
          ? p.basenameWithoutExtension(entity.path)
          : folderName;

      entries.add(ModEntry(
        name: name,
        folderPath: dir,
        skeletonPath: entity.path,
        atlasPath: atlasExists ? atlasFile.path : null,
        pngPath: pngExists ? pngFile.path : null,
        totalBytes: total,
      ));
    }

    entries.sort((a, b) =>
        a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return entries;
  }

  /// Cari satu set Spine untuk satu file skeleton: atlas + png
  /// se-nama di folder yang sama. Dipakai "Buka 1 File".
  static Future<ModEntry?> fromSingleSkeleton(String skeletonPath) async {
    final file = File(skeletonPath);
    if (!await file.exists()) return null;
    final lower = skeletonPath.toLowerCase();
    if (!lower.endsWith('.skel') && !lower.endsWith('.json')) return null;

    final dir = p.dirname(skeletonPath);
    final base = p.withoutExtension(skeletonPath);
    final atlasFile = File('$base.atlas');
    final pngFile = File('$base.png');
    final atlasExists = await atlasFile.exists();
    final pngExists = await pngFile.exists();

    var total = await _fileSize(file);
    if (atlasExists) total += await _fileSize(atlasFile);
    if (pngExists) total += await _fileSize(pngFile);

    return ModEntry(
      name: p.basenameWithoutExtension(skeletonPath),
      folderPath: dir,
      skeletonPath: skeletonPath,
      atlasPath: atlasExists ? atlasFile.path : null,
      pngPath: pngExists ? pngFile.path : null,
      totalBytes: total,
    );
  }

  static Future<int> _fileSize(File file) async {
    try {
      return await file.length();
    } catch (_) {
      return 0;
    }
  }
}
