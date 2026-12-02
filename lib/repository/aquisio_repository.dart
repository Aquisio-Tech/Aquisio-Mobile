import 'dart:io';

import '../data/auth_api_client.dart';
import '../data/token_storage.dart';
import '../model/categoria.dart';
import '../model/notificacao.dart';
import '../model/ordem_compra.dart';
import '../model/produto.dart';
import '../model/solicitacao.dart';
import '../data/catalogo_produtos_padrao.dart';
import '../data/opcao_estabelecimento.dart';
import 'auth_repository.dart';
import 'categoria_repository.dart';
import 'fila_sincronizacao_repository.dart';
import 'notificacao_repository.dart';
import 'ordem_compra_repository.dart';
import 'produto_repository.dart';
import 'solicitacao_repository.dart';

/// Ponto central de dados do aplicativo (comunicação com a API e banco local SQLite).
///
/// Em vez de as telas falarem direto com a rede ou com o banco, elas chamam
/// este repositório, que decide se busca na API, salva no SQLite para uso sem
/// internet ou coloca a operação na fila de envio (da mais antiga para a mais nova).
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

  /// Indica se o repositório está rodando em modo simulado offline para testes de widget.
  bool get modoTesteOffline => _modoTesteOffline;

  /// Verifica se a API está acessível (`/sanctum/csrf-cookie`) usando tempos limites curtos.
  ///
  /// Respostas lentas (tempo limite excedido) não marcam o aparelho como sem rede quando a API responde.
  Future<bool> verificarConexaoApi() async {
    if (_modoTesteOffline) return true;
    try {
      // Endpoint público do Sanctum usado apenas como teste rápido de conectividade.
      await _api.get(
        '/sanctum/csrf-cookie',
        connectionTimeoutOverride: const Duration(seconds: 3),
        timeoutOverride: const Duration(seconds: 6),
      );
      return true;
    } on AuthApiException catch (e) {
      // Servidor lento (tempo limite excedido) não significa falta de conexão: o aparelho alcança a API.
      if (e.porTimeout) return true;
      return !e.semConexao;
    } catch (_) {
      return false;
    }
  }

  /// Busca as categorias de produtos na API e atualiza o cache local no SQLite.
  Future<List<Categoria>> listarCategorias() {
    return _categoriaRepo.sincronizar(
      api: _api,
      usarBancoLocal: _usarBancoLocal,
      modoTesteOffline: _modoTesteOffline,
    );
  }

  /// Busca os produtos na API (com filtro opcional por texto ou categoria) e salva no SQLite.
  Future<List<Produto>> listarProdutos({String? busca, int? categoriaId}) {
    return _produtoRepo.sincronizar(
      api: _api,
      usarBancoLocal: _usarBancoLocal,
      modoTesteOffline: _modoTesteOffline,
      busca: busca,
      categoriaId: categoriaId,
    );
  }

  /// Sincroniza categorias e produtos em paralelo (`Future.wait`) e atualiza o cache local.
  Future<({List<Produto> produtos, List<Categoria> categorias})>
  sincronizarCatalogo() async {
    if (_modoTesteOffline) {
      return (
        produtos: CatalogoProdutosPadrao.produtosAtuais,
        categorias: CatalogoProdutosPadrao.categoriasAtuais,
      );
    }

    // Dispara categorias e produtos em paralelo para reduzir o tempo total da sincronização.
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

  /// Envia primeiro a fila offline (da mais antiga para a mais nova) e depois sincroniza as solicitações.
  Future<List<Solicitacao>> listarSolicitacoes() async {
    if (_usarBancoLocal && !_modoTesteOffline) {
      // Envia pendências locais na ordem em que foram feitas antes de baixar o estado atualizado do servidor.
      try {
        await sincronizarFilaPendente();
      } catch (_) {}
    }
    return _solicitacaoRepo.sincronizar(
      api: _api,
      usarBancoLocal: _usarBancoLocal,
      modoTesteOffline: _modoTesteOffline,
      departamentoId: TokenStorage.instance.sessao?.departamentoId,
    );
  }

  /// Envia uma nova solicitação para a API (ou salva no SQLite e na fila offline se estiver sem rede).
  Future<Solicitacao> criarSolicitacao(
    Solicitacao solicitacao, {
    int? usuarioSolicitanteId, bool offlineDireto = false,
  }) {
    return _solicitacaoRepo.criar(
      api: _api,
      usarBancoLocal: _usarBancoLocal,
      solicitacao: solicitacao,
      usuarioSolicitanteId: usuarioSolicitanteId, offlineDireto: offlineDireto,
    );
  }

  /// Atualiza uma solicitação já existente na API (ou grava na fila offline para envio posterior).
  Future<Solicitacao> atualizarSolicitacao(
    int idServidor,
    Map<String, dynamic> payload, {
    Solicitacao? rascunho,
    String? motivoCancelamento, bool offlineDireto = false,
  }) {
    return _solicitacaoRepo.atualizarRemotoOuEnfileirar(
      api: _api,
      usarBancoLocal: _usarBancoLocal,
      idServidor: idServidor,
      payload: payload,
      rascunho: rascunho,
      motivoCancelamento: motivoCancelamento, offlineDireto: offlineDireto,
    );
  }

  /// Autoriza uma solicitação já sincronizada (usado pelo gerente na Central de Autorizações).
  Future<Solicitacao> autorizarSolicitacao(
    Solicitacao solicitacao, {
    int? gerenteId,
  }) async {
    final idServidor = solicitacao.idServidor;
    // Apenas solicitações já enviadas ao servidor possuem `idServidor` para autorização remota.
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

  /// Cancela uma solicitação informando o motivo obrigatório (online ou na fila offline).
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

  /// Busca as ordens de compra na API e atualiza o cache local no SQLite.
  Future<List<OrdemCompra>> listarOrdensCompra() {
    return _ordemRepo.sincronizar(
      api: _api,
      usarBancoLocal: _usarBancoLocal,
      modoTesteOffline: _modoTesteOffline,
    );
  }

  /// Altera o status de uma ordem de compra (ex.: autorizar ou retirar autorização).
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

  /// Busca as notificações do usuário na API e salva no SQLite para leitura offline.
  Future<List<Notificacao>> listarNotificacoes() {
    return _notificacaoRepo.sincronizar(
      api: _api,
      usarBancoLocal: _usarBancoLocal,
      modoTesteOffline: _modoTesteOffline,
    );
  }

  /// Marca uma notificação como lida na API e no banco local.
  Future<void> marcarNotificacaoLida(int id) {
    return _notificacaoRepo.registrarLeitura(
      api: _api,
      usarBancoLocal: _usarBancoLocal,
      modoTesteOffline: _modoTesteOffline,
      id: id,
    );
  }

  /// Marca todas as notificações do usuário como lidas na API e no SQLite.
  Future<void> marcarTodasNotificacoesLidas() {
    return _notificacaoRepo.registrarLeituraDeTodas(
      api: _api,
      usarBancoLocal: _usarBancoLocal,
      modoTesteOffline: _modoTesteOffline,
    );
  }

  /// Conta quantas alterações feitas sem internet ainda aguardam envio na fila.
  Future<int> contarOperacoesPendentes() async {
    if (_modoTesteOffline || !_usarBancoLocal) return 0;
    return _filaRepo.contarPendentes();
  }

  /// Envia para a API, na ordem em que foram feitas (da mais antiga para a mais nova), as ações offline.
  Future<int> sincronizarFilaPendente() async {
    if (_modoTesteOffline || !_usarBancoLocal) return 0;
    return _filaRepo.sincronizarPendentes(
      api: _api,
      solicitacaoRepository: _solicitacaoRepo,
    );
  }

  /// Apaga todos os dados locais das tabelas do SQLite ao encerrar a sessão (logout).
  // Limpa tabelas dependentes (fila, solicitações, ordens de compra) antes dos catálogos base.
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

  /// Lista os estabelecimentos da empresa ativa para permitir a troca de unidade.
  Future<List<OpcaoEstabelecimento>> listarEstabelecimentos() async {
    if (_modoTesteOffline) {
      return const <OpcaoEstabelecimento>[];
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
      // Se a rota `/estabelecimentos` falhar por permissão ou ausência (exceto 401/rede), extrai de `/auth/contextos`.
      if (e.semConexao || e.statusCode == 401) rethrow;
      final json = await _api.get('/auth/contextos');
      return AuthRepository.extrairEstabelecimentosDeContextos(
        json,
        empresaIdPreferencial: TokenStorage.instance.sessao?.empresaId,
      );
    }
  }

  /// Carrega solicitações, notificações, ordens e catálogo salvos no SQLite.
  ///
  /// Permite que a tela inicial exiba dados salvos e rascunhos `aguardando_envio`
  /// imediatamente ao abrir o app, mesmo antes da resposta da API ou sem internet.
  Future<
    ({
      List<Solicitacao> solicitacoes,
      List<Notificacao> notificacoes,
      List<OrdemCompra> ordensCompra,
    })
  >
  carregarCacheLocal({required bool visualizaOrdensCompra}) async {
    if (_modoTesteOffline || !_usarBancoLocal) {
      return (
        solicitacoes: const <Solicitacao>[],
        notificacoes: const <Notificacao>[],
        ordensCompra: const <OrdemCompra>[],
      );
    }

    final categorias = await _categoriaRepo.listar(apenasAtivas: true);
    final produtos = await _produtoRepo.listar(apenasAtivos: false);
    final solicitacoes = await _solicitacaoRepo.listar();
    final notificacoes = await _notificacaoRepo.listar();
    final ordens = visualizaOrdensCompra
        ? await _ordemRepo.listar()
        : const <OrdemCompra>[];

    final idsRecentes = SolicitacaoRepository.extrairIdsRecentesDoDepartamento(
      solicitacoes,
      departamentoId: TokenStorage.instance.sessao?.departamentoId,
      limite: 5,
    );
    CatalogoProdutosPadrao.atualizarCache(
      produtos: produtos.isEmpty ? null : produtos,
      categorias: categorias.isEmpty ? null : categorias,
      idsRecentes: idsRecentes.isEmpty ? null : idsRecentes,
    );

    return (
      solicitacoes: solicitacoes,
      notificacoes: notificacoes,
      ordensCompra: ordens,
    );
  }
}
