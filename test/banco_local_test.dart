import 'dart:async';
import 'dart:io';

import 'package:aquisio_mobile/data/app_database.dart';
import 'package:aquisio_mobile/data/auth_api_client.dart';
import 'package:aquisio_mobile/model/categoria.dart';
import 'package:aquisio_mobile/model/fila_sincronizacao.dart';
import 'package:aquisio_mobile/model/notificacao.dart';
import 'package:aquisio_mobile/model/ordem_compra.dart';
import 'package:aquisio_mobile/model/ordem_compra_item.dart';
import 'package:aquisio_mobile/model/produto.dart';
import 'package:aquisio_mobile/model/sessao.dart';
import 'package:aquisio_mobile/model/solicitacao.dart';
import 'package:aquisio_mobile/model/solicitacao_item.dart';
import 'package:aquisio_mobile/repository/aquisio_repository.dart';
import 'package:aquisio_mobile/repository/categoria_repository.dart';
import 'package:aquisio_mobile/repository/fila_sincronizacao_repository.dart';
import 'package:aquisio_mobile/repository/notificacao_repository.dart';
import 'package:aquisio_mobile/repository/ordem_compra_item_repository.dart';
import 'package:aquisio_mobile/repository/ordem_compra_repository.dart';
import 'package:aquisio_mobile/repository/produto_repository.dart';
import 'package:aquisio_mobile/repository/sessao_repository.dart';
import 'package:aquisio_mobile/repository/solicitacao_item_repository.dart';
import 'package:aquisio_mobile/repository/solicitacao_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  late Directory pastaTemp;
  late Database db;

  setUp(() async {
    pastaTemp = Directory.systemTemp.createTempSync('aquisio_sqlite_test_');
    db = await databaseFactoryFfi.openDatabase(
      p.join(pastaTemp.path, 'aquisio_teste.db'),
      options: OpenDatabaseOptions(
        version: 1,
        onConfigure: (d) async {
          await d.execute('PRAGMA foreign_keys = ON');
        },
        onCreate: (d, _) async {
          await AppDatabase.criarTabelas(d);
        },
      ),
    );
    AppDatabase.instance.definirBancoParaTestes(db);
  });

  tearDown(() async {
    await AppDatabase.instance.fechar();
    if (pastaTemp.existsSync()) {
      pastaTemp.deleteSync(recursive: true);
    }
  });

  test('AppDatabase cria todas as 9 tabelas do diagrama_dados_mobile', () async {
    final rows = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type = 'table' AND name NOT LIKE 'sqlite_%' ORDER BY name",
    );
    final tabelas = rows.map((row) => row['name'].toString()).toList();

    expect(
      tabelas,
      containsAll([
        'categoria',
        'fila_sincronizacao',
        'notificacao',
        'ordem_compra',
        'ordem_compra_item',
        'produto',
        'sessao',
        'solicitacao',
        'solicitacao_item',
      ]),
    );
  });

  test('DAOs e Repositories especializados atendem regras de sessao, busca aninhada, ordens e notificacoes', () async {
    final sessaoRepo = SessaoRepository();
    final categoriaRepo = CategoriaRepository();
    final produtoRepo = ProdutoRepository();
    final ordemRepo = OrdemCompraRepository();
    final ordemItemRepo = OrdemCompraItemRepository();
    final notificacaoRepo = NotificacaoRepository();

    await sessaoRepo.salvar(
      const Sessao(
        usuarioId: 12,
        nome: 'Elenilton',
        email: 'elenilton@aquisio.com',
        perfil: 'funcionario',
        permissoes: ['solicitacoes.view', 'solicitacoes.create'],
        empresaId: 1,
        departamentoId: 4,
        departamentoNome: 'TI',
        estabelecimentoId: 1,
        estabelecimentoNome: 'MATRIZ — Matriz',
      ),
    );
    await sessaoRepo.atualizarEstabelecimento(
      usuarioId: 12,
      estabelecimentoId: 2,
      estabelecimentoNome: 'FIL01 — Filial Ceres',
    );
    final sessaoLida = await sessaoRepo.obterAtiva();
    expect(sessaoLida?.estabelecimentoNome, 'FIL01 — Filial Ceres');

    await categoriaRepo.salvarLista(const [
      Categoria(id: 1, nome: 'Informática', status: true),
      Categoria(id: 2, nome: 'Escritório', status: true),
      Categoria(id: 3, nome: 'Inativa Antiga', status: false),
    ]);
    final categoriasBusca = await categoriaRepo.pesquisarPorNome('Info');
    expect(categoriasBusca.single.nome, 'Informática');
    expect(await categoriaRepo.listar(apenasAtivas: true), hasLength(2));

    await produtoRepo.salvarLista(const [
      Produto(
        id: 10,
        codigo: 'PROD-010',
        nome: 'Notebook Pro',
        descricao: 'Processador dedicado 16GB RAM',
        categoriaId: 1,
        unidadeSigla: 'UN',
      ),
      Produto(
        id: 20,
        codigo: 'PROD-020',
        nome: 'Resma A4',
        descricao: 'Papel alcalino 500 folhas',
        categoriaId: 2,
        unidadeSigla: 'CX',
      ),
    ]);

    final porDescricao = await produtoRepo.listar(busca: 'alcalino');
    expect(porDescricao.single.codigo, 'PROD-020');

    final recentes = await produtoRepo.listarRecentes(const [20, 10]);
    expect(recentes.map((p) => p.id).toList(), [20, 10]);

    await ordemRepo.salvarLista([
      OrdemCompra(
        id: 50,
        numero: 500,
        fornecedorNome: 'Fornecedor Alpha',
        compradorNome: 'Carlos Comprador',
        dataEmissao: DateTime.utc(2026, 11, 14),
        valorTotal: 2500,
        status: 'aberto',
        itens: const [
          OrdemCompraItem(
            id: 501,
            ordemCompraId: 50,
            produtoId: 10,
            quantidade: 1,
            precoUnitario: 2500,
            subtotal: 2500,
          ),
        ],
      ),
    ]);
    final ordensAbertas = await ordemRepo.listarAbertasParaAutorizacao();
    expect(ordensAbertas.single.itens.single.produto?.nome, 'Notebook Pro');
    expect(await ordemItemRepo.calcularValorTotalOrdem(50), 2500);

    await notificacaoRepo.salvarLista([
      Notificacao(
        id: 7,
        assunto: 'Solicitação autorizada',
        mensagem: 'Seu pedido foi aprovado.',
        categoria: 'solicitacao',
        lida: false,
        data: DateTime.utc(2026, 11, 14, 18),
      ),
    ]);
    expect(await notificacaoRepo.contarNaoLidas(), 1);
    await notificacaoRepo.marcarComoLida(7);
    expect(await notificacaoRepo.contarNaoLidas(), 0);
  });

  test('SolicitacaoRepository, SolicitacaoItemRepository e FilaSincronizacaoRepository aplicam regras de negocio', () async {
    final solicitacaoRepo = SolicitacaoRepository();
    final itemRepo = SolicitacaoItemRepository();
    final filaRepo = FilaSincronizacaoRepository();

    final rascunho = await solicitacaoRepo.salvar(
      Solicitacao(
        departamentoId: 4,
        solicitanteNome: 'Elenilton',
        justificativa: 'Rascunho criado offline',
        dataAbertura: DateTime.utc(2026, 11, 14, 16),
        situacaoEnvio: 'aguardando_envio',
        itens: const [
          SolicitacaoItem(
            solicitacaoId: 0,
            numeroItem: 1,
            produtoId: 10,
            quantidade: 3,
          ),
          SolicitacaoItem(
            solicitacaoId: 0,
            numeroItem: 2,
            produtoId: 20,
            quantidade: 1,
            status: 'em_cotacao',
          ),
        ],
      ),
    );
    expect(rascunho.idLocal, isNotNull);
    expect(
      await itemRepo.possuiItemEmCotacaoOuOrdem(rascunho.idLocal!),
      isTrue,
    );

    final restantes = await itemRepo.cancelarItem(
      rascunho.itens.first.idLocal!,
      solicitacaoIdLocal: rascunho.idLocal!,
    );
    expect(restantes, 1);

    await solicitacaoRepo.substituirSincronizadas([
      Solicitacao(
        idServidor: 88,
        numero: 88,
        departamentoId: 4,
        solicitanteNome: 'Mariana',
        justificativa: 'Vinda do servidor',
        dataAbertura: DateTime.utc(2026, 11, 14, 12),
        situacaoEnvio: 'sincronizado',
        itens: const [
          SolicitacaoItem(
            solicitacaoId: 0,
            idServidor: 801,
            numeroItem: 1,
            produtoId: 10,
            quantidade: 1,
          ),
        ],
      ),
    ]);

    final pendentesAutorizacao = await solicitacaoRepo.listarPendentesAutorizacao(
      departamentoId: 4,
    );
    expect(pendentesAutorizacao.first.idServidor, 88);

    await filaRepo.enfileirar(
      FilaSincronizacao(
        operacao: 'criar',
        entidade: 'solicitacao',
        registroId: rascunho.idLocal!,
        criadoEm: DateTime.utc(2026, 11, 14, 16, 1),
      ),
    );
    await filaRepo.enfileirar(
      FilaSincronizacao(
        operacao: 'marcar_lida',
        entidade: 'notificacao',
        registroId: 7,
        criadoEm: DateTime.utc(2026, 11, 14, 16, 2),
      ),
    );

    expect(await filaRepo.contarPendentes(), 2);
    expect((await filaRepo.obterProxima())?.operacao, 'criar');
  });

  test('AquisioRepository salva offline no SQLite e sincroniza FIFO ao voltar conexao', () async {
    var online = true;
    final chamadas = <String>[];

    final client = AuthApiClient(
      candidateBaseUrls: const ['http://127.0.0.1:8090/api'],
      transport: (method, uri, headers, body) async {
        chamadas.add('$method ${uri.path}');
        if (!online) {
          throw TimeoutException('Sem conexão');
        }
        if (uri.path.endsWith('/categorias')) {
          return const ApiResponse(
            statusCode: 200,
            body: {
              'data': [
                {'id': 1, 'nome': 'Informática', 'status': true},
              ],
            },
          );
        }
        if (uri.path.endsWith('/produtos')) {
          return const ApiResponse(
            statusCode: 200,
            body: {
              'data': [
                {
                  'id': 10,
                  'codigo': 'PROD-010',
                  'nome': 'Mouse Óptico',
                  'categoria_id': 1,
                  'status': true,
                },
              ],
            },
          );
        }
        if (method == 'POST' && uri.path.endsWith('/solicitacoes')) {
          return ApiResponse(
            statusCode: 201,
            body: {
              'data': {
                'id': 99,
                'numero': 105,
                'departamento_solicitante_id': 4,
                'solicitante_nome': 'Elenilton',
                'justificativa': body?['justificativa'] ?? '',
                'status': 'aberto',
                'criado_em': '2026-11-15T01:30:00Z',
                'itens': [
                  {'id': 900, 'produto_id': 10, 'quantidade': 2},
                ],
              },
            },
          );
        }
        if (method == 'GET' && uri.path.endsWith('/solicitacoes')) {
          return const ApiResponse(
            statusCode: 200,
            body: {
              'data': [
                {
                  'id': 99,
                  'numero': 105,
                  'departamento_solicitante_id': 4,
                  'solicitante_nome': 'Elenilton',
                  'justificativa': 'Mouse sem fio para equipe',
                  'status': 'aberto',
                  'criado_em': '2026-11-15T01:30:00Z',
                  'itens': [
                    {'id': 900, 'produto_id': 10, 'quantidade': 2},
                  ],
                },
              ],
            },
          );
        }
        return const ApiResponse(statusCode: 200, body: {'data': []});
      },
    );

    final repo = AquisioRepository(
      apiClient: client,
      habilitarBancoLocal: true,
      modoTesteOffline: false,
    );

    await repo.sincronizarCatalogo();
    online = false;

    final catsOffline = await repo.listarCategorias();
    final prodsOffline = await repo.listarProdutos(busca: 'Mouse');
    expect(catsOffline.single.nome, 'Informática');
    expect(prodsOffline.single.codigo, 'PROD-010');

    final criadaOffline = await repo.criarSolicitacao(
      Solicitacao(
        departamentoId: 4,
        solicitanteNome: 'Elenilton',
        justificativa: 'Mouse sem fio para equipe',
        dataAbertura: DateTime.utc(2026, 11, 15, 1, 20),
        itens: const [
          SolicitacaoItem(
            solicitacaoId: 0,
            numeroItem: 1,
            produtoId: 10,
            quantidade: 2,
          ),
        ],
      ),
    );
    expect(criadaOffline.idLocal, isNotNull);
    expect(criadaOffline.situacaoEnvio, 'aguardando_envio');
    expect(await repo.contarOperacoesPendentes(), 1);

    chamadas.clear();
    online = true;
    final listaFinal = await repo.listarSolicitacoes();

    expect(chamadas, [
      'POST /api/solicitacoes',
      'GET /api/solicitacoes',
    ]);
    expect(await repo.contarOperacoesPendentes(), 0);
    expect(listaFinal.single.idServidor, 99);
    expect(listaFinal.single.numero, 105);
    expect(listaFinal.single.situacaoEnvio, 'sincronizado');

    await repo.limparDadosLocais();
    expect(await CategoriaRepository().listar(), isEmpty);
    expect(await ProdutoRepository().listar(apenasAtivos: false), isEmpty);
    expect(await SolicitacaoRepository().listar(), isEmpty);
  });
}
