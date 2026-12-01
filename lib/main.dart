import 'package:flutter/material.dart';

import 'screens/mod_list_screen.dart';

void main() {
  runApp(const Bd2ViewerApp());
}

class Bd2ViewerApp extends StatelessWidget {
  const Bd2ViewerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'BD2 Viewer',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.teal,
          brightness: Brightness.light,
        ),
        useMaterial3: true,
      ),
      darkTheme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.teal,
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
      ),
      home: const ModListScreen(),
    );
  }
}
