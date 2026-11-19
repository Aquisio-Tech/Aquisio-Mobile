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
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Categoria e Produto convertem para o formato do SQLite e da API', () {
    const categoria = Categoria(id: 3, nome: 'Escritório', status: true);
    expect(categoria.toMap()['status'], 1);
    expect(Categoria.fromMap(categoria.toMap()).status, isTrue);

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

    final restaurada = Sessao.fromMap(sessao.toMap());
    expect(restaurada.permissoes, contains('ordens.authorize'));
    expect(restaurada.estabelecimentoNome, 'Filial Goiânia');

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

    chamadas.clear();
    statusEstab = 401;
    await expectLater(
      repo.listarEstabelecimentos,
      throwsA(
        isA<AuthApiException>().having((e) => e.statusCode, 'statusCode', 401),
      ),
    );
    expect(chamadas, ['GET /api/estabelecimentos']);
  });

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
      'Solicitação SOL #142 atualizada',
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
      servico.historicoDisparos.first.mensagem,
      contains('1 solicitação(ões) e 1 ordem(ns) de compra aguardam sua autorização'),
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
  });
}
