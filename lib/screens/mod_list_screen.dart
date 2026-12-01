import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../models/mod_entry.dart';
import '../services/favorites.dart';
import '../services/mod_scanner.dart';
import '../services/scan_result.dart';
import '../services/storage_permission.dart';
import 'preview_screen.dart';

/// Layar utama: daftar mod. UI simpel, satu layar.
///
/// Folder mod dipilih sekali, disimpan, lalu dipakai terus.
/// Tombol "Perbarui" scan ulang folder yang sama.
class ModListScreen extends StatefulWidget {
  const ModListScreen({super.key});

  @override
  State<ModListScreen> createState() => _ModListScreenState();
}

class _ModListScreenState extends State<ModListScreen> {
  FavoritesStore? _store;
  List<ModEntry> _mods = [];
  bool _loading = true;
  String? _folder;
  String _query = '';
  bool _favoritesOnly = false;
  final _searchController = TextEditingController();
  ScanResult? _lastScan;
  StorageAccess? _permission;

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

  Future<void> _init() async {
    final store = await FavoritesStore.load();
    _store = store;
    final saved = store.modFolder;
    if (saved != null && await Directory(saved).exists()) {
      _folder = saved;
      await _scan();
    } else {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _scan() async {
    if (_folder == null) return;
    setState(() {
      _loading = true;
      _permission = null;
    });
    // Android modern tidak memberi akses baca folder begitu saja:
    // tanpa izin ini dart:io tidak bisa me-list /storage/emulated/0/bd2
    // dan scan diam-diam menghasilkan 0 mod.
    if (Platform.isAndroid) {
      final access = await StoragePermission.ensure();
      if (access != StorageAccess.granted) {
        if (!mounted) return;
        setState(() {
          _loading = false;
          _permission = access;
          _mods = [];
          _lastScan = null;
        });
        return;
      }
      await StoragePermission.requestMediaPermissions();
    }
    final result = await ModScanner.scanDetailed(_folder!);
    if (!mounted) return;
    setState(() {
      _mods = result.mods;
      _lastScan = result;
      _loading = false;
    });
  }

  Future<void> _pickFolder() async {
    // file_picker 13 menyarankan pickDirectory() (Uri content://), tapi
    // scanner butuh path filesystem biasa, jadi tetap pakai
    // getDirectoryPath() yang mengembalikan path tersebut.
    // ignore: deprecated_member_use
    final path = await FilePicker.getDirectoryPath(
      dialogTitle: 'Pilih Folder Mod BrownDust 2',
    );
    if (path == null) return;
    await _store?.setModFolder(path);
    _folder = path;
    await _scan();
  }

  Future<void> _openSingleFile() async {
    final files = await FilePicker.pickFiles(
      dialogTitle: 'Pilih file .skel atau .json',
      type: FileType.custom,
      allowedExtensions: const ['skel', 'json'],
    );
    final path = files.isEmpty ? null : files.single.path;
    if (path == null) return;
    final mod = await ModScanner.fromSingleSkeleton(path);
    if (mod == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('File itu bukan skeleton Spine.')),
        );
      }
      return;
    }
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => PreviewScreen(mod: mod)),
    );
  }

  List<ModEntry> get _visible {
    var list = _mods;
    if (_favoritesOnly) {
      list = list
          .where((m) => _store?.isFavorite(m.skeletonPath) ?? false)
          .toList();
    }
    if (_query.isNotEmpty) {
      final q = _query.toLowerCase();
      list = list
          .where((m) => m.name.toLowerCase().contains(q))
          .toList();
    }
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final visible = _visible;
    return Scaffold(
      appBar: AppBar(
        title: const Text('BD2 Viewer'),
        actions: [
          if (_folder != null)
            IconButton(
              icon: const Icon(Icons.refresh),
              tooltip: 'Perbarui',
              onPressed: _scan,
            ),
          if (_folder != null)
            IconButton(
              icon: const Icon(Icons.folder_open),
              tooltip: 'Ganti Folder',
              onPressed: _pickFolder,
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _folder == null
              ? _buildEmptyFolder()
              : Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                      child: TextField(
                        controller: _searchController,
                        decoration: InputDecoration(
                          hintText: 'Cari mod…',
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
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${_mods.length} mod • ${_folder!}',
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ),
                          FilterChip(
                            label: const Text('Favorit saja'),
                            selected: _favoritesOnly,
                            onSelected: (v) =>
                                setState(() => _favoritesOnly = v),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: visible.isEmpty
                          ? _buildEmptyMods()
                          : ListView.builder(
                              itemCount: visible.length,
                              itemBuilder: (context, i) =>
                                  _buildModTile(visible[i]),
                            ),
                    ),
                  ],
                ),
      floatingActionButton: _folder == null
          ? null
          : FloatingActionButton.extended(
              onPressed: _openSingleFile,
              icon: const Icon(Icons.file_open),
              label: const Text('Buka 1 File'),
            ),
    );
  }

  Widget _buildEmptyFolder() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.folder_outlined, size: 64),
            const SizedBox(height: 16),
            const Text(
              'Belum ada folder mod',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            const Text(
              'Pilih folder tempat kamu menyimpan mod BrownDust 2. '
              'Folder ini disimpan, jadi lain kali langsung dibuka tanpa '
              'pilih folder lagi.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _pickFolder,
              icon: const Icon(Icons.folder_open),
              label: const Text('Pilih Folder Mod'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _openSingleFile,
              icon: const Icon(Icons.file_open),
              label: const Text('Buka 1 File (.skel/.json)'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyMods() {
    // Izin ditolak: jelaskan dan arahkan ke pengaturan aplikasi.
    if (_permission != null && _permission != StorageAccess.granted) {
      final permanent = _permission == StorageAccess.permanentlyDenied;
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.folder_off_outlined, size: 64),
              const SizedBox(height: 16),
              const Text(
                'Izin baca storage belum diberikan',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                permanent
                    ? 'Izin "Akses Semua File" pernah ditolak. Aktifkan di '
                        'Pengaturan > Aplikasi > BD2 Viewer > Izin, lalu '
                        'tekan Perbarui.'
                    : 'Aplikasi butuh izin baca storage (di Android 11+ '
                        'bernama "Akses Semua File") supaya bisa membaca '
                        'folder mod di HP.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: () async {
                  await StoragePermission.openSettings();
                },
                icon: const Icon(Icons.settings),
                label: const Text('Buka Pengaturan'),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: _scan,
                icon: const Icon(Icons.refresh),
                label: const Text('Coba Lagi'),
              ),
            ],
          ),
        ),
      );
    }

    // 0 mod tapi scan berjalan: tampilkan kenapa, bukan layar kosong.
    final scan = _lastScan;
    final details = scan == null
        ? ''
        : '\nFolder: ${_folder!}'
            '\nFolder ada: ${scan.rootExists ? 'ya' : 'TIDAK'}'
            '\nBisa dibaca/di-list: ${scan.listable ? 'ya' : 'TIDAK'}'
            '\nFile terlihat saat scan: ${scan.filesSeen}'
            '${scan.error != null ? '\nError: ${scan.error}' : ''}';
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.search_off, size: 64),
            const SizedBox(height: 16),
            const Text(
              'Tidak ada mod di folder ini',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              'Periksa folder yang dipilih sudah benar.$details'
              '\n\nContoh struktur folder:\n'
              '📁 Mods/\n'
              '  📁 Lathel/\n'
              '    char000104.skel\n'
              '    char000104.atlas\n'
              '    char000104.png',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _scan,
              icon: const Icon(Icons.refresh),
              label: const Text('Perbarui'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _pickFolder,
              icon: const Icon(Icons.folder_open),
              label: const Text('Ganti Folder'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildModTile(ModEntry mod) {
    final isFav = _store?.isFavorite(mod.skeletonPath) ?? false;
    return ListTile(
      leading: mod.pngPath != null
          ? ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: Image.file(
                File(mod.pngPath!),
                width: 48,
                height: 48,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) =>
                    const Icon(Icons.image_not_supported),
              ),
            )
          : const Icon(Icons.animation),
      title: Text(mod.name),
      subtitle: Text(
        '${mod.statusLabel} • ${mod.sizeLabel}\n${mod.skeletonFileName}',
      ),
      isThreeLine: true,
      trailing: IconButton(
        icon: Icon(
          isFav ? Icons.star : Icons.star_border,
          color: isFav ? Colors.amber : null,
        ),
        tooltip: isFav ? 'Hapus dari favorit' : 'Tambah ke favorit',
        onPressed: () async {
          await _store?.toggleFavorite(mod.skeletonPath);
          setState(() {});
        },
      ),
      onTap: () {
        Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => PreviewScreen(mod: mod)),
        );
      },
    );
  }
}
