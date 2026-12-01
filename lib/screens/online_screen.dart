import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../models/mod_entry.dart';
import '../models/online_character.dart';
import '../services/online_cache.dart';
import '../services/online_catalog.dart';
import '../services/variant_switch.dart';
import 'preview_screen.dart';

/// Tab Online: daftar karakter BrownDust 2 dari repo
/// Jelosus2/BD2-L2D-Viewer (diambil langsung dari GitHub tiap refresh,
/// jadi selalu mengikuti update owner-nya).
///
/// Tap karakter -> aset Spine-nya otomatis di-download dan disimpan
/// permanen di HP (cache di folder dokumen aplikasi). Akses kedua
/// langsung memakai cache, tanpa download ulang. Long-press satu
/// karakter untuk download ulang / hapus cache-nya.
class OnlineScreen extends StatefulWidget {
  const OnlineScreen({super.key});

  @override
  State<OnlineScreen> createState() => _OnlineScreenState();
}

class _OnlineScreenState extends State<OnlineScreen> {
  List<OnlineCharacter> _characters = [];
  Set<String> _cachedKeys = {};
  bool _loading = true;
  bool _offline = false;
  DateTime? _fetchedAt;
  String? _error;
  String _query = '';
  final _searchController = TextEditingController();

  OnlineCache? _cache;
  Directory? _onlineDir;

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<Directory> _onlineDirFuture() async {
    if (_onlineDir != null) return _onlineDir!;
    final docs = await getApplicationDocumentsDirectory();
    _onlineDir = Directory(p.join(docs.path, 'online'));
    await _onlineDir!.create(recursive: true);
    _cache = OnlineCache(rootDir: _onlineDir!);
    return _onlineDir!;
  }

  Future<void> _init() async {
    final dir = await _onlineDirFuture();
    // Tampilkan cache dulu (kalau ada) supaya daftar langsung muncul,
    // lalu ambil yang segar dari GitHub.
    final cached = await OnlineCatalog.loadCached(dir);
    if (cached != null && mounted) {
      setState(() {
        _characters = cached.characters;
        _fetchedAt = cached.fetchedAt;
        _offline = true;
        _loading = false;
      });
    }
    await _refreshCatalog();
    await _refreshCachedKeys();
  }

