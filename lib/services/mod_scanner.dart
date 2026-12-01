import 'dart:io';

import 'package:path/path.dart' as p;

import '../models/mod_entry.dart';
import 'atlas_parser.dart';
import 'scan_result.dart';

/// Scan folder mod BrownDust 2 secara rekursif (read-only, tidak pernah
/// menulis atau mengubah file di folder mod).
///
/// Toleran terhadap struktur folder mod asli yang berantakan:
/// - `.skel`/`.json` adalah mod walaupun `.atlas`/`.png`-nya tidak
///   se-nama: atlas dicari dulu yang se-nama, kalau tidak ada dipakai
///   atlas mana pun di folder yang sama.
/// - PNG dicari dari nama halaman di dalam file `.atlas` (bisa ada di
///   subfolder), kalau tidak ketemu dipakai PNG se-nama, kalau tidak
///   ada dipakai PNG mana pun di folder yang sama.
/// - Ekstensi huruf besar (`.SKEL`, `.JSON`) tetap dikenali.
/// - Beberapa skeleton dalam satu folder masing-masing dihitung 1 mod.
class ModScanner {
  /// Scan [rootPath] secara rekursif. Kembalikan daftar mod, diurutkan
  /// berdasarkan nama (A–Z).
  static Future<List<ModEntry>> scan(String rootPath) async {
    return (await scanDetailed(rootPath)).mods;
  }

  /// Seperti [scan], tapi dengan info diagnostik (berapa file terlihat,
  /// apakah folder bisa dibaca, error apa yang terjadi). Dipakai layar
  /// daftar mod supaya kalau hasilnya 0, user tahu kenapa.
  static Future<ScanResult> scanDetailed(String rootPath) async {
    final root = Directory(rootPath);
    if (!await root.exists()) {
      return const ScanResult(
        mods: [],
        filesSeen: 0,
        rootExists: false,
        listable: false,
      );
    }

    final files = <File>[];
    String? error;
    var listable = true;
    try {
      await for (final entity
          in root.list(recursive: true, followLinks: false)) {
        if (entity is File) files.add(entity);
      }
    } catch (e) {
      // Folder tidak bisa di-list seluruhnya (mis. izin ditolak di
      // tengah jalan). Jangan diam-diam mengembalikan [] — laporkan.
      listable = false;
      error = '$e';
    }

    final entries = _resolveAll(rootPath, files);
    return ScanResult(
      mods: entries,
      filesSeen: files.length,
      rootExists: true,
      listable: listable,
      error: error,
    );
  }

