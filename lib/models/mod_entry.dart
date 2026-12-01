import 'dart:io';

/// Satu set Spine = satu mod.
///
/// Sebuah mod dikenali dari file skeleton (.skel atau .json) yang punya
/// basename sama dengan file .atlas dan .png di folder yang sama.
class ModEntry {
  const ModEntry({
    required this.name,
    required this.folderPath,
    required this.skeletonPath,
    this.atlasPath,
    this.pngPath,
    required this.totalBytes,
  });

  /// Nama mod: nama folder mod, atau basename skeleton kalau foldernya
  /// adalah folder root yang dipilih.
  final String name;

  /// Folder tempat file-file mod ini berada.
  final String folderPath;

  /// Path file skeleton (.skel atau .json). Selalu ada.
  final String skeletonPath;

  /// Path file .atlas se-nama, atau null kalau tidak ada.
  final String? atlasPath;

  /// Path file .png se-nama, atau null kalau tidak ada.
  final String? pngPath;

  /// Ukuran total semua file mod ini (byte).
  final int totalBytes;

  bool get isSkeletonBinary =>
      skeletonPath.toLowerCase().endsWith('.skel');

  /// Mod lengkap kalau atlas + png-nya ada.
  bool get isComplete => atlasPath != null && pngPath != null;

  /// Daftar file yang hilang (untuk ditampilkan ke user).
  List<String> get missingFiles {
    final missing = <String>[];
    if (atlasPath == null) missing.add('.atlas');
    if (pngPath == null) missing.add('.png');
    return missing;
  }

  String get statusLabel =>
      isComplete ? 'Lengkap' : 'Kurang: ${missingFiles.join(', ')}';

  /// Nama file skeleton saja, mis. `char000104.skel`.
  String get skeletonFileName =>
      skeletonPath.split(Platform.pathSeparator).last;

  String get sizeLabel {
    if (totalBytes < 1024) return '$totalBytes B';
    if (totalBytes < 1024 * 1024) {
      return '${(totalBytes / 1024).toStringAsFixed(1)} KB';
    }
    return '${(totalBytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
}
