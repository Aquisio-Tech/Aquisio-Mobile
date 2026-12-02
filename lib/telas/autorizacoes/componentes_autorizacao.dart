import 'package:flutter/material.dart';

import '../../model/sessao.dart';
import '../../model/solicitacao.dart';
import '../../model/solicitacao_item.dart';
import '../tema/cores.dart';

/// Verifica se um item da solicitação já avançou para cotação, ordem de compra ou atendimento.
bool itemSolicitacaoEmAndamentoCompras(SolicitacaoItem item) {
  return item.status == 'em_cotacao' ||
      item.status == 'em_ordem' ||
      item.status == 'atendido' ||
      item.status == 'concluido';
}

/// Verifica se a solicitação autorizada ainda pode ter sua autorização retirada.
///
/// Exige permissão de autorizador na sessão, status `'autorizado'` e nenhum item
/// já vinculado a cotação, ordem de compra ou atendimento.
bool solicitacaoPodeRetirarAutorizacao(Solicitacao sol, Sessao sessao) {
  if (!sessao.podeAutorizarSolicitacoes) return false;
  if (sol.status != 'autorizado') return false;
  return !sol.itens.any(itemSolicitacaoEmAndamentoCompras);
}

/// Formata um valor numérico como moeda brasileira (`R$ 1.234,56`).
String formatarMoedaPtBr(double valor) {
  final sinal = valor < 0 ? '-' : '';
  final partes = valor.abs().toStringAsFixed(2).split('.');
  final inteira = partes[0];
  final buffer = StringBuffer();
  // Percorre os dígitos inteiros da esquerda para a direita inserindo ponto a cada milhar.
  for (int i = 0; i < inteira.length; i++) {
    if (i > 0 && (inteira.length - i) % 3 == 0) {
      buffer.write('.');
    }
    buffer.write(inteira[i]);
  }
  return '${sinal}R\$ $buffer,${partes[1]}';
}

/// Etiqueta visual padronizada para exibir o status de solicitações e ordens de compra.
class PilulaStatusCompra extends StatelessWidget {
  const PilulaStatusCompra({super.key, required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    // Mapeia o código do status para o rótulo exibido e suas cores.
    final (rotulo, fundo, borda, texto) = switch (status) {
      'autorizado' => (
        'Autorizada',
        CoresAquisio.sucessoFundo,
        CoresAquisio.sucessoBorda,
        CoresAquisio.sucesso,
      ),
      'enviado' => (
        'Enviada',
        CoresAquisio.primariaClara,
        CoresAquisio.infoBorda,
        CoresAquisio.primaria,
      ),
      'em_cotacao' => (
        'Em cotação',
        CoresAquisio.primariaClara,
        CoresAquisio.infoBorda,
        CoresAquisio.primaria,
      ),
      'parcialmente_atendido' => (
        'Parcial',
        CoresAquisio.avisoFundo,
        CoresAquisio.avisoBorda,
        CoresAquisio.aviso,
      ),
      'concluido' => (
        'Concluída',
        CoresAquisio.superficieSuave,
        CoresAquisio.borda,
        CoresAquisio.textoSecundario,
      ),
      // Solicitação ou item cancelado, fora do fluxo de compras.
      'cancelado' => (
        'Cancelada',
        CoresAquisio.erroFundo,
        CoresAquisio.erroBorda,
        CoresAquisio.erroTexto,
      ),
      // Registro salvo localmente aguardando conexão para envio.
      'aguardando_envio' => (
        'Aguardando envio',
        CoresAquisio.avisoFundo,
        CoresAquisio.avisoBorda,
        CoresAquisio.aviso,
      ),
      _ => (
        'Aberta',
        CoresAquisio.primariaClara,
        CoresAquisio.infoBorda,
        CoresAquisio.primaria,
      ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: fundo,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: borda),
      ),
      child: Text(
        rotulo,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          color: texto,
        ),
      ),
    );
  }
}
