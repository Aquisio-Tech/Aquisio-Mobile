import 'dart:io';

import '../data/auth_api_client.dart';
import '../model/categoria.dart';
import '../model/notificacao.dart';
import '../model/ordem_compra.dart';
import '../model/produto.dart';
import '../model/solicitacao.dart';
import '../model/solicitacao_item.dart';
import '../telas/estabelecimento/tela_selecao_estabelecimento.dart';
import '../telas/produtos/tela_busca_produtos.dart';

/// Repositório central de dados operacionais do AQUISIO Mobile.
///
/// Conecta produtos, categorias, solicitações, ordens de compra, notificações
/// e estabelecimentos à API REST (`http://localhost:8090/api` por padrão ou
/// definida via `--dart-define=API_URL=...`).
class AquisioRepository {
  AquisioRepository({
    AuthApiClient? apiClient,
    bool? modoTesteOffline,
  }) : _api = apiClient ?? AuthApiClient(),
       _modoTesteOffline =
           modoTesteOffline ??
           (apiClient == null &&
               Platform.environment.containsKey('FLUTTER_TEST'));

  static AquisioRepository instance = AquisioRepository();

  final AuthApiClient _api;
  final bool _modoTesteOffline;

  /// Indica se o repositório opera em modo simulado exclusivo para testes de widget.
  bool get modoTesteOffline => _modoTesteOffline;

  /// Verifica se a API local/remota está acessível.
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

  /// Carrega a lista de categorias da API (`GET /api/categorias?per_page=all`)
  /// e atualiza o cache local de consulta.
  Future<List<Categoria>> listarCategorias() async {
    if (_modoTesteOffline) {
      return CatalogoProdutosPadrao.categoriasAtuais;
    }

    final json = await _api.get(
      '/categorias',
      queryParameters: const {'per_page': 'all'},
    );
    final rawList = json['data'];
    final categorias = <Categoria>[];
    if (rawList is List) {
      for (final item in rawList) {
        if (item is Map<String, dynamic>) {
          if (item['reservada'] == true || item['reservada'] == 1) {
            continue;
          }
          categorias.add(Categoria.fromMap(item));
        }
      }
    }

    CatalogoProdutosPadrao.atualizarCache(categorias: categorias);
    return categorias;
  }

  /// Carrega a lista de produtos da API (`GET /api/produtos?per_page=all`)
  /// e atualiza o cache local de consulta.
  Future<List<Produto>> listarProdutos({
    String? busca,
    int? categoriaId,
  }) async {
    if (_modoTesteOffline) {
      return CatalogoProdutosPadrao.produtosAtuais;
    }

    final query = <String, String>{
      'per_page': 'all',
      if (busca != null && busca.trim().isNotEmpty) 'search': busca.trim(),
      if (categoriaId != null) 'categoria_id': categoriaId.toString(),
    };

    final json = await _api.get('/produtos', queryParameters: query);
    final rawList = json['data'];
    final produtos = <Produto>[];
    if (rawList is List) {
      for (final item in rawList) {
        if (item is Map<String, dynamic>) {
          produtos.add(Produto.fromMap(item));
        }
      }
    }

    if ((busca == null || busca.trim().isEmpty) && categoriaId == null) {
      CatalogoProdutosPadrao.atualizarCache(produtos: produtos);
    }

    return produtos;
  }

  /// Sincroniza simultaneamente categorias e produtos da API para o catálogo local.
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

  /// Lista as solicitações de produtos do departamento (`GET /api/solicitacoes?per_page=all`).
  Future<List<Solicitacao>> listarSolicitacoes() async {
    if (_modoTesteOffline) {
      return const [];
    }

    final json = await _api.get(
      '/solicitacoes',
      queryParameters: const {'per_page': 'all'},
    );
    final rawList = json['data'];
    final solicitacoes = <Solicitacao>[];
    final idsRecentes = <int>[];

    if (rawList is List) {
      for (final item in rawList) {
        if (item is Map<String, dynamic>) {
          final sol = Solicitacao.fromMap(item);
          solicitacoes.add(sol);
          for (final solItem in sol.itens) {
            if (!idsRecentes.contains(solItem.produtoId)) {
              idsRecentes.add(solItem.produtoId);
            }
          }
        }
      }
    }

    solicitacoes.sort((a, b) {
      final numA = a.numero ?? a.idServidor ?? 0;
      final numB = b.numero ?? b.idServidor ?? 0;
      return numB.compareTo(numA);
    });

    if (idsRecentes.isNotEmpty) {
      CatalogoProdutosPadrao.atualizarCache(
        idsRecentes: idsRecentes.take(5).toList(),
      );
    }

    return solicitacoes;
  }