  static List<ModEntry> _resolveAll(String rootPath, List<File> files) {
    final skeletons = files.where(_isSkeleton).toList();

    // Hitung skeleton per folder, untuk penamaan mod: kalau satu folder
    // berisi beberapa skeleton, nama mod memakai nama file skeleton
    // supaya tidak bentrok semua bernama sama.
    final perDir = <String, int>{};
    for (final s in skeletons) {
      final dir = p.dirname(s.path);
      perDir[dir] = (perDir[dir] ?? 0) + 1;
    }

    final entries = <ModEntry>[];
    for (final skeleton in skeletons) {
      if (p.basename(skeleton.path.toLowerCase()) == 'characters.json') {
        continue;
      }
      final dir = p.dirname(skeleton.path);
      final resolved = _resolveSet(skeleton, files);
      final name = p.equals(p.normalize(dir), p.normalize(rootPath)) ||
              (perDir[dir] ?? 0) > 1
          ? p.basenameWithoutExtension(skeleton.path)
          : p.basename(dir);
      entries.add(ModEntry(
        name: name,
        folderPath: dir,
        skeletonPath: skeleton.path,
        atlasPath: resolved.atlas?.path,
        pngPath: resolved.png?.path,
        totalBytes: resolved.totalBytes,
      ));
    }

    entries.sort(
        (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return entries;
  }

  /// Cari satu set Spine untuk satu file skeleton: atlas + png di
  /// sekitarnya (toleran seperti [scan]). Dipakai "Buka 1 File".
  static Future<ModEntry?> fromSingleSkeleton(String skeletonPath) async {
    final file = File(skeletonPath);
    if (!await file.exists()) return null;
    if (!_isSkeleton(file)) return null;

    final dir = Directory(p.dirname(skeletonPath));
    final nearby = <File>[];
    try {
      await for (final entity
          in dir.list(recursive: true, followLinks: false)) {
        if (entity is File) nearby.add(entity);
      }
    } catch (_) {
      // Folder tidak bisa di-list: tetap kembalikan skeleton-nya saja.
      nearby.add(file);
    }

    final resolved = _resolveSet(file, nearby);
    return ModEntry(
      name: p.basenameWithoutExtension(skeletonPath),
      folderPath: p.dirname(skeletonPath),
      skeletonPath: skeletonPath,
      atlasPath: resolved.atlas?.path,
      pngPath: resolved.png?.path,
      totalBytes: resolved.totalBytes,
    );
  }

  static bool _isSkeleton(File file) {
    final lower = file.path.toLowerCase();
    return lower.endsWith('.skel') || lower.endsWith('.json');
  }

  /// Pasangkan satu skeleton dengan atlas + png terbaik yang ada.
  /// [allFiles] adalah semua file di bawah folder skeleton (rekursif).
  static _ResolvedSet _resolveSet(File skeleton, List<File> allFiles) {
    final dir = p.dirname(skeleton.path);
    final inDir = allFiles
        .where((f) => p.equals(p.normalize(p.dirname(f.path)),
            p.normalize(dir)))
        .toList();
    final underDir = allFiles
        .where((f) =>
            p.isWithin(dir, f.path) ||
            p.equals(p.normalize(p.dirname(f.path)), p.normalize(dir)))
        .toList();

    final skelBase =
        p.basenameWithoutExtension(skeleton.path).toLowerCase();

    // Atlas: se-nama dulu, kalau tidak ada atlas mana pun di folder.
    final atlas = _firstWhere(
          inDir,
          (f) =>
              f.path.toLowerCase().endsWith('.atlas') &&
              p.basenameWithoutExtension(f.path).toLowerCase() == skelBase,
        ) ??
        _firstWhere(
          inDir,
          (f) => f.path.toLowerCase().endsWith('.atlas'),
        );

    // PNG: kalau atlas ada, pakai nama halaman yang tertulis di atlas
    // (bisa berada di subfolder). Kalau tidak ketemu, PNG se-nama,
    // kalau tidak ada PNG mana pun di folder.
    File? png;
    if (atlas != null) {
      png = _pngFromAtlas(atlas, underDir);
    }
    png ??= _firstWhere(
          inDir,
          (f) =>
              f.path.toLowerCase().endsWith('.png') &&
              p.basenameWithoutExtension(f.path).toLowerCase() == skelBase,
        ) ??
        _firstWhere(
          inDir,
          (f) => f.path.toLowerCase().endsWith('.png'),
        );

    var total = _fileSizeSync(skeleton);
    if (atlas != null) total += _fileSizeSync(atlas);
    if (png != null) total += _fileSizeSync(png);
    return _ResolvedSet(atlas: atlas, png: png, totalBytes: total);
  }

  /// Cari file PNG yang dirujuk halaman atlas: nama file dicocokkan
  /// tanpa memperhatikan path (atlas biasanya hanya menulis nama file,
  /// sementara PNG-nya bisa ada di subfolder).
  static File? _pngFromAtlas(File atlas, List<File> underDir) {
    List<String> pages;
    try {
      pages = AtlasParser.pageImages(atlas.readAsStringSync());
    } catch (_) {
      return null;
    }
    for (final page in pages) {
      final wanted = p.basename(page).toLowerCase();
      final found = _firstWhere(
        underDir,
        (f) =>
            (f.path.toLowerCase().endsWith('.png') ||
                f.path.toLowerCase().endsWith('.jpg') ||
                f.path.toLowerCase().endsWith('.jpeg')) &&
            p.basename(f.path).toLowerCase() == wanted,
      );
      if (found != null) return found;
    }
    return null;
  }

  static File? _firstWhere(
    List<File> files,
    bool Function(File) test,
  ) {
    final sorted = [...files]
      ..sort((a, b) => a.path.toLowerCase().compareTo(b.path.toLowerCase()));
    for (final f in sorted) {
      if (test(f)) return f;
    }
    return null;
  }

  static int _fileSizeSync(File file) {
    try {
      return file.lengthSync();
    } catch (_) {
      return 0;
    }
  }
}

class _ResolvedSet {
  const _ResolvedSet({
    required this.atlas,
    required this.png,
    required this.totalBytes,
  });

  final File? atlas;
  final File? png;
  final int totalBytes;
}
