import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../models/mod_entry.dart';
import '../services/favorites.dart';
import '../services/mod_scanner.dart';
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
    setState(() => _loading = true);
    final mods = await ModScanner.scan(_folder!);
    if (!mounted) return;
    setState(() {
      _mods = mods;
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
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(24),
        child: Text(
          'Tidak ada mod di folder ini.\n\nContoh struktur folder:\n'
          '📁 Mods/\n'
          '  📁 Lathel/\n'
          '    char000104.skel\n'
          '    char000104.atlas\n'
          '    char000104.png',
          textAlign: TextAlign.center,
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
