import 'package:flutter/material.dart';

import '../tema/cores.dart';

/// Regra individual exigida pela política de senhas corporativas do AQUISIO.
class RegraSenhaItem {
  /// Descrição exibida para o usuário na lista de requisitos.
  final String descricao;

  /// Função predicado que avalia se a senha cumpre esta regra.
  final bool Function(String senha) atendida;

  const RegraSenhaItem({
    required this.descricao,
    required this.atendida,
  });
}

/// Validação e exibição em tempo real dos requisitos mínimos de senha.
class RequisitosSenha extends StatelessWidget {
  const RequisitosSenha({
    super.key,
    required this.senha,
    this.destacarPendencias = false,
  });

  /// Senha atual digitada para validação em tempo real.
  final String senha;

  /// Quando `true`, destaca regras ainda não cumpridas em vermelho.
  final bool destacarPendencias;

  /// Lista fixa das 5 regras de complexidade alinhadas ao backend Laravel.
  static final List<RegraSenhaItem> regras = [
    RegraSenhaItem(
      descricao: 'Pelo menos 12 caracteres',
      atendida: (valor) => valor.length >= 12,
    ),
    RegraSenhaItem(
      descricao: 'Uma letra maiúscula',
      atendida: (valor) => RegExp(r'[A-Z]').hasMatch(valor),
    ),
    RegraSenhaItem(
      descricao: 'Uma letra minúscula',
      atendida: (valor) => RegExp(r'[a-z]').hasMatch(valor),
    ),
    RegraSenhaItem(
      descricao: 'Um número',
      atendida: (valor) => RegExp(r'\d').hasMatch(valor),
    ),
    RegraSenhaItem(
      descricao: 'Um caractere especial (símbolo)',
      atendida: (valor) => RegExp(r'[^A-Za-z0-9]').hasMatch(valor),
    ),
  ];

  /// Indica se a senha cumpre todas as regras mínimas de segurança.
  static bool atendeTodas(String senha) {
    return regras.every((regra) => regra.atendida(senha));
  }

  /// Renderiza a caixa com todas as regras de complexidade da senha.
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: CoresAquisio.superficieCampo,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: CoresAquisio.borda),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Requisitos da nova senha',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: CoresAquisio.textoSecundario,
            ),
          ),
          const SizedBox(height: 8),
          for (int i = 0; i < regras.length; i++) ...[
            if (i > 0) const SizedBox(height: 6),
            _itemRegra(regras[i]),
          ],
        ],
      ),
    );
  }

  /// Renderiza uma regra individual com cor verde quando atendida ou alerta quando pendente.
  Widget _itemRegra(RegraSenhaItem regra) {
    final cumprida = regra.atendida(senha);
    final pendenteComErro = destacarPendencias && !cumprida;

    final corIcone = cumprida
        ? CoresAquisio.sucesso
        : (pendenteComErro ? CoresAquisio.erro : CoresAquisio.dica);
    final corTexto = cumprida
        ? CoresAquisio.sucesso
        : (pendenteComErro ? CoresAquisio.erroTexto : CoresAquisio.textoSuave);

    return Row(
      children: [
        Icon(
          cumprida
              ? Icons.check_circle_rounded
              : (pendenteComErro
                    ? Icons.error_outline_rounded
                    : Icons.radio_button_unchecked_rounded),
          size: 16,
          color: corIcone,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            regra.descricao,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: cumprida ? FontWeight.w600 : FontWeight.w500,
              color: corTexto,
            ),
          ),
        ),
      ],
    );
  }
}

