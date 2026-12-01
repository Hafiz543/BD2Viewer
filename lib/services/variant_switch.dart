// ignore_for_file: prefer_initializing_formals
// _activeLabel tidak bisa diisi lewat initializing formal karena
// parameter publiknya bernama activeLabel (tanpa underscore).
import '../models/mod_entry.dart';

/// Satu varian preview: label + ModEntry kalau asetnya sudah tersedia
/// (sudah tersimpan). [entry] null berarti varian belum ter-download —
/// resolver harus mengambilnya dulu.
class PreviewVariant {
  const PreviewVariant({required this.label, this.entry});

  /// Label varian, mis. `Utama`, `Cutscene`, `Dating`.
  final String label;

  /// ModEntry varian ini kalau sudah tersimpan, null kalau belum.
  final ModEntry? entry;
}

/// Logika pindah varian di dalam preview, tanpa WebView — supaya bisa
/// diuji unit.
///
/// [PreviewScreen] memakai controller ini: label aktif disimpan di
/// sini, dan [select] memutuskan apakah varian bisa langsung dipakai
/// (entry sudah ada) atau harus diambil dulu lewat [resolver]
/// (mis. download + dialog progress di online_screen).
class VariantSwitchController {
  VariantSwitchController({
    required List<PreviewVariant> variants,
    required String activeLabel,
  })  : _variants = List.of(variants),
        _activeLabel = activeLabel;

  final List<PreviewVariant> _variants;

  String _activeLabel;

  /// Label varian yang sedang aktif.
  String get activeLabel => _activeLabel;

  /// Semua label varian, sesuai urutan yang diberikan.
  List<String> get labels => _variants.map((v) => v.label).toList();

  /// True kalau ada lebih dari satu varian (pemilih varian baru
  /// ditampilkan).
  bool get hasMultiple => _variants.length > 1;

  /// ModEntry varian aktif kalau sudah tersedia.
  ModEntry? get activeEntry {
    for (final v in _variants) {
      if (v.label == _activeLabel) return v.entry;
    }
    return null;
  }

  /// Pindah ke varian [label]. Kembalikan ModEntry varian itu, atau
  /// null kalau varian tidak ada / resolver gagal mengambilnya (dalam
  /// hal ini varian aktif tidak berubah).
  ///
  /// [resolver] dipanggil hanya kalau entry varian belum tersedia.
  Future<ModEntry?> select(
    String label,
    Future<ModEntry?> Function(String label) resolver,
  ) async {
    if (label == _activeLabel) return activeEntry;
    PreviewVariant? target;
    for (final v in _variants) {
      if (v.label == label) target = v;
    }
    if (target == null) return null;
    var entry = target.entry;
    entry ??= await resolver(label);
    if (entry == null) return null;
    _activeLabel = label;
    return entry;
  }

  /// Perbarui entry sebuah varian (mis. setelah download selesai di
  /// luar controller).
  void updateEntry(String label, ModEntry entry) {
    for (var i = 0; i < _variants.length; i++) {
      if (_variants[i].label == label) {
        _variants[i] = PreviewVariant(label: label, entry: entry);
        return;
      }
    }
  }
}
