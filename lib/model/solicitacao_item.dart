import 'produto.dart';

/// Item solicitado dentro de uma `Solicitacao` na tabela `solicitacao_item`.
class SolicitacaoItem {
  /// Chave local no SQLite; `idServidor` é preenchido após sincronizar com a API.
  final int? idLocal;

  /// Referência para `solicitacao.id_local`.
  final int? solicitacaoId;
  final int? idServidor;
  final int numeroItem;
  final int produtoId;
  final double quantidade;
  final String? observacao;

  /// Situação do item (`aberto`, `autorizado`, `em_cotacao`, `em_ordem`, `cancelado`, `concluido`).
  final String status;

  /// Produto carregado em memória quando consultado por `JOIN` ou pela API.
  final Produto? produto;

  const SolicitacaoItem({
    this.idLocal,
    this.solicitacaoId,
    this.idServidor,
    required this.numeroItem,
    required this.produtoId,
    required this.quantidade,
    this.observacao,
    this.status = 'aberto',
    this.produto,
  });

  /// Converte para o formato da tabela `solicitacao_item` no SQLite.
  Map<String, dynamic> toMap() {
    return {
      'id_local': idLocal,
      'solicitacao_id': solicitacaoId,
      'id_servidor': idServidor,
      'numero_item': numeroItem,
      'produto_id': produtoId,
      'quantidade': quantidade,
      'observacao': observacao,
      'status': status,
    };
  }

  /// Monta o item no formato esperado pela API ao criar ou editar a solicitação.
  Map<String, dynamic> toApiMap() {
    return {
      'produto_id': produtoId,
      'quantidade': quantidade,
      // Só envia `observacao` quando houver texto útil, evitando campo vazio no servidor.
      if (observacao != null && observacao!.trim().isNotEmpty)
        'observacao': observacao!.trim(),
    };
  }

  /// Reconstrói o item a partir do SQLite ou do JSON retornado pela API.
  factory SolicitacaoItem.fromMap(
    Map<String, dynamic> map, {
    int ordemPadrao = 1,
    String statusPadrao = 'aberto',
  }) {
    final rawProduto = map['produto'];
    final prodId = int.tryParse(
          (map['produto_id'] ??
                  (rawProduto is Map<String, dynamic> ? rawProduto['id'] : null) ??
                  0)
              .toString(),
        ) ??
        0;
    Produto? produtoRelacionado;

    // Restringe os status válidos do item para evitar confusão com valores numéricos do produto.
    final rawStatus = map['status'];
    final statusStr = rawStatus?.toString().trim().toLowerCase();
    const statusPermitidosItem = {
      'aberto',
      'autorizado',
      'em_cotacao',
      'em_ordem',
      'concluido',
      'cancelado',
    };
    // A API pode enviar o status numérico do produto (1/0) no item; nesses casos, herda o status da solicitação.
    final statusItem = (statusStr != null && statusPermitidosItem.contains(statusStr))
        ? statusStr
        : statusPadrao;

    // Reconstrói o produto relacionado por objeto aninhado (API) ou colunas de `JOIN` (SQLite).
    if (rawProduto is Map<String, dynamic>) {
      produtoRelacionado = Produto.fromMap(rawProduto);
    } else if (map['produto_nome'] != null) {
      produtoRelacionado = Produto(
        id: prodId,
        codigo: (map['produto_codigo'] ?? '').toString(),
        nome: map['produto_nome'].toString(),
        categoriaId: int.tryParse((map['categoria_id'] ?? '0').toString()) ?? 0,
        unidadeSigla: map['unidade_sigla']?.toString(),
        status: rawStatus == null ||
            rawStatus == 1 ||
            rawStatus == true ||
            statusPermitidosItem.contains(statusStr),
      );
    }

    return SolicitacaoItem(
      idLocal: map['id_local'] != null
          ? int.tryParse(map['id_local'].toString())
          : null,
      solicitacaoId: map['solicitacao_id'] != null
          ? int.tryParse(map['solicitacao_id'].toString())
          : null,
      idServidor: (map['id_servidor'] ?? map['id']) != null
          ? int.tryParse((map['id_servidor'] ?? map['id']).toString())
          : null,
      numeroItem: map['numero_item'] != null
          ? (int.tryParse(map['numero_item'].toString()) ?? ordemPadrao)
          : ordemPadrao,
      produtoId: prodId,
      // Aceita separador decimal com vírgula vindo de entrada manual.
      quantidade: double.tryParse(
            (map['quantidade'] ?? '0').toString().replaceAll(',', '.'),
          ) ??
          0,
      observacao: map['observacao']?.toString(),
      status: statusItem,
      produto: produtoRelacionado,
    );
  }
}
