import '../data/auth_api_client.dart';
import '../data/dao/solicitacao_dao.dart';
import '../model/fila_sincronizacao.dart';
import '../model/solicitacao.dart';
import '../model/solicitacao_item.dart';
import '../telas/produtos/tela_busca_produtos.dart';
import 'fila_sincronizacao_repository.dart';
import 'solicitacao_item_repository.dart';

/// Repository da tabela `solicitacao` (criação/edição online e offline, autorização e cancelamento).
class SolicitacaoRepository {
  final SolicitacaoDAO _dao = SolicitacaoDAO();
  final SolicitacaoItemRepository _itemRepository = SolicitacaoItemRepository();
  final FilaSincronizacaoRepository _filaRepository =
      FilaSincronizacaoRepository();

  /// Lista solicitações do SQLite (filtrando opcionalmente por status, número ou departamento).
  Future<List<Solicitacao>> listar({
    String? status,
    String? buscaNumero,
    int? departamentoId,
  }) async {
    final capas = await _dao.listar(
      status: status,
      buscaNumero: buscaNumero,
      departamentoId: departamentoId,
    );
    return _anexarItens(capas);
  }

  /// Lista solicitações abertas aguardando autorização do gerente (da mais antiga para a mais recente).
  Future<List<Solicitacao>> listarPendentesAutorizacao({
    int? departamentoId,
  }) async {
    final capas = await _dao.listarPendentesAutorizacao(
      departamentoId: departamentoId,
    );
    return _anexarItens(capas);
  }

  /// Lista solicitações que aguardam envio ou falharam na sincronização.
  Future<List<Solicitacao>> listarPendentesEnvio() async {
    final capas = await _dao.listarPendentesEnvio();
    return _anexarItens(capas);
  }

  /// Busca uma solicitação pelo `idLocal` com seus respectivos itens.
  Future<Solicitacao?> buscarPorIdLocal(int idLocal) async {
    final capa = await _dao.buscarPorIdLocal(idLocal);
    if (capa == null) return null;
    final itens = await _itemRepository.listarPorSolicitacao(idLocal);
    return _copiarComItens(capa, itens);
  }

  /// Salva ou atualiza uma solicitação e seus itens no SQLite.
  Future<Solicitacao> salvar(Solicitacao solicitacao) async {
    int? idLocal = solicitacao.idLocal;
    if (idLocal == null && solicitacao.idServidor != null) {
      final existente = await _dao.buscarPorIdServidor(solicitacao.idServidor!);
      idLocal = existente?.idLocal;
    }

    if (idLocal == null) {
      idLocal = await _dao.inserir(solicitacao);
    } else {
      final comId = _copiarComIdLocal(solicitacao, idLocal);
      final alterados = await _dao.atualizar(comId);
      if (alterados == 0) {
        idLocal = await _dao.inserir(comId);
      }
    }

    final itensSalvos = await _itemRepository.substituirPorSolicitacao(
      idLocal,
      solicitacao.itens,
    );
    return _copiarComItens(_copiarComIdLocal(solicitacao, idLocal), itensSalvos);
  }

  /// Atualiza o cache local de solicitações sincronizadas preservando rascunhos pendentes.
  Future<void> substituirSincronizadas(List<Solicitacao> servidor) async {
    final pendentes = await _dao.listarPendentesEnvio();
    final idsPendentes = {
      for (final s in pendentes)
        if (s.idServidor != null) s.idServidor!,
    };

    await _dao.removerSincronizadas();

    for (final item in servidor) {
      final idSrv = item.idServidor ?? item.numero;
      if (idSrv != null && idsPendentes.contains(idSrv)) {
        continue;
      }
      await salvar(
        Solicitacao(
          idServidor: idSrv,
          numero: item.numero,
          departamentoId: item.departamentoId,
          solicitanteNome: item.solicitanteNome,
          justificativa: item.justificativa,
          status: item.status,
          dataAbertura: item.dataAbertura,
          dataAutorizacao: item.dataAutorizacao,
          autorizadoPor: item.autorizadoPor,
          motivoCancelamento: item.motivoCancelamento,
          situacaoEnvio: 'sincronizado',
          itens: item.itens,
        ),
      );
    }
  }

