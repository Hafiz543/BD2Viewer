import 'dart:io';

import 'package:permission_handler/permission_handler.dart';

/// Hasil permintaan akses storage.
enum StorageAccess { granted, denied, permanentlyDenied }

/// Minta izin baca storage sebelum scan folder mod lokal.
///
/// Android 11+ (API 30): folder mod biasanya di luar folder media, jadi
/// yang dibutuhkan adalah "Akses Semua File"
/// ([Permission.manageExternalStorage]). Di bawah Android 11 cukup
/// [Permission.storage]. Di Android 13+ izin media (gambar/video/audio)
/// juga diminta sebagai pendamping supaya file media tetap terbaca.
/// iOS/desktop: tidak ada izin ini, langsung dianggap granted.
class StoragePermission {
  static Future<StorageAccess> ensure() async {
    if (!Platform.isAndroid) return StorageAccess.granted;

    // Android 11+ (API 30): folder mod biasanya di luar folder media,
    // jadi yang dibutuhkan adalah "Akses Semua File".
    final manageStatus = await Permission.manageExternalStorage.status;
    if (manageStatus.isGranted) return StorageAccess.granted;
    final manageResult = await Permission.manageExternalStorage.request();
    if (manageResult.isGranted) return StorageAccess.granted;

    // Fallback untuk Android 10 ke bawah (izin ini tidak berlaku di
    // sana): izin storage klasik.
    final storageStatus = await Permission.storage.status;
    if (storageStatus.isGranted) return StorageAccess.granted;
    final storageResult = await Permission.storage.request();
    if (storageResult.isGranted) return StorageAccess.granted;

    if (manageResult.isPermanentlyDenied ||
        storageResult.isPermanentlyDenied) {
      return StorageAccess.permanentlyDenied;
    }
    return StorageAccess.denied;
  }

  /// Minta izin media (gambar/video/audio) sebagai pendamping di
  /// Android 13+. Tidak fatal kalau ditolak — All Files Access yang
  /// utama.
  static Future<void> requestMediaPermissions() async {
    if (!Platform.isAndroid) return;
    try {
      await [
        Permission.photos,
        Permission.videos,
        Permission.audio,
      ].request();
    } catch (_) {
      // Izin media opsional; abaikan kegagalan.
    }
  }

  /// Buka halaman pengaturan aplikasi (untuk "Akses Semua File" yang
  /// sudah ditolak permanen).
  static Future<void> openSettings() async {
    await openAppSettings();
  }

}
