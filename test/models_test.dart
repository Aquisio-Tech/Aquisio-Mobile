import 'dart:async';

import 'package:aquisio_mobile/data/auth_api_client.dart';
import 'package:aquisio_mobile/data/notificacao_sistema_service.dart';
import 'package:aquisio_mobile/model/categoria.dart';
import 'package:aquisio_mobile/model/fila_sincronizacao.dart';
import 'package:aquisio_mobile/model/notificacao.dart';
import 'package:aquisio_mobile/model/ordem_compra.dart';
import 'package:aquisio_mobile/model/produto.dart';
import 'package:aquisio_mobile/model/sessao.dart';
import 'package:aquisio_mobile/model/solicitacao.dart';
import 'package:aquisio_mobile/model/solicitacao_item.dart';
import 'package:aquisio_mobile/repository/aquisio_repository.dart';
import 'package:aquisio_mobile/repository/solicitacao_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Valida a conversão bidirecional entre o formato do SQLite e o payload da API.
  test('Categoria e Produto convertem para o formato do SQLite e da API', () {
    const categoria = Categoria(id: 3, nome: 'Escritório', status: true);
    expect(categoria.toMap()['status'], 1);
    expect(Categoria.fromMap(categoria.toMap()).status, isTrue);

    // Interpreta payload completo da API com categoria aninhada e unidade principal.
    final produtoApi = Produto.fromMap({
      'id': 15,
      'codigo': 'P-0015',
      'nome': 'Papel A4 75g',
      'categoria_id': 3,
      'status': true,
      'categoria': {'id': 3, 'nome': 'Escritório', 'status': true},
      'unidades': [
        {
          'principal': true,
          'unidade_medida': {'sigla': 'UN'},
        },
      ],
    });

    expect(produtoApi.unidadeSigla, 'UN');
    expect(produtoApi.categoria?.nome, 'Escritório');
    expect(Produto.fromMap(produtoApi.toMap()).unidadeSigla, 'UN');
  });

  // Verifica a persistência de permissões e contexto da sessão e a aprovação de OC restrita ao departamento Compras.
  test('Sessao preserva permissões e contexto no SQLite', () {
    final sessao = Sessao.fromMap({
      'usuario': {
        'id': 42,
        'nome': 'Ana Gestora',
        'email': 'ana@teste.aquisio',
        'perfil': 'gerente',
        'empresa_id': 1,
        'departamento_id': 5,
        'departamento': {'id': 5, 'nome': 'Compras', 'codigo': 'compras'},
      },
      'permissions': ['solicitacoes.authorize', 'ordens.authorize'],
      'estabelecimento_id': 2,
      'estabelecimento_nome': 'Filial Goiânia',
    });

    expect(sessao.podeAutorizarSolicitacoes, isTrue);
    expect(sessao.podeAutorizarOrdensCompra, isTrue);
    expect(sessao.visualizaTodasSolicitacoes, isTrue);

    // Confirma que a restauração a partir do SQLite preserva permissões e estabelecimento.
    final restaurada = Sessao.fromMap(sessao.toMap());
    expect(restaurada.permissoes, contains('ordens.authorize'));
    expect(restaurada.estabelecimentoNome, 'Filial Goiânia');

    // Gerente com código de departamento 'COM' pode autorizar solicitações e ordens de compra.
    final gerenteComprasApiReal = Sessao.fromMap({
      'usuario': {
        'id': 850,
        'nome': 'Mariana Souza',
        'email': 'mariana.gerente@aquisio.com',
        'perfil': 'gerente',
        'empresa_id': 1,
        'departamento_id': 3,
        'departamento': {'id': 3, 'nome': 'Compras', 'codigo': 'COM'},
      },
      'permissions': ['solicitacoes.authorize', 'ordens.authorize'],
    });
    expect(gerenteComprasApiReal.podeAutorizarSolicitacoes, isTrue);
    expect(gerenteComprasApiReal.podeAutorizarOrdensCompra, isTrue);
    expect(gerenteComprasApiReal.visualizaTodasSolicitacoes, isTrue);

    // Gerente de outro departamento (TI), mesmo recebendo a flag, não pode autorizar ordens de compra.
    final gerenteTi = Sessao.fromMap({
      'usuario': {
        'id': 851,
        'nome': 'Roberto TI',
        'email': 'roberto.ti@aquisio.com',
        'perfil': 'gerente',
        'empresa_id': 1,
        'departamento_id': 1,
        'departamento': {
          'id': 1,
          'nome': 'Tecnologia da Informação',
          'codigo': 'TI',
        },
      },
      'permissions': ['solicitacoes.authorize', 'ordens.authorize'],
    });
    expect(gerenteTi.podeAutorizarSolicitacoes, isTrue);
    expect(gerenteTi.podeAutorizarOrdensCompra, isFalse);
    expect(gerenteTi.visualizaTodasSolicitacoes, isTrue);
  });

  // Valida a criação de solicitação local pendente de sincronização e a leitura de JSON da API.
  test('Solicitacao e SolicitacaoItem funcionam offline e com JSON da API', () {
    final offline = Solicitacao(
      idLocal: 1,
      departamentoId: 4,
      solicitanteNome: 'Carlos Silva',
      justificativa: 'Reposição mensal do almoxarifado',
      dataAbertura: DateTime.utc(2026, 11, 2, 14, 30),
      itens: const [
        SolicitacaoItem(
          idLocal: 10,
          solicitacaoId: 1,
          numeroItem: 1,
          produtoId: 15,
          quantidade: 5,
        ),
      ],
    );

    expect(offline.pendenteSincronizacao, isTrue);
    expect(offline.validaParaSalvar, isTrue);
    expect(offline.toApiMap()['departamento_solicitante_id'], 4);

    // Resposta da API com quantidade em string decimal e gerente responsável.
    final vindaDaApi = Solicitacao.fromMap({
      'id': 108,
      'numero': 24,
      'departamento_solicitante_id': 4,
      'solicitante_nome': 'Carlos Silva',
      'justificativa': 'Compra de toners',
      'status': 'autorizado',
      'criado_em': '2026-11-01T10:00:00.000000Z',
      'gerente_responsavel': {'id': 2, 'nome': 'Marcos Gerente'},
      'itens': [
        {
          'id': 501,
          'produto_id': 15,
          'produto_codigo': 'P-0015',
          'produto_nome': 'Toner Preto',
          'unidade_sigla': 'UN',
          'quantidade': '3.500000',
        },
      ],
    });

    expect(vindaDaApi.idServidor, 108);
    expect(vindaDaApi.situacaoEnvio, 'sincronizado');
    expect(vindaDaApi.autorizadoPor, 'Marcos Gerente');
    expect(vindaDaApi.itens.single.quantidade, 3.5);
  });

  // Valida cálculo de subtotal e regra de retirada de autorização em OrdemCompra, além de Notificacao e FilaSincronizacao.
  test('OrdemCompra, Notificacao e FilaSincronizacao preservam dados e subtotais', () {
    final ordem = OrdemCompra.fromMap({
      'id': 88,
      'numero': 12,
      'valor_total': '1500.00',
      'status': 'aberto',
      'data_emissao': '2026-11-02T09:00:00Z',
      'fornecedor': {'nome_fantasia': 'Papelaria Central'},
      'comprador_responsavel': {'nome': 'Júlia Compradora'},
      'condicao_pagamento': {'descricao': '28 dias boleto'},
      'itens': [
        {
          'id': 300,
          'produto_id': 15,
          'quantidade': '10.000000',
          'preco_unitario': '150.0000',
        },
      ],
    });

    expect(ordem.fornecedorNome, 'Papelaria Central');
    expect(ordem.itens.single.subtotal, 1500.0);
    expect(ordem.itens.single.condicaoPagamento, '28 dias boleto');
    expect(ordem.podeAutorizar, isTrue);

    // OC autorizada sem nenhum item atendido ou lançado em nota ainda permite retirar autorização.
    final ordemAutorizadaSemLancamento = OrdemCompra.fromMap({
      'id': 89,
      'numero': 13,
      'valor_total': '500.00',
      'status': 'autorizado',
      'data_emissao': '2026-11-02T09:00:00Z',
      'itens': [
        {
          'id': 301,
          'produto_id': 15,
          'quantidade': '5',
          'preco_unitario': '100.00',
          'status': 'pendente',
        },
      ],
    });
    expect(ordemAutorizadaSemLancamento.podeRetirarAutorizacao, isTrue);

    // OC autorizada com item já atendido (lançado em nota) bloqueia a retirada de autorização.
    final ordemJaLancadaEmNota = OrdemCompra.fromMap({
      'id': 90,
      'numero': 14,
      'valor_total': '500.00',
      'status': 'autorizado',
      'data_emissao': '2026-11-02T09:00:00Z',
      'itens': [
        {
          'id': 302,
          'produto_id': 15,
          'quantidade': '5',
          'preco_unitario': '100.00',
          'status': 'atendido',
        },
      ],
    });
    expect(ordemJaLancadaEmNota.podeRetirarAutorizacao, isFalse);

    // Extrai o número do documento (#24) a partir do título da notificação.
    final notif = Notificacao.fromMap({
      'id': '77',
      'categoria': 'solicitacao',
      'title': 'Solicitação #24 autorizada',
      'body': 'Encaminhada ao setor de compras.',
      'read': false,
      'criado_em': '2026-11-02T15:00:00Z',
    });
    expect(notif.numeroDocumentoNoTexto, 24);
    expect(Notificacao.fromMap(notif.toMap()).referenciaTipo, 'solicitacao');

    // Serialização dos metadados JSON de um item da fila de sincronização.
    final fila = FilaSincronizacao(
      id: 1,
      operacao: 'criar',
      entidade: 'solicitacao',
      registroId: 5,
      dados: const {'justificativa': 'Teste offline'},
      criadoEm: DateTime.utc(2026, 11, 2, 18),
    );
    expect(FilaSincronizacao.fromMap(fila.toMap()).dados['justificativa'], 'Teste offline');
  });

  // Garante resiliência do parser a variações reais de payload (vírgula decimal, status numérico, produto aninhado).
  test('Solicitacao.fromMap aceita variacoes de payload da API sem quebrar', () {
    final solicitacao = Solicitacao.fromMap({
      'id': 88,
      'numero': 88,
      'departamento_solicitante': {'id': 7, 'nome': 'Compras'},
      'justificativa': 'Compra emergencial',
      'created_at': '2026-11-12T14:30:00Z',
      'itens': [
        {
          'id': 301,
          'quantidade': '2,5',
          'status': 1,
          'produto': {
            'id': 9,
            'codigo': 'P-0009',
            'nome': 'Monitor 24"',
            'categoria_nome': 'TI',
          },
        },
      ],
    });

    expect(solicitacao.idServidor, 88);
    expect(solicitacao.departamentoId, 7);
    expect(solicitacao.situacaoEnvio, 'sincronizado');
    expect(solicitacao.itens, hasLength(1));
    expect(solicitacao.itens.first.produtoId, 9);
    expect(solicitacao.itens.first.quantidade, 2.5);
    expect(solicitacao.itens.first.status, 'aberto');
    expect(solicitacao.itens.first.produto?.categoria?.id, 0);
  });

  // Simula timeout no transporte HTTP para validar a conversão em AuthApiException(semConexao: true).
  test('AuthApiClient diferencia timeout de falha de conexao', () async {
    final client = AuthApiClient(
      candidateBaseUrls: const ['http://127.0.0.1:8090/api'],
      transport: (_, _, _, _) async {
        throw TimeoutException('Tempo limite');
      },
    );

    await expectLater(
      () => client.get('/estabelecimentos'),
      throwsA(
        isA<AuthApiException>()
            .having((e) => e.semConexao, 'semConexao', isTrue)
            .having(
              (e) => e.message,
              'message',
              contains('demorou para responder'),
            ),
      ),
    );
  });

  // Valida o fallback para /auth/contextos quando /estabelecimentos retorna 500 e o disparo de sessão expirada em 401.
  test('AquisioRepository.listarEstabelecimentos usa /auth/contextos no erro 500 e propaga 401', () async {
    final chamadas = <String>[];
    var statusEstab = 500;
    final client = AuthApiClient(
      candidateBaseUrls: const ['http://127.0.0.1:8090/api'],
      transport: (method, uri, headers, body) async {
        chamadas.add('$method ${uri.path}');
        if (uri.path.endsWith('/estabelecimentos')) {
          return ApiResponse(
            statusCode: statusEstab,
            body: {
              'message': statusEstab == 500
                  ? 'Column status is ambiguous'
                  : 'Unauthenticated.',
            },
          );
        }
        return const ApiResponse(
          statusCode: 200,
          body: {
            'data': [
              {
                'id': 1,
                'estabelecimentos': [
                  {
                    'id': 2,
                    'codigo': 'FILIAL-01',
                    'nome': 'Filial Sul',
                    'cnpj': '12345678000199',
                    'cidade': 'Curitiba',
                    'uf': 'PR',
                  },
                ],
              },
            ],
            'contexto': {'empresa_id': 1, 'estabelecimento_id': 2},
          },
        );
      },
    );

    // Cenário 1: /estabelecimentos falha com 500 e o repositório recorre a /auth/contextos.
    final repo = AquisioRepository(
      apiClient: client,
      modoTesteOffline: false,
    );
    final estabs = await repo.listarEstabelecimentos();

    expect(chamadas, ['GET /api/estabelecimentos', 'GET /api/auth/contextos']);
    expect(estabs, hasLength(1));
    expect(estabs.first.id, 2);
    expect(estabs.first.codigo, 'FILIAL-01');
    expect(estabs.first.nome, 'Filial Sul');

    // Cenário 2: erro 401 aciona o callback global aoExpirarSessao sem tentar fallback.
    chamadas.clear();
    statusEstab = 401;
    String? mensagemExpirada;
    AuthApiClient.aoExpirarSessao = (msg) => mensagemExpirada = msg;
    addTearDown(() => AuthApiClient.aoExpirarSessao = null);

    await expectLater(
      repo.listarEstabelecimentos,
      throwsA(
        isA<AuthApiException>()
            .having((e) => e.statusCode, 'statusCode', 401)
            .having(
              (e) => e.message,
              'message',
              'Sua sessão expirou. Faça login novamente.',
            ),
      ),
    );
    expect(mensagemExpirada, 'Sua sessão expirou. Faça login novamente.');
    expect(chamadas, ['GET /api/estabelecimentos']);
  });

  // Valida notificações locais: mudança de status, controle por frequência, resumo periódico do gerente e isolamento de OCs.
  test('NotificacaoSistemaService dispara avisos de mudanca de status e resumo periodico do gerente conforme frequencia', () async {
    final servico = NotificacaoSistemaService.instance;
    servico.resetarParaTestes();

    final solAberta = Solicitacao(
      idLocal: 1,
      idServidor: 142,
      numero: 142,
      departamentoId: 10,
      solicitanteNome: 'Fernando',
      justificativa: 'Insumos',
      status: 'aberto',
      situacaoEnvio: 'sincronizado',
      dataAbertura: DateTime.utc(2026, 11, 10),
    );
    final ocAberta = OrdemCompra(
      id: 1,
      numero: 501,
      fornecedorNome: 'Fornecedor A',
      compradorNome: 'Carlos',
      dataEmissao: DateTime.utc(2026, 11, 10),
      valorTotal: 1500,
      status: 'aberto',
    );

    // Registra o snapshot inicial para detectar mudanças futuras de status.
    servico.registrarEstadoBase(
      solicitacoes: [solAberta],
      ordensCompra: [ocAberta],
      notificacoes: const [],
    );

    final solAutorizada = Solicitacao(
      idLocal: 1,
      idServidor: 142,
      numero: 142,
      departamentoId: 10,
      solicitanteNome: 'Fernando',
      justificativa: 'Insumos',
      status: 'autorizado',
      dataAbertura: DateTime.utc(2026, 11, 10),
    );

    // 1. Dispara imediatamente quando uma Solicitação muda de status
    final qtdDisparos = await servico.processarAtualizacoesDeStatus(
      solicitacoes: [solAutorizada],
      ordensCompra: [ocAberta],
      notificacoes: const [],
      agora: DateTime.utc(2026, 11, 18, 9, 0),
    );
    expect(qtdDisparos, 1);
    expect(
      servico.historicoDisparos.first.titulo,
      'Solicitação SOL20260142 atualizada',
    );

    // 2. Com frequência personalizada para "1 vez ao dia", bloqueia novo disparo antes de 24h
    await servico.definirFrequenciaStatus(
      FrequenciaNotificacaoStatus.umaVezAoDia,
    );
    final ocAutorizada = OrdemCompra(
      id: 1,
      numero: 501,
      fornecedorNome: 'Fornecedor A',
      compradorNome: 'Carlos',
      dataEmissao: DateTime.utc(2026, 11, 10),
      valorTotal: 1500,
      status: 'autorizado',
    );
    final disparoBloqueado = await servico.processarAtualizacoesDeStatus(
      solicitacoes: [solAutorizada],
      ordensCompra: [ocAutorizada],
      notificacoes: const [],
      agora: DateTime.utc(2026, 11, 18, 12, 0),
    );
    expect(disparoBloqueado, 0);

    // 3. Resumo periódico para o Gerente de Compras informando solicitações e ordens pendentes
    const gerenteCompras = Sessao(
      usuarioId: 2,
      nome: 'Mariana Souza',
      email: 'mariana.gerente@aquisio.com',
      perfil: 'gerente',
      permissoes: ['solicitacoes.authorize', 'ordens.authorize'],
      departamentoCodigo: 'COM',
      departamentoNome: 'Compras',
    );
    await servico.definirFrequenciaResumoGerente(
      FrequenciaResumoGerente.duasVezesAoDia,
    );
    final enviouResumo = await servico.verificarResumoAutorizacoesGerente(
      sessao: gerenteCompras,
      solicitacoes: [solAberta],
      ordensCompra: [ocAberta],
      agora: DateTime.utc(2026, 11, 18, 9, 0),
    );
    expect(enviouResumo, isTrue);
    expect(
      servico.historicoDisparos.map((d) => d.mensagem),
      containsAll([
        contains('1 solicitação(ões) em aberto aguardam sua autorização'),
        contains('1 ordem(ns) de compra em aberto aguardam sua autorização'),
      ]),
    );

    // Não repete antes de 12h (2x ao dia), mas permite após 12h
    final bloqueouAntes12h = await servico.verificarResumoAutorizacoesGerente(
      sessao: gerenteCompras,
      solicitacoes: [solAberta],
      ordensCompra: [ocAberta],
      agora: DateTime.utc(2026, 11, 18, 15, 0),
    );
    expect(bloqueouAntes12h, isFalse);

    final liberouApos12h = await servico.verificarResumoAutorizacoesGerente(
      sessao: gerenteCompras,
      solicitacoes: [solAberta],
      ordensCompra: [ocAberta],
      agora: DateTime.utc(2026, 11, 18, 21, 5),
    );
    expect(liberouApos12h, isTrue);

    // 4. Usuário comum e gerente fora de compras NÃO recebem alertas de Ordem de Compra
    const usuarioComum = Sessao(
      usuarioId: 5,
      nome: 'Fernando Dias',
      email: 'fernando.operacoes@aquisio.com',
      perfil: 'usuario',
      departamentoCodigo: 'OPE',
      departamentoNome: 'Operações',
    );
    const gerenteTi = Sessao(
      usuarioId: 3,
      nome: 'Roberto Mendes',
      email: 'roberto.ti@aquisio.com',
      perfil: 'gerente',
      permissoes: ['solicitacoes.authorize'],
      departamentoCodigo: 'TI',
      departamentoNome: 'Tecnologia da Informação',
    );
    // Segregação por perfil: apenas o setor de Compras visualiza/autoriza Ordens de Compra.
    expect(usuarioComum.visualizaOrdensCompra, isFalse);
    expect(gerenteTi.visualizaOrdensCompra, isFalse);
    expect(gerenteTi.podeAutorizarOrdensCompra, isFalse);

    await servico.definirFrequenciaStatus(FrequenciaNotificacaoStatus.imediata);
    final ocEnviada = OrdemCompra(
      id: 1,
      numero: 501,
      fornecedorNome: 'Fornecedor A',
      compradorNome: 'Carlos',
      dataEmissao: DateTime.utc(2026, 11, 10),
      valorTotal: 1500,
      status: 'enviado',
    );
    final disparosUsuarioComum = await servico.processarAtualizacoesDeStatus(
      sessao: usuarioComum,
      solicitacoes: [solAutorizada],
      ordensCompra: [ocEnviada],
      notificacoes: const [],
      agora: DateTime.utc(2026, 11, 19, 10, 0),
    );
    expect(disparosUsuarioComum, 0);

    // Garante que o parser identifica referência 'ordem_compra' e número 2 em 'OC-2026-002'.
    final notifOc = Notificacao.fromMap({
      'id': '91',
      'categoria': 'ordem',
      'title': 'Ordem de Compra OC-2026-002 autorizada',
      'body': 'Liberada para o comprador.',
      'read': false,
      'criado_em': '2026-11-19T10:00:00Z',
    });
    expect(notifOc.referenciaTipo, 'ordem_compra');
    expect(notifOc.numeroDocumentoNoTexto, 2);
  });

  // Garante que a lista de produtos recentes do departamento respeita o limite (5),
  // filtra por departamento e ignora solicitações ou itens cancelados.
  test(
    'SolicitacaoRepository extrai no maximo os 5 produtos mais recentes do departamento',
    () {
      // Helper local para montar solicitações de teste com data, departamento e status configuráveis.
      Solicitacao montarSol(
        int numero,
        int departamentoId,
        DateTime data,
        List<int> produtoIds, {
        String status = 'aberto',
        String itemStatus = 'aberto',
      }) {
        return Solicitacao(
          idLocal: numero,
          idServidor: numero,
          numero: numero,
          departamentoId: departamentoId,
          solicitanteNome: 'Tester',
          justificativa: 'Reposição',
          status: status,
          dataAbertura: data,
          // Gera os itens da solicitação em ordem sequencial a partir da lista de produtoIds.
          itens: [
            for (var i = 0; i < produtoIds.length; i++)
              SolicitacaoItem(
                solicitacaoId: numero,
                numeroItem: i + 1,
                produtoId: produtoIds[i],
                quantidade: 1,
                status: itemStatus,
              ),
          ],
        );
      }

      final solicitacoes = [
        // Outro departamento mais recente não deve entrar no limite
        montarSol(90, 20, DateTime.utc(2026, 11, 25), [999, 998]),
        // Solicitação cancelada do mesmo departamento deve ser ignorada
        montarSol(
          89,
          10,
          DateTime.utc(2026, 11, 24),
          [888],
          status: 'cancelado',
        ),
        // Item cancelado dentro de solicitação ativa também deve ser ignorado
        montarSol(
          88,
          10,
          DateTime.utc(2026, 11, 23),
          [777],
          itemStatus: 'cancelado',
        ),
        // Solicitações ativas do departamento 10 (7 produtos distintos, com repetição de 105)
        montarSol(81, 10, DateTime.utc(2026, 11, 10), [101, 102]),
        montarSol(85, 10, DateTime.utc(2026, 11, 22), [107, 105]),
        montarSol(83, 10, DateTime.utc(2026, 11, 18), [104, 105, 103]),
        montarSol(82, 10, DateTime.utc(2026, 11, 12), [106]),
      ];

      final recentes = SolicitacaoRepository.extrairIdsRecentesDoDepartamento(
        solicitacoes,
        departamentoId: 10,
        limite: 5,
      );

      expect(recentes, [107, 105, 104, 103, 106]);
    },
  );

  // Valida o direcionamento de notificações locais e a filtragem na central por perfil e destinatário.
  test(
    'NotificacaoSistemaService envia alertas de solicitacao apenas ao solicitante e de ordem apenas ao comprador responsavel',
    () async {
      final servico = NotificacaoSistemaService.instance;
      servico.resetarParaTestes();

      const solicitante = Sessao(
        usuarioId: 10,
        nome: 'Ana Solicitante',
        email: 'ana@aquisio.com',
        perfil: 'usuario',
        departamentoId: 4,
      );
      const outroUsuario = Sessao(
        usuarioId: 11,
        nome: 'Bruno Colega',
        email: 'bruno@aquisio.com',
        perfil: 'usuario',
        departamentoId: 4,
      );
      const compradorResp = Sessao(
        usuarioId: 20,
        nome: 'Carlos Comprador',
        email: 'carlos@aquisio.com',
        perfil: 'comprador',
        permissoes: ['ordens.view'],
      );
      // Controle negativo para comprovar isolamento por comprador responsável.
      const outroComprador = Sessao(
        usuarioId: 21,
        nome: 'Daniela Compradora',
        email: 'daniela@aquisio.com',
        perfil: 'comprador',
        permissoes: ['ordens.view'],
      );

      final solInicial = Solicitacao.fromMap({
        'id': 300,
        'numero': 300,
        'departamento_id': 4,
        'usuario_solicitante': {'id': 10, 'nome': 'Ana Solicitante'},
        'justificativa': 'Material',
        'status': 'aberto',
        'data_abertura': '2026-11-20T10:00:00Z',
      });
      final ocInicial = OrdemCompra.fromMap({
        'id': 700,
        'numero': 700,
        'fornecedor': {'nome_fantasia': 'Fornecedor X'},
        'comprador_responsavel': {'id': 20, 'nome': 'Carlos Comprador'},
        'data_emissao': '2026-11-20T10:00:00Z',
        'valor_total': 900.0,
        'status': 'aberto',
      });

      final solAutorizada = Solicitacao.fromMap({
        'id': 300,
        'numero': 300,
        'departamento_id': 4,
        'usuario_solicitante': {'id': 10, 'nome': 'Ana Solicitante'},
        'justificativa': 'Material',
        'status': 'autorizado',
        'data_abertura': '2026-11-20T10:00:00Z',
      });
      final ocAutorizada = OrdemCompra.fromMap({
        'id': 700,
        'numero': 700,
        'fornecedor': {'nome_fantasia': 'Fornecedor X'},
        'comprador_responsavel': {'id': 20, 'nome': 'Carlos Comprador'},
        'data_emissao': '2026-11-20T10:00:00Z',
        'valor_total': 900.0,
        'status': 'autorizado',
      });

      // Outro usuário do departamento e outro comprador NÃO recebem os disparos
      servico.registrarEstadoBase(
        solicitacoes: [solInicial],
        ordensCompra: [ocInicial],
        notificacoes: const [],
      );
      expect(
        await servico.processarAtualizacoesDeStatus(
          sessao: outroUsuario,
          solicitacoes: [solAutorizada],
          ordensCompra: [ocAutorizada],
          notificacoes: const [],
        ),
        0,
      );

      servico.resetarParaTestes();
      servico.registrarEstadoBase(
        solicitacoes: [solInicial],
        ordensCompra: [ocInicial],
        notificacoes: const [],
      );
      expect(
        await servico.processarAtualizacoesDeStatus(
          sessao: outroComprador,
          solicitacoes: [solAutorizada],
          ordensCompra: [ocAutorizada],
          notificacoes: const [],
        ),
        0,
      );

      // Solicitante recebe apenas a atualização da sua solicitação
      servico.resetarParaTestes();
      servico.registrarEstadoBase(
        solicitacoes: [solInicial],
        ordensCompra: [ocInicial],
        notificacoes: const [],
      );
      expect(
        await servico.processarAtualizacoesDeStatus(
          sessao: solicitante,
          solicitacoes: [solAutorizada],
          ordensCompra: [ocAutorizada],
          notificacoes: const [],
        ),
        1,
      );
      expect(
        servico.historicoDisparos.first.titulo,
        'Solicitação SOL20260300 atualizada',
      );

      // Comprador responsável recebe apenas a atualização da sua ordem de compra
      servico.resetarParaTestes();
      servico.registrarEstadoBase(
        solicitacoes: [solInicial],
        ordensCompra: [ocInicial],
        notificacoes: const [],
      );
      expect(
        await servico.processarAtualizacoesDeStatus(
          sessao: compradorResp,
          solicitacoes: [solAutorizada],
          ordensCompra: [ocAutorizada],
          notificacoes: const [],
        ),
        1,
      );
      expect(
        servico.historicoDisparos.first.titulo,
        'Ordem de Compra OC20260700 atualizada',
      );

      // Central de notificações: o endpoint /notificacoes já entrega só os avisos
      // do usuário logado (inclusive filas de gerente/comprador), então só se
      // oculta aviso endereçado a outro usuário ou de ordem para quem não vê ordens.
      final notifSolDoServidor = Notificacao.fromMap({
        'id': 1,
        'categoria': 'solicitacao',
        'title': 'Solicitação #300 aguardando autorização',
        'body': 'Abriu a solicitação #300.',
      });
      final notifOcDoComprador = Notificacao.fromMap({
        'id': 2,
        'categoria': 'ordem',
        'title': 'Ordem de compra #700 autorizada',
        'body': 'Liberada.',
        'destinatario_id': 20,
      });

      // Filtro de destinatário: solicitante vê a solicitação, comprador vê sua OC e terceiros não veem OC alheia.
      expect(
        NotificacaoSistemaService.notificacaoDestinadaAoUsuario(
          notifSolDoServidor,
          sessao: solicitante,
        ),
        isTrue,
      );
      expect(
        NotificacaoSistemaService.notificacaoDestinadaAoUsuario(
          notifOcDoComprador,
          sessao: compradorResp,
        ),
        isTrue,
      );
      expect(
        NotificacaoSistemaService.notificacaoDestinadaAoUsuario(
          notifOcDoComprador,
          sessao: outroComprador,
        ),
        isFalse,
      );
      // Solicitante comum não visualiza notificações da categoria 'ordem'.
      expect(
        NotificacaoSistemaService.notificacaoDestinadaAoUsuario(
          notifOcDoComprador,
          sessao: solicitante,
        ),
        isFalse,
      );
    },
  );

  // Valida os parâmetros Firebase do google-services.json, o tópico padrão aquisio-default e avisos de manutenção.
  test(
    'NotificacaoSistemaService configura Firebase do google-services.json com topico padrao aquisio-default para avisos de manutencao',
    () async {
      final servico = NotificacaoSistemaService.instance;
      servico.resetarParaTestes();

      expect(NotificacaoSistemaService.firebaseProjectId, 'aquisio-tech');
      expect(NotificacaoSistemaService.firebaseProjectNumber, '419731654511');
      expect(
        NotificacaoSistemaService.firebaseAppId,
        '1:419731654511:android:2676cf5dc59fcb6bf1ca9a',
      );
      expect(
        NotificacaoSistemaService.firebasePackageName,
        'br.com.aquisio.mobile',
      );
      expect(NotificacaoSistemaService.topicoPadrao, 'aquisio-default');
      expect(servico.topicoFcm, 'aquisio-default');
      expect(servico.topicosInscritos, contains('aquisio-default'));

      // Inicializa a sessão do usuário 12 e valida a inscrição no tópico padrão e no tópico individual.
      const usuario = Sessao(
        usuarioId: 12,
        nome: 'Fernanda Lima',
        email: 'fernanda@aquisio.com',
        perfil: 'usuario',
        departamentoId: 4,
      );

      await servico.inicializarParaSessao(usuario);
      expect(servico.topicoFcm, 'aquisio-default');
      expect(
        servico.topicosInscritos,
        containsAll(['aquisio-default', 'aquisio_fcm_usuario_12']),
      );

      // O tópico padrão aquisio-default nunca é removido ao cancelar inscrição
      await servico.cancelarInscricaoTopico('aquisio-default');
      expect(servico.topicosInscritos, contains('aquisio-default'));

      // Ao encerrar a sessão do usuário, remove apenas o tópico individual mantendo aquisio-default
      await servico.encerrarSessaoUsuario();
      expect(servico.topicoUsuario, isNull);
      expect(servico.topicosInscritos, ['aquisio-default']);
      await servico.inicializarParaSessao(usuario);
      expect(
        servico.topicosInscritos,
        containsAll(['aquisio-default', 'aquisio_fcm_usuario_12']),
      );

      // Mesmo com notificações de status desativadas, avisos de manutenção (aquisio-default) são disparados
      await servico.definirFrequenciaStatus(
        FrequenciaNotificacaoStatus.desativada,
      );

      Notificacao? pushRecebido;
      servico.aoReceberNotificacaoPush = (n) => pushRecebido = n;

      final notifManutencao = await servico.registrarAvisoManutencao(
        titulo: 'Manutenção Programada do Sistema',
        mensagem:
            'O sistema AQUISIO será inativado temporariamente hoje das 23h às 00h para manutenção preventiva.',
      );

      // Confirma que o callback de push foi acionado com o tópico aquisio-default e entregue ao usuário logado.
      expect(pushRecebido, isNotNull);
      expect(notifManutencao.categoria, 'manutencao');
      expect(servico.historicoDisparos, isNotEmpty);
      expect(servico.historicoDisparos.first.tipo, 'manutencao');
      expect(servico.historicoDisparos.first.topico, 'aquisio-default');
      expect(
        NotificacaoSistemaService.notificacaoDestinadaAoUsuario(
          notifManutencao,
          sessao: usuario,
          solicitacoes: const [],
          ordensCompra: const [],
        ),
        isTrue,
      );
    },
  );

  // Garante o isolamento de tópicos FCM por empresa na troca de contexto e a limpeza no logout.
  test(
    'NotificacaoSistemaService separa topicos FCM por empresa quando empresaId esta definido',
    () async {
      final servico = NotificacaoSistemaService.instance;
      servico.resetarParaTestes();

      const sessaoEmpresa7 = Sessao(
        usuarioId: 12,
        nome: 'Fernanda Lima',
        email: 'fernanda@aquisio.com',
        perfil: 'usuario',
        empresaId: 7,
        departamentoId: 4,
      );

      await servico.inicializarParaSessao(sessaoEmpresa7);
      expect(servico.topicoEmpresa, 'aquisio_empresa_7');
      expect(servico.topicoUsuario, 'aquisio_empresa_7_usuario_12');
      expect(
        servico.topicosInscritos,
        containsAll([
          'aquisio-default',
          'aquisio_empresa_7',
          'aquisio_empresa_7_usuario_12',
        ]),
      );

      // Troca de empresa remove os tópicos da empresa anterior
      const sessaoEmpresa9 = Sessao(
        usuarioId: 12,
        nome: 'Fernanda Lima',
        email: 'fernanda@aquisio.com',
        perfil: 'usuario',
        empresaId: 9,
        departamentoId: 4,
      );
      await servico.inicializarParaSessao(sessaoEmpresa9);
      expect(servico.topicoEmpresa, 'aquisio_empresa_9');
      expect(servico.topicoUsuario, 'aquisio_empresa_9_usuario_12');
      expect(servico.topicosInscritos, isNot(contains('aquisio_empresa_7')));
      expect(
        servico.topicosInscritos,
        isNot(contains('aquisio_empresa_7_usuario_12')),
      );

      // Logout remove empresa e usuário, mantendo apenas aquisio-default
      await servico.encerrarSessaoUsuario();
      expect(servico.topicoEmpresa, isNull);
      expect(servico.topicoUsuario, isNull);
      expect(servico.topicosInscritos, ['aquisio-default']);
    },
  );
}
