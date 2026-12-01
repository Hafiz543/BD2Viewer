import 'package:flutter/material.dart';

import 'mod_list_screen.dart';
import 'online_screen.dart';

/// Layar utama dengan 2 tab bawah:
/// - "Mod Lokal": mod dari folder di HP (offline, sudah ada).
/// - "Online": karakter dari repo Jelosus2/BD2-L2D-Viewer (butuh
///   internet saat pertama kali; aset yang sudah di-download tersimpan
///   di HP dan bisa dibuka offline).
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _index = 0;

  static const _pages = [
    ModListScreen(),
    OnlineScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _index,
        children: _pages,
      ),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _index,
        onTap: (i) => setState(() => _index = i),
        items: const [
          BottomNavigationBarItem(
            icon: Icon(Icons.folder),
            label: 'Mod Lokal',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.cloud),
            label: 'Online',
          ),
        ],
      ),
    );
  }
}
