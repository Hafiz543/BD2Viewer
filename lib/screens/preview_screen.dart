import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../models/mod_entry.dart';
import '../services/preview_server.dart';
import '../services/spine_version.dart';

/// Layar preview Spine fullscreen.
///
/// Animasi ditampilkan WebView. Runtime dipilih dari versi Spine file:
/// PixiJS + Spine 4.2 (preview.html) untuk 4.2, spine-player
/// (preview_player.html) untuk 4.1. Flutter menjalankan server HTTP
/// lokal yang menyajikan file mod, dan mengendalikan animasi lewat
/// JavaScript. Tap pada karakter di WebView menjalankan animasi sentuh.
class PreviewScreen extends StatefulWidget {
  const PreviewScreen({super.key, required this.mod});

  final ModEntry mod;

  @override
  State<PreviewScreen> createState() => _PreviewScreenState();
}

class _PreviewScreenState extends State<PreviewScreen> {
  late final WebViewController _controller;
  PreviewServer? _server;
  bool _serverReady = false;

  List<String> _animations = [];
  List<String> _skins = [];
  String? _currentAnimation;
  String? _currentSkin;
  double _speed = 1.0;
  bool _loop = true;
  bool _paused = false;
  String _background = 'dark';
  String? _loadError;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.transparent)
      ..addJavaScriptChannel(
        'SpineBridge',
        onMessageReceived: _onBridgeMessage,
      );
    _startServer();
  }

  @override
  void dispose() {
    _server?.stop();
    super.dispose();
  }

  Future<void> _startServer() async {
    final server = PreviewServer(Directory(widget.mod.folderPath));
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
      File(widget.mod.skeletonPath),
    );
    final uri = version != null && SpineVersion.majorMinor(version) == '4.1'
        ? server.previewPlayerUri(widget.mod.skeletonFileName, version)
        : server.previewUri(widget.mod.skeletonFileName);
    await _controller.loadRequest(uri);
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
        });
        break;
      case 'error':
        setState(() => _loadError = data['message'] as String?);
        break;
      case 'tap':
        final name = data['animation'] as String? ?? '';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Animasi: $name')),
        );
        if (name.isNotEmpty) {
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
        'bd2-${widget.mod.name}-${DateTime.now().millisecondsSinceEpoch}.png',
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
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.mod.name),
        actions: [
          IconButton(
            icon: const Icon(Icons.fit_screen),
            tooltip: 'Fit ke layar',
            onPressed: () => _runJs('fitView()'),
          ),
          IconButton(
            icon: const Icon(Icons.camera_alt),
            tooltip: 'Screenshot',
            onPressed: () => _runJs('takeScreenshot()'),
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
          Expanded(
            child: Stack(
              children: [
                if (_serverReady)
                  WebViewWidget(controller: _controller)
                else
                  const Center(child: CircularProgressIndicator()),
                // Fallback statis: kalau Spine gagal, PNG tetap tampil.
                if (_loadError != null && widget.mod.pngPath != null)
                  Center(
                    child: Image.file(
                      File(widget.mod.pngPath!),
                      errorBuilder: (_, _, _) => const Icon(
                        Icons.broken_image,
                        size: 64,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          _buildControls(),
        ],
      ),
    );
  }

  Widget _buildControls() {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerLow,
        border: Border(
          top: BorderSide(color: Theme.of(context).dividerColor),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  // value dipakai (bukan initialValue) supaya dropdown ikut
                  // berubah saat animasi diganti lewat tap di karakter.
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
              const Spacer(),
              Text(
                'Ketuk karakter untuk animasi',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
