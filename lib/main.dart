import 'package:flutter/material.dart';

import 'telas/login/tela_login.dart';
import 'telas/tema/tema.dart';

void main() => runApp(const AquisioApp());

class AquisioApp extends StatelessWidget {
  const AquisioApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'AQUISIO',
      debugShowCheckedModeBanner: false,
      theme: temaAquisio(),
      home: const TelaLogin(),
    );
  }
}
