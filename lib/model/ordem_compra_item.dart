import 'produto.dart';

/// Item pertencente a uma `OrdemCompra` na tabela `ordem_compra_item`.
class OrdemCompraItem {
  final int id;
  final int ordemCompraId;
  final int produtoId;
  final double quantidade;
  final double precoUnitario;

  /// Descrição salva localmente da condição de pagamento.
  final String? condicaoPagamento;

  /// Prazo de entrega em dias.
  final int? prazoEntrega;
  final double subtotal;

  /// Situação de atendimento do item (`pendente`, `parcial`, `atendido`, `cancelado`).
  final String status;

  /// Produto carregado em memória quando consultado por `JOIN` ou pela API.
  final Produto? produto;

  const OrdemCompraItem({
    required this.id,
    required this.ordemCompraId,
    required this.produtoId,
    required this.quantidade,
    required this.precoUnitario,
    this.condicaoPagamento,
    this.prazoEntrega,
    double? subtotal,
    this.status = 'pendente',
    this.produto,
    // Calcula o subtotal automaticamente quando não vier pronto do banco ou da API.
  }) : subtotal = subtotal ?? (quantidade * precoUnitario);

  /// Converte para o formato da tabela `ordem_compra_item` no SQLite.
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'ordem_compra_id': ordemCompraId,
      'produto_id': produtoId,
      'quantidade': quantidade,
      'preco_unitario': precoUnitario,
      'condicao_pagamento': condicaoPagamento,
      'prazo_entrega': prazoEntrega,
      'subtotal': subtotal,
      'status': status,
    };
  }

  /// Reconstrói o item da ordem a partir do SQLite ou do JSON retornado pela API.
  factory OrdemCompraItem.fromMap(
    Map<String, dynamic> map, {
    int? ordemCompraIdPadrao,
    String? condicaoPagamentoPadrao,
  }) {
    final qtd = double.parse(map['quantidade'].toString());
    final preco = double.parse(map['preco_unitario'].toString());
    final prodId = int.parse(map['produto_id'].toString());

    // Monta o `Produto` relacionado a partir de objeto aninhado da API ou colunas de `JOIN` do SQLite.
    Produto? produtoRelacionado;
    if (map['produto'] is Map<String, dynamic>) {
      produtoRelacionado = Produto.fromMap(map['produto'] as Map<String, dynamic>);
    } else if (map['produto_nome'] != null) {
      produtoRelacionado = Produto(
        id: prodId,
        codigo: (map['produto_codigo'] ?? '').toString(),
        nome: map['produto_nome'].toString(),
        categoriaId: int.tryParse((map['categoria_id'] ?? '0').toString()) ?? 0,
        unidadeSigla: map['unidade_sigla']?.toString(),
      );
    }

    // Prioriza a condição do item, depois a confirmada pela API e por fim o padrão dos dados principais da ordem.
    final rawCondicao = map['condicao_pagamento_confirmada'];
    final condicao = map['condicao_pagamento']?.toString() ??
        (rawCondicao is Map<String, dynamic>
            ? rawCondicao['descricao']?.toString()
            : null) ??
        condicaoPagamentoPadrao;

    return OrdemCompraItem(
      id: int.parse(map['id'].toString()),
      ordemCompraId: int.parse(
        (map['ordem_compra_id'] ?? ordemCompraIdPadrao).toString(),
      ),
      produtoId: prodId,
      quantidade: qtd,
      precoUnitario: preco,
      condicaoPagamento: condicao,
      prazoEntrega: map['prazo_entrega'] != null
          ? int.tryParse(map['prazo_entrega'].toString())
          : null,
      subtotal: map['subtotal'] != null
          ? double.parse(map['subtotal'].toString())
          : qtd * preco,
      status: (map['status'] ?? 'pendente').toString(),
      produto: produtoRelacionado,
    );
  }
}
