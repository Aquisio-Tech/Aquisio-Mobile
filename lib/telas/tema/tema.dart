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
    materialTapTargetSize: MaterialTapTargetSize.padded,
    textSelectionTheme: const TextSelectionThemeData(
      cursorColor: CoresAquisio.primaria,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        elevation: 0,
        backgroundColor: CoresAquisio.primaria,
        foregroundColor: Colors.white,
        minimumSize: const Size(48, 44),
        tapTargetSize: MaterialTapTargetSize.padded,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
        ),
        textStyle: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: CoresAquisio.textoSecundario,
        backgroundColor: CoresAquisio.superficie,
        side: const BorderSide(color: CoresAquisio.bordaCampo),
        minimumSize: const Size(48, 44),
        tapTargetSize: MaterialTapTargetSize.padded,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
        ),
        textStyle: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: CoresAquisio.primaria,
        minimumSize: const Size(48, 44),
        tapTargetSize: MaterialTapTargetSize.padded,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
        ),
        textStyle: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        minimumSize: const Size(48, 48),
        tapTargetSize: MaterialTapTargetSize.padded,
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: CoresAquisio.superficie,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: CoresAquisio.borda),
      ),
      titleTextStyle: const TextStyle(
        fontFamily: 'Montserrat',
        fontSize: 16.5,
        fontWeight: FontWeight.w700,
        color: CoresAquisio.texto,
      ),
      contentTextStyle: const TextStyle(
        fontSize: 13.5,
        height: 1.45,
        color: CoresAquisio.textoSecundario,
      ),
    ),
  );
}
