import 'package:flutter/material.dart';

/// Cores da identidade visual do AQUISIO, as mesmas do sistema web.
class CoresAquisio {
  CoresAquisio._();

  // Marca
  static const Color primaria = Color(0xFF1E40AF);
  static const Color primariaHover = Color(0xFF1D4ED8);
  static const Color primariaClara = Color(0xFFEFF6FF);

  // Fundo e superfícies
  static const Color fundo = Color(0xFFF8FAFC);
  static const Color superficie = Color(0xFFFFFFFF);
  static const Color superficieCampo = Color(0xFFF8FAFC);
  static const Color superficieSuave = Color(0xFFF1F5F9);
  static const Color grade = Color(
    0x3594A3B8,
  ); // linhas do fundo quadriculado com opacidade refinada

  // Texto
  static const Color texto = Color(0xFF0F172A);
  static const Color textoSecundario = Color(0xFF334155);
  static const Color textoSuave = Color(0xFF64748B);
  static const Color dica = Color(0xFF94A3B8);

  // Bordas
  static const Color borda = Color(0xFFE2E8F0);
  static const Color bordaCampo = Color(0xFFCBD5E1);

  // Status semânticos
  static const Color sucesso = Color(0xFF15803D);
  static const Color sucessoFundo = Color(0xFFF0FDF4);
  static const Color sucessoBorda = Color(0xFFBBF7D0);

  static const Color aviso = Color(0xFFB45309);
  static const Color avisoFundo = Color(0xFFFFFBEB);
  static const Color avisoBorda = Color(0xFFFDE68A);

  static const Color infoBorda = Color(0xFFBFDBFE);

  // Erro
  static const Color erro = Color(0xFFDC2626);
  static const Color erroTexto = Color(0xFFB91C1C);
  static const Color erroFundo = Color(0xFFFEF2F2);
  static const Color erroBorda = Color(0xFFFECACA);
}
