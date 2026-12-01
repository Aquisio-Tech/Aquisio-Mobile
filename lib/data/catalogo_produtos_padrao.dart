import '../model/categoria.dart';
import '../model/produto.dart';

/// Catálogo de categorias e produtos sincronizado com a API e mantido em
/// memória para a busca de produtos (com fallback offline pelo SQLite).
class CatalogoProdutosPadrao {
  const CatalogoProdutosPadrao._();

  /// Cache em RAM das categorias sincronizadas da API/SQLite.
  static List<Categoria>? _categoriasSincronizadas;

  /// Cache em RAM dos produtos sincronizados da API/SQLite.
  static List<Produto>? _produtosSincronizados;

  /// Cache em RAM dos IDs dos até 5 produtos recentes do departamento.
  static List<int>? _idsRecentesSincronizados;

  /// Categorias sincronizadas com a API (vazio enquanto nada foi sincronizado).
  static List<Categoria> get categoriasAtuais =>
      _categoriasSincronizadas ?? const <Categoria>[];

  /// Produtos sincronizados com a API (vazio enquanto nada foi sincronizado).
  static List<Produto> get produtosAtuais =>
      _produtosSincronizados ?? const <Produto>[];

  /// IDs dos 5 produtos mais recentemente solicitados pelo departamento ativo.
  static List<int> get idsRecentesAtuais =>
      (_idsRecentesSincronizados ??
              (_produtosSincronizados
                      ?.where((p) => p.status)
                      .map((p) => p.id)
                      .toList() ??
                  const <int>[]))
          .take(5)
          .toList();

  /// Atualiza o cache local com os registros vindos da API.
  static void atualizarCache({
    List<Produto>? produtos,
    List<Categoria>? categorias,
    List<int>? idsRecentes,
  }) {
    if (produtos != null) {
      _produtosSincronizados = List<Produto>.unmodifiable(produtos);
    }
    if (categorias != null) {
      _categoriasSincronizadas = List<Categoria>.unmodifiable(categorias);
    }
    if (idsRecentes != null) {
      _idsRecentesSincronizados = List<int>.unmodifiable(idsRecentes);
    }
  }

  /// Restaura o catálogo para o estado inicial.
  static void limparCache() {
    _produtosSincronizados = null;
    _categoriasSincronizadas = null;
    _idsRecentesSincronizados = null;
  }

  /// Busca um produto pelo ID no catálogo sincronizado (incluindo inativos).
  static Produto? buscarPorId(int id) {
    final sincronizados = _produtosSincronizados;
    if (sincronizados != null) {
      for (final produto in sincronizados) {
        if (produto.id == id) return produto;
      }
    }
    return null;
  }
}
