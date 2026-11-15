import '../data/dao/ordem_compra_item_dao.dart';
import '../data/dao/produto_dao.dart';
import '../model/ordem_compra_item.dart';

/// Repository da tabela `ordem_compra_item` (itens da ordem de compra e cálculo de subtotal).
class OrdemCompraItemRepository {
  final OrdemCompraItemDAO _dao = OrdemCompraItemDAO();
  final ProdutoDAO _produtoDao = ProdutoDAO();

  /// Lista os itens de uma ordem de compra acoplando o `Produto` correspondente.
  Future<List<OrdemCompraItem>> listarPorOrdem(int ordemCompraId) async {
    final itens = await _dao.listarPorOrdem(ordemCompraId);
    if (itens.isEmpty) return const [];

    final produtos = await _produtoDao.pesquisar(apenasAtivos: false);
    final produtosPorId = {for (final p in produtos) p.id: p};

    return [
      for (final item in itens)
        produtosPorId[item.produtoId] == null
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
                produto: produtosPorId[item.produtoId],
              ),
    ];
  }

  /// Substitui os itens pertencentes a uma ordem de compra.
  Future<void> substituirPorOrdem(
    int ordemCompraId,
    List<OrdemCompraItem> itens,
  ) async {
    await _dao.deletarPorOrdem(ordemCompraId);
    for (final item in itens) {
      await _dao.salvarItem(
        OrdemCompraItem(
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
        ),
      );
    }
  }

  /// Calcula o valor total somando os subtotais dos itens da ordem.
  Future<double> calcularValorTotalOrdem(int ordemCompraId) =>
      _dao.calcularValorTotalOrdem(ordemCompraId);

  /// Limpa os itens de ordens de compra.
  Future<void> limpar() => _dao.limpar();
}
