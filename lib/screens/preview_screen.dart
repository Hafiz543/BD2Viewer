import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../models/mod_entry.dart';
import '../services/preview_server.dart';
import '../services/spine_version.dart';
import '../services/variant_switch.dart';

/// Layar preview Spine fullscreen.
///
/// Animasi ditampilkan WebView. Runtime dipilih dari versi Spine file:
/// PixiJS + Spine 4.2 (preview.html) untuk 4.2, spine-player
/// (preview_player.html) untuk 4.1. Flutter menjalankan server HTTP
/// lokal yang menyajikan file mod, dan mengendalikan animasi lewat
/// JavaScript.
///
/// Varian (online): kalau [variants] berisi lebih dari 1 varian,
/// pemilih varian tampil di atas kontrol dan user bisa pindah varian
/// langsung dari dalam preview — server lama di-stop, server baru
/// di-start untuk folder varian baru, WebView di-reload. Varian yang
/// belum ter-download diambil lewat [onVariantSelected] (mis. download
/// + dialog progress di online_screen). Mod lokal tidak punya varian.
class PreviewScreen extends StatefulWidget {
  const PreviewScreen({
    super.key,
    required this.mod,
    this.variants,
    this.activeVariantLabel,
    this.onVariantSelected,
  });

  final ModEntry mod;

  /// Daftar varian (label + ModEntry kalau sudah tersimpan). Null /
  /// 1 varian = tidak ada pemilih varian (mod lokal).
  final List<PreviewVariant>? variants;

  /// Label varian yang aktif saat preview dibuka.
  final String? activeVariantLabel;

  /// Dipanggil saat user memilih varian yang entry-nya belum tersedia.
  /// Menerima BuildContext preview (untuk dialog progress) + label,
  /// mengembalikan ModEntry varian itu atau null kalau batal/gagal.
  final Future<ModEntry?> Function(BuildContext context, String label)?
      onVariantSelected;

  @override
  State<PreviewScreen> createState() => _PreviewScreenState();
}

class _PreviewScreenState extends State<PreviewScreen> {
  late final WebViewController _controller;
  PreviewServer? _server;
  bool _serverReady = false;

  late ModEntry _currentMod;
  VariantSwitchController? _variantController;
  bool _switchingVariant = false;

  List<String> _animations = [];
  List<String> _skins = [];
  String? _currentAnimation;
  String? _currentSkin;
  double _speed = 1.0;
  bool _loop = true;
  bool _paused = false;
  // Tap = animasi berikutnya: MATI secara default, bisa dinyalakan
  // dari toggle di bawah. Tidak ada SnackBar saat tap — dropdown
  // Animasi sudah menunjukkan animasi yang sedang diputar.
  bool _tapNextEnabled = false;
  String _background = 'dark';
  String? _loadError;
  // Fullscreen: sembunyikan AppBar + panel kontrol, WebView mengisi
  // seluruh layar (seekbar di dalam halaman preview tetap tampil).
  bool _isFullscreen = false;

