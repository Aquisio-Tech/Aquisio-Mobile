import 'package:sqflite/sqflite.dart';

import '../data/app_database.dart';
import '../data/auth_api_client.dart';
import '../data/dao/produto_dao.dart';
import '../data/dao/solicitacao_dao.dart';
import '../model/fila_sincronizacao.dart';
import '../model/produto.dart';
import '../model/solicitacao.dart';
import '../model/solicitacao_item.dart';
import '../data/catalogo_produtos_padrao.dart';
import 'fila_sincronizacao_repository.dart';
import 'solicitacao_item_repository.dart';

/// Repositório da tabela `solicitacao` (criação e edição online e offline, autorização e cancelamento).
class SolicitacaoRepository {
  final SolicitacaoDAO _dao = SolicitacaoDAO();
  final ProdutoDAO _produtoDao = ProdutoDAO();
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
    final db = await AppDatabase.instance.database;
    await db.transaction((txn) async {
      final pendentesRows = await txn.query(
        'solicitacao',
        columns: ['id_servidor'],
        where: "situacao_envio != 'sincronizado' AND id_servidor IS NOT NULL",
      );
      final idsPendentes = {
        for (final row in pendentesRows)
          if (row['id_servidor'] is int) row['id_servidor'] as int,
      };

      await txn.delete(
        'solicitacao',
        where: "situacao_envio = 'sincronizado'",
      );

      final batchItens = txn.batch();
      for (final item in servidor) {
        final idSrv = item.idServidor;
        // Preserva edições locais ainda não enviadas antes de sobrescrever o cache.
        if (idSrv != null && idsPendentes.contains(idSrv)) {
          continue;
        }
        final solicitacao = Solicitacao(
          idServidor: idSrv,
          numero: item.numero,
          departamentoId: item.departamentoId,
          solicitanteId: item.solicitanteId,
          solicitanteNome: item.solicitanteNome,
          justificativa: item.justificativa,
          status: item.status,
          dataAbertura: item.dataAbertura,
          dataAutorizacao: item.dataAutorizacao,
          autorizadoPor: item.autorizadoPor,
          motivoCancelamento: item.motivoCancelamento,
          situacaoEnvio: 'sincronizado', // Marca dados principais vindos do servidor como sincronizados
          itens: item.itens,
        );
        final mapaCapa = Map<String, dynamic>.from(solicitacao.toMap())
          ..remove('id_local');
        final idLocal = await txn.insert(
          'solicitacao',
          mapaCapa,
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
        for (var i = 0; i < item.itens.length; i++) {
          final it = item.itens[i];
          final numeroItem = it.numeroItem > 0 ? it.numeroItem : i + 1; // Garante numeração sequencial dos itens
          final mapaItem = Map<String, dynamic>.from(
            SolicitacaoItem(
              solicitacaoId: idLocal,
              idServidor: it.idServidor,
              numeroItem: numeroItem,
              produtoId: it.produtoId,
              quantidade: it.quantidade,
              observacao: it.observacao,
              status: it.status,
              produto: it.produto,
            ).toMap(),
          )..remove('id_local');
          batchItens.insert('solicitacao_item', mapaItem); // Agenda inserção do item em lote no SQLite
        }
      }
      await batchItens.commit(noResult: true);
    });
  }

