import 'package:flutter/material.dart';

import 'cores.dart';

/// Tema global do app, montado a partir da paleta [CoresAquisio].
///
/// Padroniza Material 3, contraste, alvos mínimos de toque (acessibilidade
/// 48x48dp), tipografia Montserrat em títulos e aparência dos botões/diálogos.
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
    // Garante área mínima de toque confortável mesmo em controles compactos.
    materialTapTargetSize: MaterialTapTargetSize.padded,
    textSelectionTheme: const TextSelectionThemeData(
      cursorColor: CoresAquisio.primaria,
    ),
    // Botão primário para ações principais (entrar, salvar, autorizar).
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
    // Botão secundário com borda para ações auxiliares.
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
    // Botão de texto para links internos e ações discretas.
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
    // Botões de ícone com área mínima de toque de 48x48 dp para acessibilidade.
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        minimumSize: const Size(48, 48),
        tapTargetSize: MaterialTapTargetSize.padded,
      ),
    ),
    // Aparência padrão dos diálogos de confirmação, erro e justificativa.
    dialogTheme: DialogThemeData(
      backgroundColor: CoresAquisio.superficie,
      surfaceTintColor: Colors.transparent, // Evita tonalização automática do Material 3 sobre o fundo branco.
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