  @override
  void initState() {
    super.initState();
    _currentMod = widget.mod;
    if (widget.variants != null && widget.variants!.length > 1) {
      _variantController = VariantSwitchController(
        variants: widget.variants!,
        activeLabel: widget.activeVariantLabel ??
            widget.variants!.first.label,
      );
    }
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.transparent)
      ..addJavaScriptChannel(
        'SpineBridge',
        onMessageReceived: _onBridgeMessage,
      );
    _startServer(_currentMod);
  }

  @override
  void dispose() {
    _server?.stop();
    // Kembalikan bar sistem kalau keluar dari preview saat fullscreen.
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  void _toggleFullscreen() {
    setState(() => _isFullscreen = !_isFullscreen);
    SystemChrome.setEnabledSystemUIMode(
      _isFullscreen ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge,
    );
  }

  Future<void> _startServer(ModEntry mod) async {
    await _server?.stop();
    _server = null;
    if (mounted) {
      setState(() {
        _serverReady = false;
        _animations = [];
        _skins = [];
        _currentAnimation = null;
        _currentSkin = null;
        _speed = 1.0;
        _loop = true;
        _paused = false;
        _tapNextEnabled = false;
        _background = 'dark';
        _loadError = null;
      });
    }
    final server = PreviewServer(Directory(mod.folderPath));
    await server.start();
    _server = server;
    if (!mounted) return;
    setState(() => _serverReady = true);
    // Pilih runtime berdasarkan versi Spine file ini: Pixi hanya
    // mendukung 4.2, spine-player dipakai untuk 4.1 (dan 4.2 kalau
    // versinya tidak terdeteksi? tidak — versi tidak dikenal tetap
    // pakai Pixi 4.2 seperti sebelumnya, supaya perilaku lama tidak
    // berubah; halaman Pixi akan menampilkan error yang jelas).
    final version = await SpineVersion.detectFile(
      File(mod.skeletonPath),
    );
    final atlasName =
        mod.atlasPath != null ? p.basename(mod.atlasPath!) : null;
    final uri = version != null && SpineVersion.majorMinor(version) == '4.1'
        ? server.previewPlayerUri(
            mod.skeletonFileName,
            version,
            atlasFileName: atlasName,
          )
        : server.previewUri(
            mod.skeletonFileName,
            atlasFileName: atlasName,
          );
    await _controller.loadRequest(uri);
  }

  /// Pindah varian dari dalam preview (hanya online, varian > 1).
  Future<void> _switchVariant(String label) async {
    final controller = _variantController;
    if (controller == null || _switchingVariant) return;
    if (label == controller.activeLabel) return;
    setState(() => _switchingVariant = true);
    final entry = await controller.select(
      label,
      (l) async {
        final resolver = widget.onVariantSelected;
        if (resolver == null) return null;
        return resolver(context, l);
      },
    );
    if (!mounted) return;
    if (entry == null) {
      setState(() => _switchingVariant = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Varian "$label" gagal dibuka.')),
      );
      return;
    }
    _currentMod = entry;
    await _startServer(entry);
    if (!mounted) return;
    setState(() => _switchingVariant = false);
  }

  void _onBridgeMessage(JavaScriptMessage message) {
    final data = jsonDecode(message.message) as Map<String, dynamic>;
    final type = data['type'] as String?;
    if (!mounted) return;
    switch (type) {
      case 'ready':
        setState(() {
          _animations =
              (data['animations'] as List?)?.cast<String>() ?? [];
          _skins = (data['skins'] as List?)?.cast<String>() ?? [];
          _currentAnimation = data['current'] as String?;
          if (_skins.isNotEmpty) _currentSkin = _skins.first;
          _loadError = null;
          _paused = false;
        });
        // Pastikan animasi langsung gerak saat preview dibuka
        // (jangan nunggu tombol play ditekan dulu).
        _runJs('setPaused(false)');
        break;
      case 'error':
        setState(() => _loadError = data['message'] as String?);
        break;
      case 'tap':
        // Tap pindah ke animasi berikutnya (kalau toggle menyala).
        // Hanya update dropdown — sengaja tanpa SnackBar supaya tidak
        // menutupi layar/kontrol seperti "Animasi: idle" sebelumnya.
        final name = data['animation'] as String?;
        if (name != null && name.isNotEmpty) {
          setState(() => _currentAnimation = name);
        }
        break;
      case 'screenshot':
        _saveScreenshot(data['data'] as String? ?? '');
        break;
    }
  }

  Future<void> _runJs(String script) async {
    if (!_serverReady) return;
    try {
      await _controller.runJavaScript(script);
    } catch (_) {
      // WebView belum siap; perintah diabaikan.
    }
  }

  Future<void> _saveScreenshot(String dataUrl) async {
    try {
      final base64 = dataUrl.split(',').last;
      final bytes = base64Decode(base64);
      final dir = await getDownloadsDirectory() ??
          await getExternalStorageDirectory() ??
          await getTemporaryDirectory();
      final file = File(p.join(
        dir.path,
        'bd2-${_currentMod.name}-${DateTime.now().millisecondsSinceEpoch}.png',
      ));
      await file.writeAsBytes(bytes);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Screenshot tersimpan: ${file.path}')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Screenshot gagal: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    // Di fullscreen, tombol kembali keluar dari fullscreen dulu
    // (bukan langsung menutup preview).
    return PopScope(
      canPop: !_isFullscreen,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _isFullscreen) _toggleFullscreen();
      },
      child: _isFullscreen ? _buildFullscreen() : _buildNormal(),
    );
  }

  /// Fullscreen: hanya WebView + tombol melayang (keluar fullscreen,
  /// screenshot). Seekbar tetap ada di dalam halaman preview.
  Widget _buildFullscreen() {
    return Scaffold(
      body: Stack(
        children: [
          _buildPreviewArea(),
          Positioned(
            top: 12,
            right: 12,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _floatingButton(
                  Icons.camera_alt,
                  'Screenshot',
                  () => _runJs('takeScreenshot()'),
                ),
                const SizedBox(width: 8),
                _floatingButton(
                  Icons.fullscreen_exit,
                  'Keluar fullscreen',
                  _toggleFullscreen,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNormal() {
    return Scaffold(
      appBar: AppBar(
        title: Text(_currentMod.name),
        actions: [
          IconButton(
            icon: const Icon(Icons.camera_alt),
            tooltip: 'Screenshot',
            onPressed: () => _runJs('takeScreenshot()'),
          ),
          IconButton(
            icon: const Icon(Icons.fullscreen),
            tooltip: 'Fullscreen',
            onPressed: _toggleFullscreen,
          ),
        ],
      ),
      body: Column(
        children: [
          if (_loadError != null)
            Container(
              width: double.infinity,
              color: Colors.red.shade900,
              padding: const EdgeInsets.all(12),
              child: Text(
                _loadError!,
                style: const TextStyle(color: Colors.white),
              ),
            ),
          Expanded(child: _buildPreviewArea()),
          _buildControls(),
        ],
      ),
    );
  }

  /// Area preview (WebView + tombol zoom melayang ala web viewer).
  Widget _buildPreviewArea() {
    return Stack(
      children: [
        if (_serverReady)
          WebViewWidget(controller: _controller)
        else
          const Center(child: CircularProgressIndicator()),
        // Fallback statis: kalau Spine gagal, PNG tetap tampil.
        if (_loadError != null && _currentMod.pngPath != null)
          Center(
            child: Image.file(
              File(_currentMod.pngPath!),
              errorBuilder: (_, _, _) => const Icon(
                Icons.broken_image,
                size: 64,
              ),
            ),
          ),
        // Zoom melayang di kanan tengah (seperti - / + di web viewer);
        // ditaruh di tengah supaya tidak menutupi seekbar di bawah.
        Align(
          alignment: Alignment.centerRight,
          child: Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _floatingButton(
                  Icons.add,
                  'Perbesar',
                  () => _runJs('zoomIn()'),
                ),
                const SizedBox(height: 8),
                _floatingButton(
                  Icons.remove,
                  'Perkecil',
                  () => _runJs('zoomOut()'),
                ),
                const SizedBox(height: 8),
                _floatingButton(
                  Icons.fit_screen,
                  'Fit ke layar',
                  () => _runJs('fitView()'),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// Tombol bulat gelap transparan di atas preview.
  Widget _floatingButton(
    IconData icon,
    String tooltip,
    VoidCallback onPressed,
  ) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.black.withValues(alpha: 0.55),
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          child: SizedBox(
            width: 44,
            height: 44,
            child: Icon(icon, color: Colors.white, size: 22),
          ),
        ),
      ),
    );
  }

  Widget _buildControls() {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerLow,
        border: Border(
          top: BorderSide(color: Theme.of(context).dividerColor),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_variantController?.hasMultiple ?? false)
            _buildVariantPicker(),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  // value dipakai (bukan initialValue) supaya dropdown
                  // ikut berubah saat animasi pertama dilaporkan bridge.
                  // ignore: deprecated_member_use
                  value: _currentAnimation,
                  decoration: const InputDecoration(
                    labelText: 'Animasi',
                    isDense: true,
                    border: OutlineInputBorder(),
                  ),
                  items: _animations
                      .map((a) =>
                          DropdownMenuItem(value: a, child: Text(a)))
                      .toList(),
                  onChanged: (name) {
                    if (name == null) return;
                    setState(() => _currentAnimation = name);
                    _runJs(
                        'playAnimation(${jsonEncode(name)}, $_loop)');
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: DropdownButtonFormField<String>(
                  // ignore: deprecated_member_use
                  value: _currentSkin,
                  decoration: const InputDecoration(
                    labelText: 'Skin',
                    isDense: true,
                    border: OutlineInputBorder(),
                  ),
                  items: _skins
                      .map((s) =>
                          DropdownMenuItem(value: s, child: Text(s)))
                      .toList(),
                  onChanged: (name) {
                    if (name == null) return;
                    setState(() => _currentSkin = name);
                    _runJs('setSkin(${jsonEncode(name)})');
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              IconButton(
                icon: Icon(_paused ? Icons.play_arrow : Icons.pause),
                tooltip: _paused ? 'Mainkan' : 'Jeda',
                onPressed: () {
                  setState(() => _paused = !_paused);
                  _runJs('setPaused($_paused)');
                },
              ),
              const Text('Loop'),
              Switch(
                value: _loop,
                onChanged: (v) {
                  setState(() => _loop = v);
                  _runJs('setLoop($v)');
                },
              ),
              Expanded(
                child: Row(
                  children: [
                    const Text('0.25x'),
                    Expanded(
                      child: Slider(
                        value: _speed,
                        min: 0.25,
                        max: 2.0,
                        divisions: 7,
                        label: '${_speed.toStringAsFixed(2)}x',
                        onChanged: (v) {
                          setState(() => _speed = v);
                          _runJs('setSpeed($v)');
                        },
                      ),
                    ),
                    const Text('2x'),
                    Text(
                      '${_speed.toStringAsFixed(2)}x',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
              ),
            ],
          ),
          Row(
            children: [
              const Text('Tap = animasi berikutnya'),
              Switch(
                value: _tapNextEnabled,
                onChanged: (v) {
                  setState(() => _tapNextEnabled = v);
                  _runJs('setTapEnabled($v)');
                },
              ),
            ],
          ),
          Row(
            children: [
              const Text('Background: '),
              const SizedBox(width: 4),
              for (final entry in {
                'dark': 'Gelap',
                'light': 'Terang',
                'grid': 'Grid',
              }.entries)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    label: Text(entry.value),
                    selected: _background == entry.key,
                    onSelected: (_) {
                      setState(() => _background = entry.key);
                      _runJs(
                          'setBackground(${jsonEncode(entry.key)})');
                    },
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildVariantPicker() {
    final controller = _variantController!;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          const Text('Varian: '),
          const SizedBox(width: 4),
          for (final label in controller.labels)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: ChoiceChip(
                label: Text(label),
                selected: controller.activeLabel == label,
                onSelected: _switchingVariant
                    ? null
                    : (_) => _switchVariant(label),
              ),
            ),
          if (_switchingVariant)
            const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
        ],
      ),
    );
  }
}