  /// Extrai até [limite] (padrão 5) IDs dos últimos produtos solicitados pelo [departamentoId].
  static List<int> extrairIdsRecentesDoDepartamento(
    List<Solicitacao> solicitacoes, {
    int? departamentoId,
    int limite = 5,
  }) {
    final doDepto = departamentoId == null
        ? List<Solicitacao>.from(solicitacoes)
        : solicitacoes
              .where((s) => s.departamentoId == departamentoId)
              .toList(); // Filtra solicitações pelo departamento selecionado

    doDepto.sort((a, b) {
      final porData = b.dataAbertura.compareTo(a.dataAbertura);
      if (porData != 0) return porData;
      final idA = a.numero ?? a.idServidor ?? a.idLocal ?? 0;
      final idB = b.numero ?? b.idServidor ?? b.idLocal ?? 0;
      return idB.compareTo(idA);
    }); // Ordena da solicitação mais recente para a mais antiga

    final ids = <int>[];
    for (final sol in doDepto) {
      if (sol.status == 'cancelado') continue;
      for (final item in sol.itens) {
        if (item.status == 'cancelado') continue;
        if (!ids.contains(item.produtoId)) { // Ignora cancelados e coleta IDs únicos até o limite
          ids.add(item.produtoId);
          if (ids.length >= limite) return ids;
        }
      }
    }
    return ids;
  }

  /// Sincroniza a lista de solicitações da API (`GET /api/solicitacoes?per_page=all`) usando o SQLite quando não há conexão.
  Future<List<Solicitacao>> sincronizar({
    required AuthApiClient api,
    required bool usarBancoLocal,
    required bool modoTesteOffline,
    int? departamentoId,
  }) async {
    if (modoTesteOffline) return const [];

    try {
      // 1. Baixa todas as solicitações visíveis para o perfil ou departamento na API.
      final json = await api.get(
        '/solicitacoes',
        queryParameters: const {'per_page': 'all'},
      );
      final rawList = json['data'];
      final solicitacoes = <Solicitacao>[];

      if (rawList is List) {
        for (final item in rawList) {
          if (item is Map<String, dynamic>) {
            solicitacoes.add(Solicitacao.fromMap(item));
          }
        }
      }

      // 2. Atualiza os 5 produtos pedidos recentemente pelo departamento.
      CatalogoProdutosPadrao.atualizarCache(
        idsRecentes: extrairIdsRecentesDoDepartamento(
          solicitacoes,
          departamentoId: departamentoId,
          limite: 5,
        ),
      );

      if (usarBancoLocal) {
        // 3. Atualiza o cache no SQLite preservando edições offline pendentes e lê de volta.
        await substituirSincronizadas(solicitacoes);
        final locais = await listar();
        CatalogoProdutosPadrao.atualizarCache(
          idsRecentes: extrairIdsRecentesDoDepartamento(
            locais,
            departamentoId: departamentoId,
            limite: 5,
          ),
        );
        return locais;
      }

      solicitacoes.sort((a, b) {
        final numA = a.numero ?? a.idServidor ?? 0;
        final numB = b.numero ?? b.idServidor ?? 0;
        return numB.compareTo(numA);
      });
      return solicitacoes;
    } on AuthApiException catch (e) {
      // Sem internet: devolve a cópia salva no SQLite (incluindo pendências locais).
      if (e.semConexao && usarBancoLocal) {
        final locais = await listar();
        CatalogoProdutosPadrao.atualizarCache(
          idsRecentes: extrairIdsRecentesDoDepartamento(
            locais,
            departamentoId: departamentoId,
            limite: 5,
          ),
        );
        return locais;
      }
      rethrow;
    }
  }

