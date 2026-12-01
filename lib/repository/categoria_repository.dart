import '../data/auth_api_client.dart';
import '../data/dao/categoria_dao.dart';
import '../model/categoria.dart';
import '../data/catalogo_produtos_padrao.dart';

/// Repository da tabela `categoria` (sincronização da API e busca aninhada offline).
class CategoriaRepository {
  final CategoriaDAO _dao = CategoriaDAO();

  /// Lista categorias locais (apenas ativas por padrão, para a busca aninhada).
  Future<List<Categoria>> listar({bool apenasAtivas = false}) {
    return apenasAtivas ? _dao.listarAtivas() : _dao.listarTodas();
  }

  /// Pesquisa categorias ativas pelo nome no 2º nível da busca aninhada.
  Future<List<Categoria>> pesquisarPorNome(String termo) =>
      _dao.pesquisarPorNome(termo);

  /// Busca uma categoria específica pelo `id`.
  Future<Categoria?> buscarPorId(int id) => _dao.buscarPorId(id);

  /// Atualiza o catálogo local de categorias no SQLite.
  Future<void> salvarLista(List<Categoria> categorias) =>
      _dao.salvarCatalogo(categorias);

  /// Sincroniza as categorias da API (`GET /api/categorias?per_page=all`) com fallback no SQLite.
  Future<List<Categoria>> sincronizar({
    required AuthApiClient api,
    required bool usarBancoLocal,
    required bool modoTesteOffline,
  }) async {
    if (modoTesteOffline) {
      return CatalogoProdutosPadrao.categoriasAtuais;
    }

    try {
      final json = await api.get(
        '/categorias',
        queryParameters: const {'per_page': 'all'},
      );
      final rawList = json['data'];
      final categorias = <Categoria>[];
      if (rawList is List) {
        for (final item in rawList) {
          if (item is Map<String, dynamic>) {
            // Categorias reservadas são internas do sistema web e não aparecem no catálogo mobile.
            if (item['reservada'] == true || item['reservada'] == 1) {
              continue;
            }
            categorias.add(Categoria.fromMap(item));
          }
        }
      }

      CatalogoProdutosPadrao.atualizarCache(categorias: categorias);
      if (usarBancoLocal) {
        try {
          await salvarLista(categorias);
        } catch (_) {}
      }
      return categorias;
    } on AuthApiException catch (e) {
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