  Future<void> _refreshCatalog() async {
    final dir = await _onlineDirFuture();
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final fresh = await OnlineCatalog.fetchFresh(cacheDir: dir);
      if (!mounted) return;
      setState(() {
        _characters = fresh.characters;
        _fetchedAt = fresh.fetchedAt;
        _offline = false;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      final cached = await OnlineCatalog.loadCached(dir);
      setState(() {
        _loading = false;
        if (cached != null) {
          _characters = cached.characters;
          _fetchedAt = cached.fetchedAt;
          _offline = true;
          _error = 'Tidak bisa mengambil daftar terbaru ($e). '
              'Menampilkan daftar tersimpan.';
        } else {
          _error = 'Tidak bisa mengambil daftar karakter.\n$e\n'
              'Periksa koneksi internet, lalu tekan refresh.';
        }
      });
    }
  }

  Future<void> _refreshCachedKeys() async {
    if (_cache == null) return;
    final cached = await _cache!.listCached();
    if (!mounted) return;
    setState(() {
      _cachedKeys = cached
          .map((c) => '${c.character.id}__${c.variant.kind.name}')
          .toSet();
    });
  }

  bool _isCached(OnlineCharacter c, OnlineVariant v) =>
      _cachedKeys.contains('${c.id}__${v.kind.name}');

  List<OnlineCharacter> get _visible {
    if (_query.isEmpty) return _characters;
    final q = _query.toLowerCase();
    return _characters.where((c) {
      return c.charName.toLowerCase().contains(q) ||
          c.costumeName.toLowerCase().contains(q) ||
          c.id.toLowerCase().contains(q) ||
          c.spine.toLowerCase().contains(q);
    }).toList();
  }

  Future<void> _openCharacter(OnlineCharacter character) async {
    final variants = character.variants;
    OnlineVariant variant = variants.first;
    if (variants.length > 1) {
      final picked = await showDialog<OnlineVariant>(
        context: context,
        builder: (context) => SimpleDialog(
          title: Text(character.displayName),
          children: variants
              .map((v) => SimpleDialogOption(
                    onPressed: () => Navigator.of(context).pop(v),
                    child: ListTile(
                      title: Text(v.label),
                      trailing: _isCached(character, v)
                          ? const Chip(label: Text('Tersimpan'))
                          : null,
                    ),
                  ))
              .toList(),
        ),
      );
      if (picked == null) return;
      variant = picked;
    }
    await _openVariant(character, variant);
  }

  Future<void> _openVariant(
    OnlineCharacter character,
    OnlineVariant variant, {
    bool force = false,
  }) async {
    if (_cache == null) return;
    final cached = await _cache!.cached(character, variant);
    if (cached != null && !force) {
      if (!mounted) return;
      await _pushPreview(character, cached.modEntry, variant);
      await _refreshCachedKeys();
      return;
    }

    // Belum tersimpan: download dulu dengan dialog progress.
    if (!mounted) return;
    final result = await _downloadVariant(character, variant, context,
        force: force);
    if (result.userCancelled) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Download tetap berjalan di latar dan akan tersimpan.',
            ),
          ),
        );
      }
      return;
    }
    if (result.done == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Download gagal. Periksa koneksi internet, lalu coba lagi.',
            ),
          ),
        );
      }
      return;
    }
    await _refreshCachedKeys();
    if (!mounted) return;
    await _pushPreview(character, result.done!.modEntry, variant);
    await _refreshCachedKeys();
  }

  /// Buka preview dengan semua varian karakter, supaya user bisa pindah
  /// varian dari dalam preview tanpa keluar dulu.
  Future<void> _pushPreview(
    OnlineCharacter character,
    ModEntry mod,
    OnlineVariant activeVariant,
  ) async {
    if (_cache == null) return;
    final entries = <String, ModEntry?>{};
    for (final v in character.variants) {
      final cached = await _cache!.cached(character, v);
      entries[v.label] = cached?.modEntry;
    }
    entries[activeVariant.label] = mod;
    final variants = character.variants
        .map((v) => PreviewVariant(label: v.label, entry: entries[v.label]))
        .toList();
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PreviewScreen(
          mod: mod,
          variants: variants,
          activeVariantLabel: activeVariant.label,
          onVariantSelected: (ctx, label) =>
              _resolveVariant(character, ctx, label),
        ),
      ),
    );
  }

  /// Resolver varian untuk PreviewScreen: cek cache dulu, kalau belum
  /// ada download dengan dialog progress (dialog ditampilkan memakai
  /// [dialogContext] dari preview, supaya muncul di atas preview).
  Future<ModEntry?> _resolveVariant(
    OnlineCharacter character,
    BuildContext dialogContext,
    String label,
  ) async {
    if (_cache == null) return null;
    final variant = character.variants.firstWhere(
      (v) => v.label == label,
      orElse: () => character.variants.first,
    );
    final cached = await _cache!.cached(character, variant);
    if (cached != null) return cached.modEntry;
    // dialogContext milik PreviewScreen (bukan State ini), jadi tidak
    // bisa dijaga dengan `mounted` di sini; PreviewScreen masih hidup
    // selama user memilih varian di dalamnya.
    // ignore: use_build_context_synchronously
    final result = await _downloadVariant(character, variant, dialogContext);
    if (result.done != null) {
      await _refreshCachedKeys();
      return result.done!.modEntry;
    }
    return null;
  }

  /// Download satu varian dengan dialog progress. [dialogContext]
  /// adalah context tempat dialog ditampilkan.
  ///
  /// Download dijalankan sebagai Future terpisah; dialog hanya
  /// menampilkan progress lewat ValueNotifier. Kalau user menekan
  /// Batal, dialog ditutup dan download dibiarkan selesai di latar
  /// (cache tetap tersimpan, jadi tap berikutnya langsung buka preview).
  Future<({CachedSet? done, bool userCancelled})> _downloadVariant(
    OnlineCharacter character,
    OnlineVariant variant,
    BuildContext dialogContext, {
    bool force = false,
  }) async {
    final progress = ValueNotifier<({int received, int? total})>(
      (received: 0, total: null),
    );
    var dialogOpen = true;
    var userCancelled = false;
    // Navigator diambil di sini (sebelum async gap berikutnya) supaya
    // tidak dipakai lewat BuildContext setelah await.
    final rootNavigator = Navigator.of(dialogContext, rootNavigator: true);
    final downloadFuture = _cache!.download(
      character,
      variant,
      force: force,
      onProgress: (r, t) => progress.value = (received: r, total: t),
    );
    downloadFuture.then((done) {
      if (dialogOpen) {
        dialogOpen = false;
        rootNavigator.pop(done);
      }
    }).catchError((Object e) {
      if (dialogOpen) {
        dialogOpen = false;
        rootNavigator.pop(null);
      }
      return null;
    });
    final done = await showDialog<CachedSet?>(
      context: dialogContext,
      barrierDismissible: false,
      builder: (context) => PopScope(
        canPop: false,
        child: AlertDialog(
          title: Text('Mengunduh ${character.displayName}'),
          content: ValueListenableBuilder<({int received, int? total})>(
            valueListenable: progress,
            builder: (context, value, _) {
              final receivedMb =
                  (value.received / (1024 * 1024)).toStringAsFixed(1);
              final totalMb = value.total != null
                  ? (value.total! / (1024 * 1024)).toStringAsFixed(1)
                  : '?';
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  LinearProgressIndicator(
                    value: value.total != null && value.total! > 0
                        ? (value.received / value.total!).clamp(0.0, 1.0)
                        : null,
                  ),
                  const SizedBox(height: 12),
                  Text('$receivedMb MB / $totalMb MB'),
                  const SizedBox(height: 4),
                  const Text(
                    'Aset disimpan di HP, jadi lain kali tidak perlu '
                    'download ulang.',
                    style: TextStyle(fontSize: 12),
                  ),
                ],
              );
            },
          ),
          actions: [
            TextButton(
              onPressed: () {
                dialogOpen = false;
                userCancelled = true;
                Navigator.of(context).pop(null);
              },
              child: const Text('Batal'),
            ),
          ],
        ),
      ),
    );
    return (done: done, userCancelled: userCancelled);
  }

  Future<void> _confirmDeleteAll() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Hapus semua cache online?'),
        content: const Text(
          'Semua aset karakter online yang tersimpan di HP akan '
          'dihapus. Daftar karakter tidak ikut terhapus.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (ok != true || _cache == null) return;
    await _cache!.deleteAll();
    await _refreshCachedKeys();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Cache online dihapus.')),
      );
    }
  }

  String get _fetchedLabel {
    if (_fetchedAt == null) return '';
    final d = _fetchedAt!;
    final date =
        '${d.day}/${d.month}/${d.year} ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
    return 'Terakhir diperbarui: $date';
  }

  @override
  Widget build(BuildContext context) {
    final visible = _visible;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Online — BD2'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Perbarui daftar',
            onPressed: _refreshCatalog,
          ),
          IconButton(
            icon: const Icon(Icons.delete_sweep),
            tooltip: 'Hapus semua cache',
            onPressed: _confirmDeleteAll,
          ),
        ],
      ),
      body: _loading && _characters.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : _error != null && _characters.isEmpty
              ? _buildError()
              : Column(
                  children: [
                    if (_offline)
                      Container(
                        width: double.infinity,
                        color: Colors.orange.shade800,
                        padding: const EdgeInsets.all(8),
                        child: Text(
                          'Offline — menampilkan daftar tersimpan. $_fetchedLabel',
                          style: const TextStyle(color: Colors.white),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    if (_error != null)
                      Container(
                        width: double.infinity,
                        color: Colors.orange.shade800,
                        padding: const EdgeInsets.all(8),
                        child: Text(
                          _error!,
                          style: const TextStyle(color: Colors.white),
                        ),
                      ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                      child: TextField(
                        controller: _searchController,
                        decoration: InputDecoration(
                          hintText: 'Cari karakter / kostum…',
                          prefixIcon: const Icon(Icons.search),
                          suffixIcon: _query.isEmpty
                              ? null
                              : IconButton(
                                  icon: const Icon(Icons.clear),
                                  onPressed: () {
                                    _searchController.clear();
                                    setState(() => _query = '');
                                  },
                                ),
                          border: const OutlineInputBorder(),
                          isDense: true,
                        ),
                        onChanged: (v) => setState(() => _query = v),
                      ),
                    ),
                    Padding(
                      padding:
                          const EdgeInsets.symmetric(horizontal: 12),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${_characters.length} karakter • $_fetchedLabel',
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: visible.isEmpty
                          ? const Center(
                              child: Text('Tidak ada karakter yang cocok.'),
                            )
                          : ListView.builder(
                              itemCount: visible.length,
                              itemBuilder: (context, i) =>
                                  _buildTile(visible[i]),
                            ),
                    ),
                  ],
                ),
    );
  }

  Widget _buildError() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off, size: 64),
            const SizedBox(height: 16),
            Text(_error ?? 'Gagal memuat daftar.', textAlign: TextAlign.center),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _refreshCatalog,
              icon: const Icon(Icons.refresh),
              label: const Text('Coba Lagi'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTile(OnlineCharacter character) {
    final mainCached = _isCached(character, character.variants.first);
    final anyCached =
        character.variants.any((v) => _isCached(character, v));
    return ListTile(
      leading: CircleAvatar(
        child: Text(
          character.charName.isEmpty
              ? '?'
              : character.charName[0].toUpperCase(),
        ),
      ),
      title: Text(character.displayName),
      subtitle: Text(
        'ID ${character.id} • ${character.spine}'
        '${character.isNpc ? ' • NPC' : ''}'
        '${character.hasCutscene ? ' • Cutscene' : ''}'
        '${character.hasDating ? ' • Dating' : ''}',
      ),
      trailing: anyCached
          ? Chip(
              label: Text(mainCached ? 'Tersimpan' : 'Sebagian tersimpan'),
            )
          : const Icon(Icons.cloud_download_outlined),
      onTap: () => _openCharacter(character),
      onLongPress: () async {
        if (!anyCached) return;
        final action = await showDialog<String>(
          context: context,
          builder: (context) => SimpleDialog(
            title: Text(character.displayName),
            children: [
              SimpleDialogOption(
                onPressed: () => Navigator.of(context).pop('redownload'),
                child: const Text('Download ulang'),
              ),
              SimpleDialogOption(
                onPressed: () => Navigator.of(context).pop('delete'),
                child: const Text('Hapus cache'),
              ),
            ],
          ),
        );
        if (action == null || _cache == null) return;
        for (final v in character.variants) {
          if (action == 'redownload') {
            await _openVariant(character, v, force: true);
            break;
          } else {
            await _cache!.delete(character, v);
          }
        }
        await _refreshCachedKeys();
        if (mounted && action == 'delete') {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Cache ${character.displayName} dihapus.'),
            ),
          );
        }
      },
    );
  }
}