  /// Registra uma nova solicitação na API (`POST /api/solicitacoes`).
  Future<Solicitacao> criarSolicitacao(
    Solicitacao solicitacao, {
    int? usuarioSolicitanteId,
  }) async {
    final json = await _api.post(
      '/solicitacoes',
      body: solicitacao.toApiMap(usuarioSolicitanteId: usuarioSolicitanteId),
    );
    final data = json['data'];
    if (data is Map<String, dynamic>) {
      final criada = Solicitacao.fromMap(data);
      return _mesclarSolicitacaoConfirmada(
        confirmada: criada,
        rascunho: solicitacao,
      );
    }
    return solicitacao;
  }

  /// Atualiza uma solicitação existente na API (`PUT /api/solicitacoes/{id}`).
  Future<Solicitacao> atualizarSolicitacao(
    int idServidor,
    Map<String, dynamic> payload, {
    Solicitacao? rascunho,
    String? motivoCancelamento,
  }) async {
    final json = await _api.put(
      '/solicitacoes/$idServidor',
      body: payload,
    );
    final data = json['data'];
    if (data is Map<String, dynamic>) {
      final atualizada = Solicitacao.fromMap(data);
      return _mesclarSolicitacaoConfirmada(
        confirmada: atualizada,
        rascunho: rascunho,
        motivoCancelamento: motivoCancelamento,
      );
    }
    if (rascunho != null) return rascunho;
    throw const AuthApiException(
      message: 'Resposta inválida ao atualizar solicitação.',
    );
  }

  /// Autoriza uma solicitação aberta (`PUT /api/solicitacoes/{id}`).
  Future<Solicitacao> autorizarSolicitacao(
    Solicitacao solicitacao, {
    int? gerenteId,
  }) async {
    final idServidor = solicitacao.idServidor ?? solicitacao.numero;
    if (idServidor == null) {
      throw const AuthApiException(
        message: 'A solicitação precisa estar sincronizada para ser autorizada.',
      );
    }

    return atualizarSolicitacao(
      idServidor,
      {
        'status': 'autorizado',
        'gerente_responsavel_id': ?gerenteId,
        'data_autorizacao': DateTime.now().toIso8601String(),
      },
      rascunho: solicitacao,
    );
  }

  /// Cancela uma solicitação aberta (`PUT /api/solicitacoes/{id}`).
  Future<Solicitacao> cancelarSolicitacao(
    Solicitacao solicitacao, {
    required String motivo,
  }) async {
    final idServidor = solicitacao.idServidor ?? solicitacao.numero;
    if (idServidor == null) {
      throw const AuthApiException(
        message: 'Solicitação sem identificador no servidor.',
      );
    }

    final confirmada = await atualizarSolicitacao(
      idServidor,
      {'status': 'cancelado'},
      rascunho: solicitacao,
      motivoCancelamento: motivo,
    );

    return Solicitacao(
      idLocal: confirmada.idLocal,
      idServidor: confirmada.idServidor,
      numero: confirmada.numero,
      departamentoId: confirmada.departamentoId,
      solicitanteNome: confirmada.solicitanteNome,
      justificativa: confirmada.justificativa,
      status: 'cancelado',
      dataAbertura: confirmada.dataAbertura,
      dataAutorizacao: confirmada.dataAutorizacao,
      autorizadoPor: confirmada.autorizadoPor,
      motivoCancelamento: motivo,
      situacaoEnvio: 'sincronizado',
      itens: [
        for (final item in confirmada.itens)
          SolicitacaoItem(
            idLocal: item.idLocal,
            solicitacaoId: item.solicitacaoId,
            idServidor: item.idServidor,
            numeroItem: item.numeroItem,
            produtoId: item.produtoId,
            quantidade: item.quantidade,
            observacao: item.observacao,
            status: 'cancelado',
            produto: item.produto,
          ),
      ],
    );
  }

