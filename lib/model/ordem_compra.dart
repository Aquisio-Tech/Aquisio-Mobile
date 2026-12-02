import '../data/codigo_padrao.dart';
import 'ordem_compra_item.dart';
import 'sessao.dart';

/// Dados principais da ordem de compra na tabela `ordem_compra`, consultada e autorizada pela gerência de compras.
///
/// Mantém o nome do fornecedor e do comprador salvos localmente para consulta sem internet.
class OrdemCompra {
  final int id;
  final int numero;
  final int? exercicio;
  final String fornecedorNome;
  final int? compradorId;
  final String compradorNome;
  final DateTime dataEmissao;
  final double valorTotal;

  /// Status da ordem (`aberto`, `autorizado`, `enviado`, `parcialmente_atendido`, `concluido`, `cancelado`).
  final String status;
  final DateTime? dataAutorizacao;

  /// Itens vinculados à ordem carregados em memória (`1:N`).
  final List<OrdemCompraItem> itens;

  const OrdemCompra({
    required this.id,
    required this.numero,
    this.exercicio,
    required this.fornecedorNome,
    this.compradorId,
    required this.compradorNome,
    required this.dataEmissao,
    required this.valorTotal,
    this.status = 'aberto',
    this.dataAutorizacao,
    this.itens = const [],
  });

  /// Código oficial formatado no padrão do servidor (ex.: `OC20260001`).
  String get codigoFormatado => CodigoPadrao.documento(
        'OC',
        numero,
        exercicio: exercicio,
        dataReferencia: dataEmissao,
      );

  /// Indica se a ordem está aberta para autorização do gerente de compras.
  bool get podeAutorizar => status == 'aberto';

  /// Permite retirar a autorização somente enquanto a ordem está `autorizado`
  /// (não enviada ou concluída) e nenhum item foi lançado em nota fiscal (`parcial` ou `atendido`).
  bool get podeRetirarAutorizacao =>
      status == 'autorizado' &&
      !itens.any((i) => i.status == 'parcial' || i.status == 'atendido');

  /// Verifica se o usuário de [sessao] é o comprador responsável por esta ordem.
  bool pertenceAoComprador(Sessao sessao) {
    // Prioriza comparação pelo ID numérico `compradorId`; recorre ao nome apenas se o ID faltar.
    if (compradorId != null) {
      return compradorId == sessao.usuarioId;
    }
    final nomeComp = compradorNome.trim().toLowerCase();
    final nomeSessao = sessao.nome.trim().toLowerCase();
    return nomeComp.isNotEmpty && nomeComp == nomeSessao;
  }

  /// Converte para o formato da tabela `ordem_compra` no SQLite.
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'numero': numero,
      'fornecedor_nome': fornecedorNome,
      'comprador_id': compradorId,
      'comprador_nome': compradorNome,
      'data_emissao': dataEmissao.toIso8601String(),
      'valor_total': valorTotal,
      'status': status,
      'data_autorizacao': dataAutorizacao?.toIso8601String(),
    };
  }

  /// Reconstrói a ordem de compra a partir do SQLite ou do JSON retornado pela API.
  factory OrdemCompra.fromMap(
    Map<String, dynamic> map, {
    List<OrdemCompraItem>? itens,
  }) {
    final ordemId = int.parse(map['id'].toString());
    // Extrai fornecedor e comprador tanto de objetos aninhados da API quanto de colunas diretas do SQLite.
    final rawFornecedor = map['fornecedor'];
    final rawComprador = map['comprador_responsavel'] ?? map['comprador'];
    final rawCompradorId =
        map['comprador_id'] ??
        map['comprador_responsavel_id'] ??
        (rawComprador is Map<String, dynamic> ? rawComprador['id'] : null);
    final rawCondicao = map['condicao_pagamento'];

    // A condição de pagamento pode vir nos dados principais da ordem como padrão para os itens.
    final condicaoCapa = rawCondicao is Map<String, dynamic>
        ? rawCondicao['descricao']?.toString()
        : rawCondicao?.toString();

    // Repassa ordemCompraId e condição padrão para itens vindos da API sem esses campos.
    List<OrdemCompraItem> itensCarregados = itens ?? const [];
    if (itens == null && map['itens'] is List) {
      itensCarregados = [
        for (final rawItem in map['itens'] as List)
          if (rawItem is Map<String, dynamic>)
            OrdemCompraItem.fromMap(
              rawItem,
              ordemCompraIdPadrao: ordemId,
              condicaoPagamentoPadrao: condicaoCapa,
            ),
      ];
    }

    return OrdemCompra(
      id: ordemId,
      numero: int.parse(map['numero'].toString()),
      exercicio: map['exercicio'] != null
          ? int.tryParse(map['exercicio'].toString())
          : null,
      fornecedorNome: (map['fornecedor_nome'] ??
              (rawFornecedor is Map<String, dynamic>
                  ? (rawFornecedor['nome_fantasia'] ??
                      rawFornecedor['razao_social'])
                  : ''))
          .toString(),
      compradorId: rawCompradorId != null
          ? int.tryParse(rawCompradorId.toString())
          : null,
      compradorNome: (map['comprador_nome'] ??
              (rawComprador is Map<String, dynamic>
                  ? rawComprador['nome']
                  : ''))
          .toString(),
      dataEmissao: DateTime.parse(
        (map['data_emissao'] ?? map['criado_em']).toString(),
      ),
      valorTotal: double.parse(map['valor_total'].toString()),
      status: (map['status'] ?? 'aberto').toString(),
      dataAutorizacao: map['data_autorizacao'] != null
          ? DateTime.tryParse(map['data_autorizacao'].toString())
          : null,
      itens: itensCarregados,
    );
  }
}
