import 'package:sqflite/sqflite.dart';

import '../data/app_database.dart';
import '../data/dao/ordem_compra_item_dao.dart';
import '../data/dao/produto_dao.dart';
import '../model/ordem_compra_item.dart';
import '../model/produto.dart';

/// Repositório da tabela `ordem_compra_item` (itens da ordem de compra e cálculo de subtotal).
class OrdemCompraItemRepository {
  final OrdemCompraItemDAO _dao = OrdemCompraItemDAO();
  final ProdutoDAO _produtoDao = ProdutoDAO();

  /// Lista os itens de uma ordem de compra associando os dados do `Produto` correspondente.
  Future<List<OrdemCompraItem>> listarPorOrdem(
    int ordemCompraId, {
    Map<int, Produto>? produtosPorId,
  }) async {
    final itens = await _dao.listarPorOrdem(ordemCompraId);
    if (itens.isEmpty) return const [];

    // Carrega o catálogo completo (incluindo inativos) se não houver mapa em cache.
    final mapaProdutos =
        produtosPorId ??
        {for (final p in await _produtoDao.pesquisar(apenasAtivos: false)) p.id: p};

    return [
      for (final item in itens)
        mapaProdutos[item.produtoId] == null
            ? item
            : OrdemCompraItem(
                id: item.id,
                ordemCompraId: item.ordemCompraId,
                produtoId: item.produtoId,
                quantidade: item.quantidade,
                precoUnitario: item.precoUnitario,
                condicaoPagamento: item.condicaoPagamento,
                prazoEntrega: item.prazoEntrega,
                subtotal: item.subtotal,
                status: item.status,
                produto: mapaProdutos[item.produtoId],
              ),
    ];
  }

  /// Substitui os itens pertencentes a uma ordem de compra em lote.
  Future<void> substituirPorOrdem(
    int ordemCompraId,
    List<OrdemCompraItem> itens,
  ) async {
    final db = await AppDatabase.instance.database;
    await db.transaction((txn) async {
      // Remove os itens antigos e grava o lote em transação única substituindo conflitos.
      await txn.delete(
        'ordem_compra_item',
        where: 'ordem_compra_id = ?',
        whereArgs: [ordemCompraId],
      );
      if (itens.isEmpty) return;
      final batch = txn.batch();
      for (final item in itens) {
        final novo = OrdemCompraItem(
          id: item.id,
          ordemCompraId: ordemCompraId,
          produtoId: item.produtoId,
          quantidade: item.quantidade,
          precoUnitario: item.precoUnitario,
          condicaoPagamento: item.condicaoPagamento,
          prazoEntrega: item.prazoEntrega,
          subtotal: item.subtotal,
          status: item.status,
          produto: item.produto,
        );
        // Reconstrói o item vinculado à ordem e agenda inserção em lote.
        batch.insert(
          'ordem_compra_item',
          novo.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      await batch.commit(noResult: true);
    });
  }

  /// Calcula o valor total somando os subtotais dos itens da ordem.
  Future<double> calcularValorTotalOrdem(int ordemCompraId) =>
      _dao.calcularValorTotalOrdem(ordemCompraId);

  /// Limpa os itens de ordens de compra.
  Future<void> limpar() => _dao.limpar();
}
