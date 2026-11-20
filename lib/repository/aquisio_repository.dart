import 'dart:io';

import '../data/auth_api_client.dart';
import '../data/token_storage.dart';
import '../model/categoria.dart';
import '../model/notificacao.dart';
import '../model/ordem_compra.dart';
import '../model/produto.dart';
import '../model/solicitacao.dart';
import '../telas/estabelecimento/tela_selecao_estabelecimento.dart';
import '../telas/produtos/tela_busca_produtos.dart';
import 'auth_repository.dart';
import 'categoria_repository.dart';
import 'fila_sincronizacao_repository.dart';
import 'notificacao_repository.dart';
import 'ordem_compra_repository.dart';
import 'produto_repository.dart';
import 'solicitacao_repository.dart';

/// Fachada operacional que delega cada entidade ao seu respectivo Repository por tabela.
class AquisioRepository {
  AquisioRepository({
    AuthApiClient? apiClient,
    bool? habilitarBancoLocal,
    bool? modoTesteOffline,
  }) : _api = apiClient ?? AuthApiClient(),
       _usarBancoLocal =
           habilitarBancoLocal ??
           !Platform.environment.containsKey('FLUTTER_TEST'),
       _modoTesteOffline =
           modoTesteOffline ??
           (apiClient == null &&
               Platform.environment.containsKey('FLUTTER_TEST'));

  static AquisioRepository instance = AquisioRepository();

  final AuthApiClient _api;
  final bool _usarBancoLocal;
  final bool _modoTesteOffline;

  final CategoriaRepository _categoriaRepo = CategoriaRepository();
  final ProdutoRepository _produtoRepo = ProdutoRepository();
  final SolicitacaoRepository _solicitacaoRepo = SolicitacaoRepository();
  final OrdemCompraRepository _ordemRepo = OrdemCompraRepository();
  final NotificacaoRepository _notificacaoRepo = NotificacaoRepository();
  final FilaSincronizacaoRepository _filaRepo = FilaSincronizacaoRepository();

  bool get modoTesteOffline => _modoTesteOffline;

  Future<bool> verificarConexaoApi() async {
    if (_modoTesteOffline) return true;
    try {
      await _api.get('/sanctum/csrf-cookie');
      return true;
    } on AuthApiException catch (e) {
      return !e.semConexao;
    } catch (_) {
      return false;
    }
  }

  Future<List<Categoria>> listarCategorias() {
    return _categoriaRepo.sincronizar(
      api: _api,
      usarBancoLocal: _usarBancoLocal,
      modoTesteOffline: _modoTesteOffline,
    );
  }

  Future<List<Produto>> listarProdutos({String? busca, int? categoriaId}) {
    return _produtoRepo.sincronizar(
      api: _api,
      usarBancoLocal: _usarBancoLocal,
      modoTesteOffline: _modoTesteOffline,
      busca: busca,
      categoriaId: categoriaId,
    );
  }

  Future<({List<Produto> produtos, List<Categoria> categorias})>
  sincronizarCatalogo() async {
    if (_modoTesteOffline) {
      return (
        produtos: CatalogoProdutosPadrao.produtosAtuais,
        categorias: CatalogoProdutosPadrao.categoriasAtuais,
      );
    }

    final resultados = await Future.wait<Object>([
      listarCategorias(),
      listarProdutos(),
    ]);
    final categorias = resultados[0] as List<Categoria>;
    final produtos = resultados[1] as List<Produto>;

    CatalogoProdutosPadrao.atualizarCache(
      produtos: produtos,
      categorias: categorias,
    );
    return (produtos: produtos, categorias: categorias);
  }

  Future<List<Solicitacao>> listarSolicitacoes() async {
    if (_usarBancoLocal && !_modoTesteOffline) {
      try {
        await sincronizarFilaPendente();
      } catch (_) {}
    }
    return _solicitacaoRepo.sincronizar(
      api: _api,
      usarBancoLocal: _usarBancoLocal,
      modoTesteOffline: _modoTesteOffline,
    );
  }

  Future<Solicitacao> criarSolicitacao(
    Solicitacao solicitacao, {
    int? usuarioSolicitanteId,
  }) {
    return _solicitacaoRepo.criar(
      api: _api,
      usarBancoLocal: _usarBancoLocal,
      solicitacao: solicitacao,
      usuarioSolicitanteId: usuarioSolicitanteId,
    );
  }