  /// Cria uma solicitação na API ou salva como `aguardando_envio` na fila de envio quando offline.
  Future<Solicitacao> criar({
    required AuthApiClient api,
    required bool usarBancoLocal,
    required Solicitacao solicitacao,
    int? usuarioSolicitanteId, bool offlineDireto = false,
  }) async {
    final payload = solicitacao.toApiMap( // Monta os dados enviados no formato esperado pelo servidor
      usuarioSolicitanteId: usuarioSolicitanteId,
    );

    try { if (offlineDireto && usarBancoLocal) throw const AuthApiException(message: 'Sem conexão com o servidor.', semConexao: true);
      final json = await api.post('/solicitacoes', body: payload); // Tenta envio imediato ao servidor
      final data = extrairMapaSolicitacao(json);
      final mesclada = mesclarSolicitacaoConfirmada(
        confirmada: data != null ? Solicitacao.fromMap(data) : solicitacao,
        rascunho: solicitacao,
        );
      if (usarBancoLocal) {
        final salva = await salvar(mesclada);
        // Remove eventual operação pendente na fila para evitar reenvio duplicado.
        final idLocal = salva.idLocal ?? solicitacao.idLocal;
        if (idLocal != null) {
          await _filaRepository.removerPorEntidadeERegistro(
            'solicitacao',
            idLocal,
          );
        }
        return salva;
      }
      return mesclada;
    } on AuthApiException catch (e) {
      if (!e.semConexao || !usarBancoLocal) rethrow;
      // Evita colisão de idLocal com solicitações já sincronizadas no SQLite.
      final idSeguro = await _resolverIdLocalParaCriacaoOffline(solicitacao.idLocal);
      final salvaLocal = await salvar(
        Solicitacao(
          idLocal: idSeguro,
          departamentoId: solicitacao.departamentoId,
          solicitanteId: solicitacao.solicitanteId,
          solicitanteNome: solicitacao.solicitanteNome,
          justificativa: solicitacao.justificativa,
          status: solicitacao.status,
          dataAbertura: solicitacao.dataAbertura,
          situacaoEnvio: 'aguardando_envio', // Marca rascunho como pendente para envio automático ao reconectar
          itens: solicitacao.itens,
        ),
      );
      // Atualiza a fila sem duplicar a criação ao editar o rascunho ainda offline.
      await _substituirCriacaoNaFila(
        salvaLocal.idLocal!,
        payload,
      );
      return salvaLocal;
    }
  }

