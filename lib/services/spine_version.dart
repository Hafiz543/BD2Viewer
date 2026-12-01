import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// Deteksi versi runtime Spine dari file skeleton.
///
/// - `.skel` (biner): 8 byte hash di awal, lalu varint yang nilainya
///   panjang string versi + 1, lalu string versi UTF-8 (tanpa terminator).
///   Ini cara yang dipakai viewer Jelosus2 (lihat `spineRuntime.ts` di
///   repo itu). Contoh: Lathel `char000101.skel` -> `4.1.11`.
/// - `.json`: baca field `skeleton.spine`, mis. `4.2.0`.
///
/// Hanya `4.1` dan `4.2` yang didukung aplikasi ini; versi lain
/// menghasilkan `null` (tidak didukung).
class SpineVersion {
  /// Deteksi dari isi file. Mengembalikan string versi lengkap
  /// (mis. `4.1.11`) atau `null` kalau tidak bisa dibaca / tidak didukung.
  static Future<String?> detectFile(File file) async {
    try {
      if (!await file.exists()) return null;
      final lower = file.path.toLowerCase();
      if (lower.endsWith('.skel')) {
        final bytes = await file.readAsBytes();
        return detectFromBytes(bytes);
      }
      if (lower.endsWith('.json')) {
        final text = await file.readAsString();
        final decoded = jsonDecode(text);
        if (decoded is Map<String, dynamic>) {
          return detectFromJson(decoded);
        }
        return null;
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  /// Deteksi dari byte file `.skel`. `null` kalau header tidak valid
  /// atau versinya bukan 4.1/4.2.
  static String? detectFromBytes(Uint8List bytes) {
    try {
      if (bytes.length < 10) return null;
      var offset = 8;
      var length = 0;
      var shift = 0;
      while (true) {
        if (offset >= bytes.length || shift > 28) return null;
        final byte = bytes[offset++];
        length += (byte & 0x7f) * (1 << shift);
        if ((byte & 0x80) == 0) break;
        shift += 7;
      }
      if (length < 2 || length - 1 > bytes.length - offset) return null;
      final version =
          utf8.decode(bytes.sublist(offset, offset + length - 1));
      return _validate(version);
    } catch (_) {
      return null;
    }
  }

  /// Deteksi dari JSON skeleton yang sudah di-decode.
  /// Mengembalikan `null` kalau field `skeleton.spine` tidak ada /
  /// bukan string versi 4.1/4.2 yang valid.
  static String? detectFromJson(Map<String, dynamic> json) {
    final skeleton = json['skeleton'];
    if (skeleton is! Map<String, dynamic>) return null;
    final spine = skeleton['spine'];
    if (spine is! String) return null;
    return _validate(spine);
  }

  /// `4.1` / `4.2` / `''` (tidak diketahui) dari string versi lengkap.
  static String majorMinor(String? version) {
    if (version == null) return '';
    final parts = version.split('.');
    if (parts.length < 2) return '';
    return '${parts[0]}.${parts[1]}';
  }

  static String? _validate(String version) {
    if (!RegExp(r'^\d+\.\d+\.\d+$').hasMatch(version)) return null;
    final mm = majorMinor(version);
    if (mm != '4.1' && mm != '4.2') return null;
    return version;
  }
}
