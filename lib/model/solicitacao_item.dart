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
    final prodId = int.parse(map['produto_id'].toString());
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
          ? int.parse(map['numero_item'].toString())
          : ordemPadrao,
      produtoId: prodId,
      quantidade: double.parse(map['quantidade'].toString()),
      observacao: map['observacao']?.toString(),
      status: (map['status'] ?? statusPadrao).toString(),
      produto: produtoRelacionado,
    );
  }
}