  /// Atualiza uma solicitação na API (`PUT /api/solicitacoes/{id}`) ou enfileira offline.
  ///
  /// Quando está sem conexão (ou com envio direto offline ativado), salva o rascunho
  /// no banco local e registra a operação na fila para envio na reconexão.
  Future<Solicitacao> atualizarRemotoOuEnfileirar({
    required AuthApiClient api,
    required bool usarBancoLocal,
    required int idServidor,
    required Map<String, dynamic> payload,
    Solicitacao? rascunho,
    String? motivoCancelamento,
    bool offlineDireto = false,
  }) async {
    try {
      // Evita esperar o tempo limite da requisição quando a tela já detectou falta de rede.
      if (offlineDireto && usarBancoLocal && rascunho != null) {
        throw const AuthApiException(
          message: 'Sem conexão com o servidor.',
          semConexao: true,
        );
      }
      // Envia atualização ou cancelamento diretamente quando há conexão.
      final json = await api.put('/solicitacoes/$idServidor', body: payload);
      final data = extrairMapaSolicitacao(json);
      if (data != null || rascunho != null) {
        // Consolida os dados confirmados pelo servidor preservando informações locais do rascunho.
        final mesclada = mesclarSolicitacaoConfirmada(
          confirmada: data != null ? Solicitacao.fromMap(data) : rascunho!,
          rascunho: rascunho,
          motivoCancelamento: motivoCancelamento,
        );
        if (usarBancoLocal) {
          // Salva a versão confirmada e remove eventual pendência da fila de envio.
          final salva = await salvar(mesclada);
          final idLocal = salva.idLocal ?? rascunho?.idLocal;
          if (idLocal != null) {
            await _filaRepository.removerPorEntidadeERegistro(
              'solicitacao',
              idLocal,
            );
          }
          return salva;
        }
        return mesclada;
      }
      throw const AuthApiException(
        message: 'Resposta inválida ao atualizar solicitação.',
      );
    } on AuthApiException catch (e) {
      // Sem rede, salva o rascunho atualizado no SQLite e agenda `atualizar` ou `cancelar` na fila de envio.
      if (!e.semConexao || !usarBancoLocal || rascunho == null) rethrow;

      // Marca o rascunho como pendente e aplica o cancelamento local imediato quando aplicável.
      final rascunhoOffline = Solicitacao(
        idLocal: rascunho.idLocal,
        idServidor: rascunho.idServidor ?? idServidor,
        numero: rascunho.numero,
        departamentoId: rascunho.departamentoId,
        solicitanteId: rascunho.solicitanteId,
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
      // Registra a operação `cancelar` ou `atualizar` na fila para envio ao reconectar.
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

  /// Reutiliza `idLocal` apenas quando ele já pertence a um rascunho offline
  /// (`idServidor == null`), evitando sobrescrever registros já sincronizados.
  Future<int?> _resolverIdLocalParaCriacaoOffline(int? idLocal) async {
    if (idLocal == null) return null;
    final existente = await _dao.buscarPorIdLocal(idLocal);
    if (existente != null && existente.idServidor == null) {
      return idLocal;
    }
    return null;
  }

  /// Remove eventual `criar` anterior do mesmo `idLocal` e enfileira os dados atualizados.
  Future<void> _substituirCriacaoNaFila(
    int idLocal,
    Map<String, dynamic> payload,
  ) async {
    await _filaRepository.removerPorEntidadeERegistro('solicitacao', idLocal);
    await _filaRepository.enfileirar(
      FilaSincronizacao(
        operacao: 'criar',
        entidade: 'solicitacao',
        registroId: idLocal,
        dados: payload,
        criadoEm: DateTime.now(),
      ),
    );
  }

  /// Cancela uma solicitação aberta (online ou local, cancelando também todos os seus itens).
  Future<Solicitacao> cancelar({
    required AuthApiClient api,
    required bool usarBancoLocal,
    required Solicitacao solicitacao,
    required String motivo,
  }) async {
    final idServidor = solicitacao.idServidor;
    // Se a solicitação nunca chegou ao servidor (criada offline), cancela apenas no aparelho
    // e remove a operação `criar` da fila para que não seja enviada ao reconectar.
    if (idServidor == null) {
      if (usarBancoLocal && solicitacao.idLocal != null) {
        // Cancela todos os itens locais da solicitação antes de atualizar os dados principais.
        await _itemRepository.cancelarTodosDaSolicitacao(solicitacao.idLocal!);
        final canceladaLocal = Solicitacao(
          idLocal: solicitacao.idLocal,
          departamentoId: solicitacao.departamentoId,
          solicitanteId: solicitacao.solicitanteId,
          solicitanteNome: solicitacao.solicitanteNome,
          justificativa: solicitacao.justificativa,
          status: 'cancelado',
          dataAbertura: solicitacao.dataAbertura,
          motivoCancelamento: motivo,
          situacaoEnvio: 'sincronizado',
          itens: _marcarItensCancelados(solicitacao.itens),
        );
        final salva = await salvar(canceladaLocal);
        // Descarta criação pendente na fila pois o registro foi cancelado antes de subir.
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

    // Caso já exista no servidor, envia PUT /solicitacoes/{id} com status 'cancelado'
    // e o motivo obrigatório (ou coloca na fila de envio se estiver sem rede).
    final confirmada = await atualizarRemotoOuEnfileirar(
      api: api,
      usarBancoLocal: usarBancoLocal,
      idServidor: idServidor,
      payload: {'status': 'cancelado', 'motivo_cancelamento': motivo},
      rascunho: solicitacao,
      motivoCancelamento: motivo,
    );

    // Garante que o modelo retornado e salvo reflita status `cancelado` nos dados principais e nos itens.
    final resultado = Solicitacao(
      idLocal: confirmada.idLocal,
      idServidor: confirmada.idServidor,
      numero: confirmada.numero,
      departamentoId: confirmada.departamentoId,
      solicitanteId: confirmada.solicitanteId,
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
    // Salva o estado final cancelado (incluindo itens) no cache local.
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

  /// Extrai o objeto da solicitação de respostas variadas da API (`data`, `solicitacao` ou raiz).
  // Aceita diferentes formatos de resposta JSON entre os endpoints de criação e atualização.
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

  /// Mescla os dados confirmados pelo servidor com os produtos e justificativa do rascunho local.
  // Preserva `idLocal` e dados dos produtos já carregados quando o retorno da API vem resumido.
  static Solicitacao mesclarSolicitacaoConfirmada({
    required Solicitacao confirmada,
    Solicitacao? rascunho,
    String? motivoCancelamento,
  }) {
    // Indexa objetos `Produto` já resolvidos no rascunho para completar itens resumidos da API.
    final produtosRascunho = {
      for (final item in rascunho?.itens ?? const <SolicitacaoItem>[])
        if (item.produto != null) item.produtoId: item.produto!,
    };

    // Mantém os itens do rascunho caso o servidor não devolva a lista completa.
    final itensBase = confirmada.itens.isNotEmpty
        ? confirmada.itens
        : (rascunho?.itens ?? const <SolicitacaoItem>[]);

    // Reassocia o objeto `Produto` aos itens vindos apenas com `produtoId`.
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

    // Consolida os dados principais confirmados preservando `idLocal`, solicitante e motivo de cancelamento.
    return Solicitacao(
      idLocal: rascunho?.idLocal ?? confirmada.idLocal,
      idServidor: confirmada.idServidor ?? rascunho?.idServidor,
      numero: confirmada.numero ?? rascunho?.numero,
      departamentoId: confirmada.departamentoId,
      solicitanteId: confirmada.solicitanteId ?? rascunho?.solicitanteId,
      solicitanteNome: confirmada.solicitanteNome.isNotEmpty
          ? confirmada.solicitanteNome
          : (rascunho?.solicitanteNome ?? ''),
      justificativa: confirmada.justificativa.isNotEmpty
          ? confirmada.justificativa
          : (rascunho?.justificativa ?? ''),
      // Mantém status e datas do servidor, usando os dados locais para motivo e situação sincronizada quando faltarem.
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

  /// Preenche a lista de solicitações anexando seus itens e produtos do catálogo local.
  Future<List<Solicitacao>> _anexarItens(List<Solicitacao> capas) async {
    if (capas.isEmpty) return const [];
    // Carrega todo o catálogo local (incluindo inativos) em mapa por ID para evitar consultas repetidas.
    final produtos = await _produtoDao.pesquisar(apenasAtivos: false);
    final produtosPorId = <int, Produto>{for (final p in produtos) p.id: p};
    final resultado = <Solicitacao>[];
    // Para cada solicitação salva, busca seus itens no SQLite e monta a cópia completa.
    for (final capa in capas) {
      final itens = capa.idLocal != null
          ? await _itemRepository.listarPorSolicitacao(
              capa.idLocal!,
              produtosPorId: produtosPorId,
            )
          : const <SolicitacaoItem>[];
      resultado.add(_copiarComItens(capa, itens));
    }
    return resultado;
  }

  /// Clona a solicitação associando o `idLocal` gerado pelo SQLite na inserção.
  Solicitacao _copiarComIdLocal(Solicitacao s, int idLocal) {
    return Solicitacao(
      idLocal: idLocal,
      idServidor: s.idServidor,
      numero: s.numero,
      departamentoId: s.departamentoId,
      solicitanteId: s.solicitanteId,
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

  /// Clona a solicitação substituindo apenas a lista de itens completos.
  Solicitacao _copiarComItens(Solicitacao s, List<SolicitacaoItem> itens) {
    return Solicitacao(
      idLocal: s.idLocal,
      idServidor: s.idServidor,
      numero: s.numero,
      departamentoId: s.departamentoId,
      solicitanteId: s.solicitanteId,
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

  /// Cria cópias dos itens com `status = 'cancelado'` após cancelamento offline dos dados principais da solicitação.
  List<SolicitacaoItem> _marcarItensCancelados(List<SolicitacaoItem> itens) {
    // Propaga o status `cancelado` dos dados principais da solicitação para cada item mantendo produto e quantidades originais.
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