  /// Sincroniza a lista de solicitações da API (`GET /api/solicitacoes?per_page=all`) com fallback no SQLite.
  Future<List<Solicitacao>> sincronizar({
    required AuthApiClient api,
    required bool usarBancoLocal,
    required bool modoTesteOffline,
  }) async {
    if (modoTesteOffline) return const [];

    try {
      final json = await api.get(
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

      if (idsRecentes.isNotEmpty) {
        CatalogoProdutosPadrao.atualizarCache(
          idsRecentes: idsRecentes.take(5).toList(),
        );
      }

      if (usarBancoLocal) {
        await substituirSincronizadas(solicitacoes);
        return await listar();
      }

      solicitacoes.sort((a, b) {
        final numA = a.numero ?? a.idServidor ?? 0;
        final numB = b.numero ?? b.idServidor ?? 0;
        return numB.compareTo(numA);
      });
      return solicitacoes;
    } on AuthApiException catch (e) {
      if (e.semConexao && usarBancoLocal) {
        return listar();
      }
      rethrow;
    }
  }

  /// Cria uma solicitação na API ou salva como `aguardando_envio` na fila FIFO quando offline.
  Future<Solicitacao> criar({
    required AuthApiClient api,
    required bool usarBancoLocal,
    required Solicitacao solicitacao,
    int? usuarioSolicitanteId,
  }) async {
    final payload = solicitacao.toApiMap(
      usuarioSolicitanteId: usuarioSolicitanteId,
    );

    try {
      final json = await api.post('/solicitacoes', body: payload);
      final data = extrairMapaSolicitacao(json);
      final mesclada = mesclarSolicitacaoConfirmada(
        confirmada: data != null ? Solicitacao.fromMap(data) : solicitacao,
        rascunho: solicitacao,
      );
      if (usarBancoLocal) {
        return await salvar(mesclada);
      }
      return mesclada;
    } on AuthApiException catch (e) {
      if (!e.semConexao || !usarBancoLocal) rethrow;

      final salvaLocal = await salvar(
        Solicitacao(
          idLocal: solicitacao.idLocal,
          departamentoId: solicitacao.departamentoId,
          solicitanteNome: solicitacao.solicitanteNome,
          justificativa: solicitacao.justificativa,
          status: solicitacao.status,
          dataAbertura: solicitacao.dataAbertura,
          situacaoEnvio: 'aguardando_envio',
          itens: solicitacao.itens,
        ),
      );
      await _filaRepository.enfileirar(
        FilaSincronizacao(
          operacao: 'criar',
          entidade: 'solicitacao',
          registroId: salvaLocal.idLocal!,
          dados: payload,
          criadoEm: DateTime.now(),
        ),
      );
      return salvaLocal;
    }
  }

  /// Atualiza uma solicitação na API (`PUT /api/solicitacoes/{id}`) ou enfileira offline.
  Future<Solicitacao> atualizarRemotoOuEnfileirar({
    required AuthApiClient api,
    required bool usarBancoLocal,
    required int idServidor,
    required Map<String, dynamic> payload,
    Solicitacao? rascunho,
    String? motivoCancelamento,
  }) async {
    try {
      final json = await api.put('/solicitacoes/$idServidor', body: payload);
      final data = extrairMapaSolicitacao(json);
      if (data != null || rascunho != null) {
        final mesclada = mesclarSolicitacaoConfirmada(
          confirmada: data != null ? Solicitacao.fromMap(data) : rascunho!,
          rascunho: rascunho,
          motivoCancelamento: motivoCancelamento,
        );
        if (usarBancoLocal) {
          return await salvar(mesclada);
        }
        return mesclada;
      }
      throw const AuthApiException(
        message: 'Resposta inválida ao atualizar solicitação.',
      );
    } on AuthApiException catch (e) {
      if (!e.semConexao || !usarBancoLocal || rascunho == null) rethrow;

      final rascunhoOffline = Solicitacao(
        idLocal: rascunho.idLocal,
        idServidor: rascunho.idServidor ?? idServidor,
        numero: rascunho.numero,
        departamentoId: rascunho.departamentoId,
        solicitanteNome: rascunho.solicitanteNome,
        justificativa: rascunho.justificativa,
        status: motivoCancelamento != null ? 'cancelado' : rascunho.status,
        dataAbertura: rascunho.dataAbertura,
        dataAutorizacao: rascunho.dataAutorizacao,
        autorizadoPor: rascunho.autorizadoPor,
        motivoCancelamento: motivoCancelamento ?? rascunho.motivoCancelamento,
        situacaoEnvio: 'aguardando_envio',
        itens: rascunho.itens,
      );
      final salvaLocal = await salvar(rascunhoOffline);
      await _filaRepository.enfileirar(
        FilaSincronizacao(
          operacao: motivoCancelamento != null ? 'cancelar' : 'atualizar',
          entidade: 'solicitacao',
          registroId: salvaLocal.idLocal ?? idServidor,
          dados: payload,
          criadoEm: DateTime.now(),
        ),
      );
      return salvaLocal;
    }
  }

  /// Cancela uma solicitação aberta (online ou local, cancelando também todos os seus itens).
  Future<Solicitacao> cancelar({
    required AuthApiClient api,
    required bool usarBancoLocal,
    required Solicitacao solicitacao,
    required String motivo,
  }) async {
    final idServidor = solicitacao.idServidor ?? solicitacao.numero;
    if (idServidor == null) {
      if (usarBancoLocal && solicitacao.idLocal != null) {
        await _itemRepository.cancelarTodosDaSolicitacao(solicitacao.idLocal!);
        final canceladaLocal = Solicitacao(
          idLocal: solicitacao.idLocal,
          departamentoId: solicitacao.departamentoId,
          solicitanteNome: solicitacao.solicitanteNome,
          justificativa: solicitacao.justificativa,
          status: 'cancelado',
          dataAbertura: solicitacao.dataAbertura,
          motivoCancelamento: motivo,
          situacaoEnvio: 'sincronizado',
          itens: _marcarItensCancelados(solicitacao.itens),
        );
        final salva = await salvar(canceladaLocal);
        await _filaRepository.removerPorEntidadeERegistro(
          'solicitacao',
          solicitacao.idLocal!,
        );
        return salva;
      }
      throw const AuthApiException(
        message: 'Solicitação sem identificador no servidor.',
      );
    }

    final confirmada = await atualizarRemotoOuEnfileirar(
      api: api,
      usarBancoLocal: usarBancoLocal,
      idServidor: idServidor,
      payload: {'status': 'cancelado', 'motivo_cancelamento': motivo},
      rascunho: solicitacao,
      motivoCancelamento: motivo,
    );

    final resultado = Solicitacao(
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
      situacaoEnvio: confirmada.situacaoEnvio,
      itens: _marcarItensCancelados(confirmada.itens),
    );
    if (usarBancoLocal && resultado.idLocal != null) {
      return salvar(resultado);
    }
    return resultado;
  }

  /// Marca a solicitação com erro quando recusada pelo servidor durante a sincronização.
  Future<void> marcarErroSincronizacao(int idLocal) =>
      _dao.marcarErroSincronizacao(idLocal);

  /// Limpa solicitações e itens locais.
  Future<void> limpar() async {
    await _itemRepository.limpar();
    await _dao.limpar();
  }

  static Map<String, dynamic>? extrairMapaSolicitacao(
    Map<String, dynamic> json,
  ) {
    final data = json['data'];
    if (data is Map<String, dynamic>) return data;
    final sol = json['solicitacao'];
    if (sol is Map<String, dynamic>) return sol;
    if (json['id'] != null ||
        json['numero'] != null ||
        json['status'] != null) {
      return json;
    }
    return null;
  }

  static Solicitacao mesclarSolicitacaoConfirmada({
    required Solicitacao confirmada,
    Solicitacao? rascunho,
    String? motivoCancelamento,
  }) {
    final produtosRascunho = {
      for (final item in rascunho?.itens ?? const <SolicitacaoItem>[])
        if (item.produto != null) item.produtoId: item.produto!,
    };

    final itensBase = confirmada.itens.isNotEmpty
        ? confirmada.itens
        : (rascunho?.itens ?? const <SolicitacaoItem>[]);

    final itensMesclados = [
      for (final item in itensBase)
        item.produto != null
            ? item
            : SolicitacaoItem(
                idLocal: item.idLocal,
                solicitacaoId: item.solicitacaoId,
                idServidor: item.idServidor,
                numeroItem: item.numeroItem,
                produtoId: item.produtoId,
                quantidade: item.quantidade,
                observacao: item.observacao,
                status: item.status,
                produto: produtosRascunho[item.produtoId],
              ),
    ];

    return Solicitacao(
      idLocal: rascunho?.idLocal ?? confirmada.idLocal,
      idServidor:
          confirmada.idServidor ?? confirmada.numero ?? rascunho?.idServidor,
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

  Future<List<Solicitacao>> _anexarItens(List<Solicitacao> capas) async {
    final resultado = <Solicitacao>[];
    for (final capa in capas) {
      final itens = capa.idLocal != null
          ? await _itemRepository.listarPorSolicitacao(capa.idLocal!)
          : const <SolicitacaoItem>[];
      resultado.add(_copiarComItens(capa, itens));
    }
    return resultado;
  }

  Solicitacao _copiarComIdLocal(Solicitacao s, int idLocal) {
    return Solicitacao(
      idLocal: idLocal,
      idServidor: s.idServidor,
      numero: s.numero,
      departamentoId: s.departamentoId,
      solicitanteNome: s.solicitanteNome,
      justificativa: s.justificativa,
      status: s.status,
      dataAbertura: s.dataAbertura,
      dataAutorizacao: s.dataAutorizacao,
      autorizadoPor: s.autorizadoPor,
      motivoCancelamento: s.motivoCancelamento,
      situacaoEnvio: s.situacaoEnvio,
      itens: s.itens,
    );
  }

  Solicitacao _copiarComItens(Solicitacao s, List<SolicitacaoItem> itens) {
    return Solicitacao(
      idLocal: s.idLocal,
      idServidor: s.idServidor,
      numero: s.numero,
      departamentoId: s.departamentoId,
      solicitanteNome: s.solicitanteNome,
      justificativa: s.justificativa,
      status: s.status,
      dataAbertura: s.dataAbertura,
      dataAutorizacao: s.dataAutorizacao,
      autorizadoPor: s.autorizadoPor,
      motivoCancelamento: s.motivoCancelamento,
      situacaoEnvio: s.situacaoEnvio,
      itens: itens,
    );
  }

  List<SolicitacaoItem> _marcarItensCancelados(List<SolicitacaoItem> itens) {
    return [
      for (final item in itens)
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
    ];
  }
}
