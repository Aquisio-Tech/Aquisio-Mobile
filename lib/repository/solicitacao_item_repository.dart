import '../data/app_database.dart';
import '../data/dao/produto_dao.dart';
import '../data/dao/solicitacao_item_dao.dart';
import '../model/produto.dart';
import '../model/solicitacao_item.dart';

/// Repositório da tabela `solicitacao_item` (itens da solicitação, vínculo com produto e regras de status).
class SolicitacaoItemRepository {
  final SolicitacaoItemDAO _dao = SolicitacaoItemDAO();
  final ProdutoDAO _produtoDao = ProdutoDAO();

  /// Lista os itens de uma solicitação associando os dados do `Produto` local.
  Future<List<SolicitacaoItem>> listarPorSolicitacao(
    int solicitacaoIdLocal, {
    bool incluirCancelados = true,
    Map<int, Produto>? produtosPorId,
  }) async {
    final itens = await _dao.listarPorSolicitacao(
      solicitacaoIdLocal,
      incluirCancelados: incluirCancelados,
    );
    if (itens.isEmpty) return const [];

    // Reaproveita o mapa de produtos já carregado ou busca inclusive inativos para exibir o histórico.
    final mapaProdutos =
        produtosPorId ??
        {for (final p in await _produtoDao.pesquisar(apenasAtivos: false)) p.id: p};

    return [
      for (final item in itens)
        mapaProdutos[item.produtoId] == null
            ? item
            : SolicitacaoItem(
                idLocal: item.idLocal,
                solicitacaoId: item.solicitacaoId,
                idServidor: item.idServidor,
                numeroItem: item.numeroItem,
                produtoId: item.produtoId,
                quantidade: item.quantidade,
                observacao: item.observacao,
                status: item.status,
                produto: mapaProdutos[item.produtoId],
              ),
    ];
  }

  /// Substitui os itens vinculados a uma solicitação (`solicitacao_id`) em uma única transação.
  Future<List<SolicitacaoItem>> substituirPorSolicitacao(
    int solicitacaoIdLocal,
    List<SolicitacaoItem> itens,
  ) async {
    final db = await AppDatabase.instance.database;
    return db.transaction((txn) async {
      await txn.delete(
        'solicitacao_item',
        where: 'solicitacao_id = ?',
        whereArgs: [solicitacaoIdLocal],
      );
      final salvos = <SolicitacaoItem>[];
      // Recria os itens em sequência na transação para manter a numeração consistente.
      for (var i = 0; i < itens.length; i++) {
        final item = itens[i];
        final numeroItem = item.numeroItem > 0 ? item.numeroItem : i + 1;
        final novo = SolicitacaoItem(
          solicitacaoId: solicitacaoIdLocal,
          idServidor: item.idServidor,
          numeroItem: numeroItem,
          produtoId: item.produtoId,
          quantidade: item.quantidade,
          observacao: item.observacao,
          status: item.status,
          produto: item.produto,
        );
        // Remove `id_local` para o SQLite gerar nova chave automática.
        final mapa = Map<String, dynamic>.from(novo.toMap())..remove('id_local');
        final idItem = await txn.insert('solicitacao_item', mapa);
        salvos.add(
          SolicitacaoItem(
            idLocal: idItem,
            solicitacaoId: solicitacaoIdLocal,
            idServidor: item.idServidor,
            numeroItem: numeroItem,
            produtoId: item.produtoId,
            quantidade: item.quantidade,
            observacao: item.observacao,
            status: item.status,
            produto: item.produto,
          ),
        );
      }
      return salvos;
    });
  }

  /// Cancela um item específico e retorna quantos itens ativos ainda restam na solicitação.
  Future<int> cancelarItem(int idLocal, {required int solicitacaoIdLocal}) async {
    await _dao.cancelarItem(idLocal);
    return _dao.contarItensAtivos(solicitacaoIdLocal);
  }

  /// Cancela todos os itens vinculados à solicitação.
  Future<void> cancelarTodosDaSolicitacao(int solicitacaoIdLocal) =>
      _dao.cancelarTodosDaSolicitacao(solicitacaoIdLocal);

  /// Verifica se algum item já entrou em cotação, ordem de compra ou foi concluído.
  Future<bool> possuiItemEmCotacaoOuOrdem(int solicitacaoIdLocal) =>
      _dao.possuiItemEmCotacaoOuOrdem(solicitacaoIdLocal);

  /// Limpa todos os itens solicitados.
  Future<void> limpar() => _dao.limpar();
}
