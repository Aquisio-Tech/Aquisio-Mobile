import 'package:flutter/material.dart';

/// Paleta oficial da identidade visual do AQUISIO, alinhada ao sistema web.
///
/// Centraliza cores da marca, superfícies, tipografia, bordas e semântica
/// (sucesso, aviso, informação e erro) para garantir consistência em todas as telas.
class CoresAquisio {
  CoresAquisio._();

  // Azul institucional usado em botões, links e logotipo.
  static const Color primaria = Color(0xFF1E40AF);
  static const Color primariaHover = Color(0xFF1D4ED8); // Estado pressionado/ativo.
  static const Color primariaClara = Color(0xFFEFF6FF); // Fundo suave de seleções e selos.

  // Tons neutros claros de fundo, cartões e campos de formulário.
  static const Color fundo = Color(0xFFF8FAFC);
  static const Color superficie = Color(0xFFFFFFFF);
  static const Color superficieCampo = Color(0xFFF8FAFC);
  static const Color superficieSuave = Color(0xFFF1F5F9);
  static const Color grade = Color(
    0x3594A3B8,
  ); // Linhas sutis do fundo quadriculado.

  // Hierarquia de cores de texto, dos títulos escuros às dicas discretas.
  static const Color texto = Color(0xFF0F172A);
  static const Color textoSecundario = Color(0xFF334155);
  static const Color textoSuave = Color(0xFF64748B);
  static const Color dica = Color(0xFF94A3B8);

  // Contornos sutis de cartões e bordas mais definidas para campos.
  static const Color borda = Color(0xFFE2E8F0);
  static const Color bordaCampo = Color(0xFFCBD5E1);

  // Verde para sucesso, autorização e itens sincronizados.
  static const Color sucesso = Color(0xFF15803D);
  static const Color sucessoFundo = Color(0xFFF0FDF4);
  static const Color sucessoBorda = Color(0xFFBBF7D0);

  // Âmbar para alertas, pendências e itens aguardando envio sem conexão.
  static const Color aviso = Color(0xFFB45309);
  static const Color avisoFundo = Color(0xFFFFFBEB);
  static const Color avisoBorda = Color(0xFFFDE68A);

  // Borda azul clara para avisos informativos e rótulos de status.
  static const Color infoBorda = Color(0xFFBFDBFE);

  // Vermelho para erros de validação, cancelamentos e falhas de comunicação.
  static const Color erro = Color(0xFFDC2626);
  static const Color erroTexto = Color(0xFFB91C1C);
  static const Color erroFundo = Color(0xFFFEF2F2);
  static const Color erroBorda = Color(0xFFFECACA);
}