  Future<Solicitacao> atualizarSolicitacao(
    int idServidor,
    Map<String, dynamic> payload, {
    Solicitacao? rascunho,
    String? motivoCancelamento,
  }) {
    return _solicitacaoRepo.atualizarRemotoOuEnfileirar(
      api: _api,
      usarBancoLocal: _usarBancoLocal,
      idServidor: idServidor,
      payload: payload,
      rascunho: rascunho,
      motivoCancelamento: motivoCancelamento,
    );
  }

  Future<Solicitacao> autorizarSolicitacao(
    Solicitacao solicitacao, {
    int? gerenteId,
  }) async {
    final idServidor = solicitacao.idServidor ?? solicitacao.numero;
    if (idServidor == null) {
      throw const AuthApiException(
        message:
            'A solicitação precisa estar sincronizada para ser autorizada.',
      );
    }

    return atualizarSolicitacao(idServidor, {
      'status': 'autorizado',
      'gerente_responsavel_id': ?gerenteId,
      'data_autorizacao': DateTime.now().toIso8601String(),
    }, rascunho: solicitacao);
  }

  Future<Solicitacao> cancelarSolicitacao(
    Solicitacao solicitacao, {
    required String motivo,
  }) {
    return _solicitacaoRepo.cancelar(
      api: _api,
      usarBancoLocal: _usarBancoLocal,
      solicitacao: solicitacao,
      motivo: motivo,
    );
  }

  Future<List<OrdemCompra>> listarOrdensCompra() {
    return _ordemRepo.sincronizar(
      api: _api,
      usarBancoLocal: _usarBancoLocal,
      modoTesteOffline: _modoTesteOffline,
    );
  }

  Future<OrdemCompra> atualizarStatusOrdemCompra(
    OrdemCompra ordem, {
    required String novoStatus,
    int? aprovadorId,
  }) {
    return _ordemRepo.atualizarStatus(
      api: _api,
      usarBancoLocal: _usarBancoLocal,
      ordem: ordem,
      novoStatus: novoStatus,
      aprovadorId: aprovadorId,
    );
  }

  Future<List<Notificacao>> listarNotificacoes() {
    return _notificacaoRepo.sincronizar(
      api: _api,
      usarBancoLocal: _usarBancoLocal,
      modoTesteOffline: _modoTesteOffline,
    );
  }

  Future<void> marcarNotificacaoLida(int id) {
    return _notificacaoRepo.registrarLeitura(
      api: _api,
      usarBancoLocal: _usarBancoLocal,
      modoTesteOffline: _modoTesteOffline,
      id: id,
    );
  }

  Future<void> marcarTodasNotificacoesLidas() {
    return _notificacaoRepo.registrarLeituraDeTodas(
      api: _api,
      usarBancoLocal: _usarBancoLocal,
      modoTesteOffline: _modoTesteOffline,
    );
  }

  Future<int> contarOperacoesPendentes() async {
    if (_modoTesteOffline || !_usarBancoLocal) return 0;
    return _filaRepo.contarPendentes();
  }

  Future<int> sincronizarFilaPendente() async {
    if (_modoTesteOffline || !_usarBancoLocal) return 0;
    return _filaRepo.sincronizarPendentes(
      api: _api,
      solicitacaoRepository: _solicitacaoRepo,
    );
  }

  /// Apaga todos os dados locais das tabelas do SQLite ao encerrar a sessão (logout).
  Future<void> limparDadosLocais() async {
    if (_modoTesteOffline || !_usarBancoLocal) return;
    try {
      await _filaRepo.limpar();
      await _solicitacaoRepo.limpar();
      await _ordemRepo.limpar();
      await _notificacaoRepo.limpar();
      await _produtoRepo.limpar();
      await _categoriaRepo.limpar();
    } catch (_) {}
  }

  Future<List<OpcaoEstabelecimento>> listarEstabelecimentos() async {
    if (_modoTesteOffline) {
      return OpcaoEstabelecimento.padrao;
    }

    try {
      final json = await _api.get('/estabelecimentos');
      final rawList = json['data'];
      final lista = <OpcaoEstabelecimento>[];
      if (rawList is List) {
        for (final item in rawList) {
          if (item is Map<String, dynamic>) {
            lista.add(OpcaoEstabelecimento.fromMap(item));
          }
        }
      }
      return lista;
    } on AuthApiException catch (e) {
      if (e.semConexao || e.statusCode == 401) rethrow;
      final json = await _api.get('/auth/contextos');
      return AuthRepository.extrairEstabelecimentosDeContextos(
        json,
        empresaIdPreferencial: TokenStorage.instance.sessao?.empresaId,
      );
    }
  }
}
