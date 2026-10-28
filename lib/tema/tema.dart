import 'package:flutter/material.dart';

import 'cores.dart';

/// Tema do app, montado a partir das cores do AQUISIO.
ThemeData temaAquisio() {
  return ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(
      seedColor: CoresAquisio.primaria,
      primary: CoresAquisio.primaria,
      error: CoresAquisio.erro,
      surface: CoresAquisio.superficie,
    ),
    scaffoldBackgroundColor: CoresAquisio.fundo,
    textSelectionTheme: const TextSelectionThemeData(
      cursorColor: CoresAquisio.primaria,
    ),
  );
}
