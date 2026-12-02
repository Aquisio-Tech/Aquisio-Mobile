import '../model/categoria.dart';
import '../model/produto.dart';

/// Catálogo de categorias e produtos mantido em memória para busca rápida
/// (sincronizado da API e restaurado do SQLite quando sem conexão).
class CatalogoProdutosPadrao {
  const CatalogoProdutosPadrao._();

  /// Cache em memória das categorias sincronizadas da API ou do SQLite.
  static List<Categoria>? _categoriasSincronizadas;

  /// Cache em memória dos produtos sincronizados da API ou do SQLite.
  static List<Produto>? _produtosSincronizados;

  /// Cache em memória dos IDs dos até 5 produtos recentes do departamento.
  static List<int>? _idsRecentesSincronizados;

  /// Categorias atualmente carregadas (vazio enquanto nada foi sincronizado).
  static List<Categoria> get categoriasAtuais =>
      _categoriasSincronizadas ?? const <Categoria>[];

  /// Produtos atualmente carregados (vazio enquanto nada foi sincronizado).
  static List<Produto> get produtosAtuais =>
      _produtosSincronizados ?? const <Produto>[];

  /// IDs dos 5 produtos mais recentemente solicitados pelo departamento ativo.
  ///
  /// Quando a lista de recentes ainda não foi recebida, usa até 5 produtos ativos.
  static List<int> get idsRecentesAtuais =>
      (_idsRecentesSincronizados ??
              (_produtosSincronizados
                      ?.where((p) => p.status)
                      .map((p) => p.id)
                      .toList() ??
                  const <int>[]))
          .take(5)
          .toList();

  /// Atualiza o cache em memória com listas imutáveis vindas da API ou do SQLite.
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

  /// Limpa o cache em memória do catálogo.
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
