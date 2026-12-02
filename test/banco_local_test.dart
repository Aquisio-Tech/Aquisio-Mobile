// Suíte de testes de persistência SQLite (schema, repositórios e fluxo offline-first).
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
  // Inicializa o driver SQLite FFI para executar os testes de banco em ambiente desktop.
  sqfliteFfiInit();

  late Directory pastaTemp;
  late Database db;

  // Cria um banco SQLite temporário isolado por teste com chaves estrangeiras ativadas.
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

  // Fecha a conexão e remove o diretório temporário após cada caso de teste.
  tearDown(() async {
    await AppDatabase.instance.fechar();
    if (pastaTemp.existsSync()) {
      pastaTemp.deleteSync(recursive: true);
    }
  });

  // Garante que todas as 9 tabelas previstas no modelo local são criadas.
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

  // Valida os repositórios especializados: atualização de estabelecimento na sessão,
  // filtro de categorias ativas, busca em produtos/recentes, join de OC com produto e contagem de notificações.
  test('DAOs e Repositories especializados atendem regras de sessao, busca aninhada, ordens e notificacoes', () async {
    final sessaoRepo = SessaoRepository();
    final categoriaRepo = CategoriaRepository();
    final produtoRepo = ProdutoRepository();
    final ordemRepo = OrdemCompraRepository();
    final ordemItemRepo = OrdemCompraItemRepository();
    final notificacaoRepo = NotificacaoRepository();

    // Atualiza o estabelecimento da sessão mantendo o usuário ativo.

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

    // Pesquisa categorias por nome e filtra apenas as ativas.
    await categoriaRepo.salvarLista(const [
      Categoria(id: 1, nome: 'Informática', status: true),
      Categoria(id: 2, nome: 'Escritório', status: true),
      Categoria(id: 3, nome: 'Inativa Antiga', status: false),
    ]);
    final categoriasBusca = await categoriaRepo.pesquisarPorNome('Info');
    expect(categoriasBusca.single.nome, 'Informática');
    expect(await categoriaRepo.listar(apenasAtivas: true), hasLength(2));

    // Busca produtos pela descrição e preserva a ordem dos IDs recentes.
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

    // Carrega ordens abertas com o produto associado e calcula o valor total pelos itens.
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

    // Contabiliza notificações não lidas antes e depois de marcar como lida.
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

  // Valida rascunho offline, bloqueio por item em cotação, cancelamento parcial de item,
  // substituição de solicitações sincronizadas preservando pendentes e ordem FIFO da fila.
  test('SolicitacaoRepository, SolicitacaoItemRepository e FilaSincronizacaoRepository aplicam regras de negocio', () async {
    final solicitacaoRepo = SolicitacaoRepository();
    final itemRepo = SolicitacaoItemRepository();
    final filaRepo = FilaSincronizacaoRepository();

    // Grava um rascunho offline contendo 1 item livre e 1 item em cotação.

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
    // O rascunho recebe idLocal e bloqueia exclusão total por ter item em cotação.
    expect(rascunho.idLocal, isNotNull);
    expect(
      await itemRepo.possuiItemEmCotacaoOuOrdem(rascunho.idLocal!),
      isTrue,
    );

    // Cancela apenas o primeiro item, mantendo o restante na solicitação.
    final restantes = await itemRepo.cancelarItem(
      rascunho.itens.first.idLocal!,
      solicitacaoIdLocal: rascunho.idLocal!,
    );
    expect(restantes, 1);

    // Substitui solicitações sincronizadas do servidor preservando rascunhos locais.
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

    // Enfileira operações offline e valida a ordem FIFO ao consumir a próxima pendente.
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

  // Testa o ciclo completo offline-first: cache de catálogo, queda de rede, criação offline,
  // drenagem FIFO na reconexão e limpeza total no logout.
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

    // Fase 1 (Online): sincroniza categorias e produtos da API para o SQLite.
    await repo.sincronizarCatalogo();

    // Fase 2 (Offline): simula queda de rede e consulta o catálogo em cache local.
    online = false;

    final catsOffline = await repo.listarCategorias();
    final prodsOffline = await repo.listarProdutos(busca: 'Mouse');
    expect(catsOffline.single.nome, 'Informática');
    expect(prodsOffline.single.codigo, 'PROD-010');

    // Cria solicitação offline no SQLite com item pendente na fila de sincronização.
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

    // Fase 3 (Reconexão): envia o POST pendente antes do GET e zera a fila.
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

    // Limpa todas as tabelas locais simulando logout completo.
    await repo.limparDadosLocais();
    expect(await CategoriaRepository().listar(), isEmpty);
    expect(await ProdutoRepository().listar(apenasAtivos: false), isEmpty);
    expect(await SolicitacaoRepository().listar(), isEmpty);
  });

  // Garante que offlineDireto grava no SQLite e na fila sem chamar HTTP,
  // evita duplicidade ao re-editar rascunho e restaura via carregarCacheLocal().
  test(
    'offlineDireto grava no SQLite/fila sem HTTP, evita duplicar na re-edicao e carrega apos reiniciar',
    () async {
      final chamadas = <String>[];
      var online = false;

      final client = AuthApiClient(
        candidateBaseUrls: const ['https://api.aquisio.test/api'],
        transport: (method, uri, headers, body) async {
          chamadas.add('$method ${uri.path}');
          if (!online) {
            throw const AuthApiException(
              message: 'Sem internet.',
              semConexao: true,
            );
          }
          if (method == 'POST' && uri.path.endsWith('/solicitacoes')) {
            return ApiResponse(
              statusCode: 201,
              body: {
                'data': {
                  'id': 150,
                  'numero': 150,
                  'departamento_solicitante_id': 4,
                  'solicitante_nome': 'Elenilton',
                  'justificativa': (body as Map)['justificativa'],
                  'status': 'aberto',
                  'criado_em': '2026-12-06T22:15:00Z',
                  'itens': [
                    {'id': 910, 'produto_id': 10, 'quantidade': 3},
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
                    'id': 150,
                    'numero': 150,
                    'departamento_solicitante_id': 4,
                    'solicitante_nome': 'Elenilton',
                    'justificativa': 'Justificativa editada offline',
                    'status': 'aberto',
                    'criado_em': '2026-12-06T22:15:00Z',
                    'itens': [
                      {'id': 910, 'produto_id': 10, 'quantidade': 3},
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

      // 1. Cria offline com offlineDireto: nenhuma chamada HTTP é disparada e a fila recebe 1 item.
      final rascunho = await repo.criarSolicitacao(
        Solicitacao(
          departamentoId: 4,
          solicitanteNome: 'Elenilton',
          justificativa: 'Criada offline direto',
          dataAbertura: DateTime.utc(2026, 12, 6, 22, 15),
          itens: const [
            SolicitacaoItem(
              solicitacaoId: 0,
              numeroItem: 1,
              produtoId: 10,
              quantidade: 1,
            ),
          ],
        ),
        offlineDireto: true,
      );
      expect(chamadas, isEmpty);
      expect(rascunho.idLocal, isNotNull);
      expect(rascunho.situacaoEnvio, 'aguardando_envio');
      expect(await repo.contarOperacoesPendentes(), 1);

      // 2. Edita o mesmo rascunho ainda offline: substitui a operação `criar` na fila sem duplicar.
      final editada = await repo.criarSolicitacao(
        Solicitacao(
          idLocal: rascunho.idLocal,
          departamentoId: 4,
          solicitanteNome: 'Elenilton',
          justificativa: 'Justificativa editada offline',
          dataAbertura: rascunho.dataAbertura,
          itens: const [
            SolicitacaoItem(
              solicitacaoId: 0,
              numeroItem: 1,
              produtoId: 10,
              quantidade: 3,
            ),
          ],
        ),
        offlineDireto: true,
      );
      expect(chamadas, isEmpty);
      expect(editada.idLocal, rascunho.idLocal);
      expect(await repo.contarOperacoesPendentes(), 1);

      // 3. Simula reabertura do app ainda sem internet carregando o cache local do SQLite.
      final cache = await repo.carregarCacheLocal(visualizaOrdensCompra: false);
      expect(cache.solicitacoes.single.idLocal, rascunho.idLocal);
      expect(
        cache.solicitacoes.single.justificativa,
        'Justificativa editada offline',
      );
      expect(cache.solicitacoes.single.situacaoEnvio, 'aguardando_envio');

      // 4. Reconecta e sincroniza: envia um único POST com o payload atualizado seguido de GET.
      online = true;
      final sincronizadas = await repo.listarSolicitacoes();
      expect(chamadas, [
        'POST /api/solicitacoes',
        'GET /api/solicitacoes',
      ]);
      expect(await repo.contarOperacoesPendentes(), 0);
      expect(sincronizadas.single.idServidor, 150);
      expect(sincronizadas.single.situacaoEnvio, 'sincronizado');
    },
  );
}
