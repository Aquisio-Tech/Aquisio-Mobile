import '../data/auth_api_client.dart';
import '../data/dao/categoria_dao.dart';
import '../data/dao/produto_dao.dart';
import '../model/categoria.dart';
import '../model/produto.dart';
import '../data/catalogo_produtos_padrao.dart';

/// Repositório da tabela `produto` (catálogo offline, filtro por categoria e recentes).
class ProdutoRepository {
  final ProdutoDAO _dao = ProdutoDAO();
  final CategoriaDAO _categoriaDao = CategoriaDAO();

  /// Pesquisa produtos locais por código, nome ou descrição e associa a `Categoria`.
  Future<List<Produto>> listar({
    String? busca,
    int? categoriaId,
    bool apenasAtivos = true,
  }) async {
    final produtos = await _dao.pesquisar(
      termo: busca,
      categoriaId: categoriaId,
      apenasAtivos: apenasAtivos,
    );
    return _anexarCategorias(produtos);
  }

  /// Lista produtos pedidos recentemente pelo usuário mantendo a ordem dos IDs.
  Future<List<Produto>> listarRecentes(List<int> ids) async {
    final produtos = await _dao.listarRecentesPorIds(ids);
    return _anexarCategorias(produtos);
  }

  /// Busca um produto pelo `id` (inclusive inativo).
  Future<Produto?> buscarPorId(int id) => _dao.buscarPorId(id);

  /// Atualiza o catálogo completo de produtos no SQLite.
  Future<void> salvarLista(List<Produto> produtos) =>
      _dao.salvarCatalogo(produtos);

  /// Consulta produtos na API (`GET /api/produtos?per_page=all`) usando o SQLite quando não há conexão.
  Future<List<Produto>> sincronizar({
    required AuthApiClient api,
    required bool usarBancoLocal,
    required bool modoTesteOffline,
    String? busca,
    int? categoriaId,
  }) async {
    if (modoTesteOffline) {
      return CatalogoProdutosPadrao.produtosAtuais;
    }

    final query = <String, String>{
      'per_page': 'all',
      if (busca != null && busca.trim().isNotEmpty) 'search': busca.trim(), // Filtro de texto enviado ao servidor
      if (categoriaId != null) 'categoria_id': categoriaId.toString(),
    };

    try {
      final json = await api.get('/produtos', queryParameters: query); // Consulta catálogo completo ou filtrado
      final rawList = json['data'];
      final produtos = <Produto>[];
      if (rawList is List) {
        for (final item in rawList) {
          if (item is Map<String, dynamic>) {
            produtos.add(Produto.fromMap(item));
          }
        }
      }

      // Atualiza cache em memória e SQLite apenas na sincronização completa (sem filtros).
      if ((busca == null || busca.trim().isEmpty) && categoriaId == null) {
        CatalogoProdutosPadrao.atualizarCache(produtos: produtos);
        if (usarBancoLocal) {
          try {
            await salvarLista(produtos);
          } catch (_) {}
        }
      }

      return produtos;
    } on AuthApiException catch (e) {
      if (e.semConexao && usarBancoLocal) {
        // Sem conexão, carrega inclusive produtos inativos para manter o histórico e repetição de pedidos íntegros.
        final todosLocais = await listar(apenasAtivos: false);
        if (todosLocais.isNotEmpty) {
          CatalogoProdutosPadrao.atualizarCache(produtos: todosLocais);
          // Após atualizar o cache completo em memória, retorna apenas os ativos filtrados para seleção.
          return await listar(busca: busca, categoriaId: categoriaId);
        }
      }
      rethrow;
    }
  }

  /// Limpa o catálogo local de produtos.
  Future<void> limpar() => _dao.limpar();

  // Associa o objeto Categoria aos produtos em memória usando mapa por ID para evitar consultas repetidas ao banco.
  Future<List<Produto>> _anexarCategorias(List<Produto> produtos) async {
    if (produtos.isEmpty) return const [];
    final categorias = await _categoriaDao.listarTodas();
    final categoriasPorId = <int, Categoria>{
      for (final c in categorias) c.id: c,
    };

    return [
      for (final p in produtos)
        categoriasPorId[p.categoriaId] == null
            ? p
            : Produto(
                id: p.id,
                codigo: p.codigo,
                nome: p.nome,
                descricao: p.descricao,
                categoriaId: p.categoriaId,
                unidadeSigla: p.unidadeSigla,
                status: p.status,
                categoria: categoriasPorId[p.categoriaId],
              ),
    ];
  }
}
