import '../data/auth_api_client.dart';
import '../data/dao/categoria_dao.dart';
import '../model/categoria.dart';
import '../data/catalogo_produtos_padrao.dart';

/// Repositório da tabela `categoria` (sincronização com a API e filtro offline por categoria).
class CategoriaRepository {
  final CategoriaDAO _dao = CategoriaDAO();

  /// Lista categorias locais (apenas ativas por padrão, para o filtro de busca).
  Future<List<Categoria>> listar({bool apenasAtivas = false}) {
    return apenasAtivas ? _dao.listarAtivas() : _dao.listarTodas();
  }

  /// Pesquisa categorias ativas pelo nome no filtro de produtos.
  Future<List<Categoria>> pesquisarPorNome(String termo) =>
      _dao.pesquisarPorNome(termo);

  /// Busca uma categoria específica pelo `id`.
  Future<Categoria?> buscarPorId(int id) => _dao.buscarPorId(id);

  /// Atualiza o catálogo local de categorias no SQLite.
  Future<void> salvarLista(List<Categoria> categorias) =>
      _dao.salvarCatalogo(categorias);

  /// Sincroniza as categorias da API (`GET /api/categorias?per_page=all`) usando o SQLite quando não há conexão.
  Future<List<Categoria>> sincronizar({
    required AuthApiClient api,
    required bool usarBancoLocal,
    required bool modoTesteOffline,
  }) async {
    // Em testes de widget sem API, retorna o catálogo padrão em memória.
    if (modoTesteOffline) {
      return CatalogoProdutosPadrao.categoriasAtuais;
    }

    try {
      // Solicita todas as categorias sem paginação para compor o filtro offline completo.
      final json = await api.get(
        '/categorias',
        queryParameters: const {'per_page': 'all'},
      );
      final rawList = json['data'];
      final categorias = <Categoria>[];
      if (rawList is List) {
        for (final item in rawList) {
          if (item is Map<String, dynamic>) {
            // Categorias reservadas são internas do sistema web e não aparecem no catálogo do app.
            if (item['reservada'] == true || item['reservada'] == 1) {
              continue;
            }
            categorias.add(Categoria.fromMap(item));
          }
        }
      }

      // Atualiza o cache em memória e salva no SQLite para uso sem internet.
      CatalogoProdutosPadrao.atualizarCache(categorias: categorias);
      if (usarBancoLocal) {
        try {
          await salvarLista(categorias);
        } catch (_) {}
      }
      return categorias;
    } on AuthApiException catch (e) {
      // Sem conexão com a API, retorna as categorias ativas salvas no SQLite.
      if (e.semConexao && usarBancoLocal) {
        final locais = await listar(apenasAtivas: true);
        if (locais.isNotEmpty) {
          CatalogoProdutosPadrao.atualizarCache(categorias: locais);
          return locais;
        }
      }
      rethrow;
    }
  }

  /// Limpa as categorias salvas localmente.
  Future<void> limpar() => _dao.limpar();
}
