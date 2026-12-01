import '../models/mod_entry.dart';

/// Hasil scan folder mod, beserta info diagnostik kenapa scan bisa
/// menghasilkan 0 mod (folder tidak ada / tidak bisa dibaca / memang
/// tidak ada file Spine di dalamnya).
class ScanResult {
  const ScanResult({
    required this.mods,
    required this.filesSeen,
    required this.rootExists,
    required this.listable,
    this.error,
  });

  /// Mod yang ditemukan (bisa kosong).
  final List<ModEntry> mods;

  /// Jumlah file yang terlihat selama penelusuran rekursif.
  final int filesSeen;

  /// Apakah folder root-nya ada.
  final bool rootExists;

  /// Apakah folder root bisa di-list isinya (false kalau izin baca
  /// tidak diberikan / folder tidak bisa diakses).
  final bool listable;

  /// Pesan error saat scan (null kalau tidak ada error).
  final String? error;
}