  /// Lista as ordens de compra da unidade (`GET /api/ordens-compra?per_page=all`).
  Future<List<OrdemCompra>> listarOrdensCompra() async {
    if (_modoTesteOffline) {
      return const [];
    }

    final json = await _api.get(
      '/ordens-compra',
      queryParameters: const {'per_page': 'all'},
    );
    final rawList = json['data'];
    final ordens = <OrdemCompra>[];
    if (rawList is List) {
      for (final item in rawList) {
        if (item is Map<String, dynamic>) {
          ordens.add(OrdemCompra.fromMap(item));
        }
      }
    }
    return ordens;
  }

  /// Autoriza ou retira a autorização de uma ordem de compra (`PUT /api/ordens-compra/{id}`).
  Future<OrdemCompra> atualizarStatusOrdemCompra(
    OrdemCompra ordem, {
    required String novoStatus,
    int? aprovadorId,
  }) async {
    final json = await _api.put(
      '/ordens-compra/${ordem.id}',
      body: {
        'status': novoStatus,
        'aprovador_id': ?aprovadorId,
        'data_autorizacao': novoStatus == 'autorizado'
            ? DateTime.now().toIso8601String()
            : null,
      },
    );
    final data = json['data'];
    if (data is Map<String, dynamic>) {
      return OrdemCompra.fromMap(data);
    }
    return OrdemCompra(
      id: ordem.id,
      numero: ordem.numero,
      fornecedorNome: ordem.fornecedorNome,
      compradorNome: ordem.compradorNome,
      dataEmissao: ordem.dataEmissao,
      valorTotal: ordem.valorTotal,
      status: novoStatus,
      dataAutorizacao:
          novoStatus == 'autorizado' ? DateTime.now() : null,
      itens: ordem.itens,
    );
  }

  /// Lista as notificações do usuário logado (`GET /api/notificacoes`).
  Future<List<Notificacao>> listarNotificacoes() async {
    if (_modoTesteOffline) {
      return const [];
    }

    final json = await _api.get('/notificacoes');
    final rawList = json['data'];
    final notificacoes = <Notificacao>[];
    if (rawList is List) {
      for (final item in rawList) {
        if (item is Map<String, dynamic>) {
          notificacoes.add(Notificacao.fromMap(item));
        }
      }
    }
    return notificacoes;
  }

  /// Marca uma notificação específica como lida (`POST /api/notificacoes/{id}/lida`).
  Future<void> marcarNotificacaoLida(int id) async {
    if (_modoTesteOffline) return;
    await _api.post('/notificacoes/$id/lida');
  }

  /// Marca todas as notificações do usuário como lidas (`POST /api/notificacoes/marcar-todas`).
  Future<void> marcarTodasNotificacoesLidas() async {
    if (_modoTesteOffline) return;
    await _api.post('/notificacoes/marcar-todas');
  }

  /// Lista os estabelecimentos da empresa ativa (`GET /api/estabelecimentos`).
  Future<List<OpcaoEstabelecimento>> listarEstabelecimentos() async {
    if (_modoTesteOffline) {
      return OpcaoEstabelecimento.padrao;
    }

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
  }

  Solicitacao _mesclarSolicitacaoConfirmada({
    required Solicitacao confirmada,
    Solicitacao? rascunho,
    String? motivoCancelamento,
  }) {
    final itensMesclados = confirmada.itens.isNotEmpty
        ? confirmada.itens
        : (rascunho?.itens ?? const <SolicitacaoItem>[]);

    return Solicitacao(
      idLocal: rascunho?.idLocal ?? confirmada.idLocal,
      idServidor: confirmada.idServidor ?? confirmada.numero,
      numero: confirmada.numero ?? rascunho?.numero,
      departamentoId: confirmada.departamentoId,
      solicitanteNome: confirmada.solicitanteNome.isNotEmpty
          ? confirmada.solicitanteNome
          : (rascunho?.solicitanteNome ?? ''),
      justificativa: confirmada.justificativa.isNotEmpty
          ? confirmada.justificativa
          : (rascunho?.justificativa ?? ''),
      status: confirmada.status,
      dataAbertura: confirmada.dataAbertura,
      dataAutorizacao: confirmada.dataAutorizacao,
      autorizadoPor: confirmada.autorizadoPor ?? rascunho?.autorizadoPor,
      motivoCancelamento:
          motivoCancelamento ??
          confirmada.motivoCancelamento ??
          rascunho?.motivoCancelamento,
      situacaoEnvio: 'sincronizado',
      itens: itensMesclados,
    );
  }
}
