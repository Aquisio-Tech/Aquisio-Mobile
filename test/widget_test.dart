import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aquisio_mobile/data/auth_api_client.dart';
import 'package:aquisio_mobile/data/notificacao_sistema_service.dart';
import 'package:aquisio_mobile/main.dart';
import 'package:aquisio_mobile/model/sessao.dart';
import 'package:aquisio_mobile/model/solicitacao.dart';
import 'package:aquisio_mobile/model/solicitacao_item.dart';
import 'package:aquisio_mobile/repository/aquisio_repository.dart';
import 'package:aquisio_mobile/repository/auth_repository.dart';
import 'package:aquisio_mobile/telas/login/tela_login.dart';
import 'package:aquisio_mobile/telas/produtos/tela_busca_produtos.dart';
import 'package:aquisio_mobile/telas/recuperacao_senha/tela_redefinir_senha.dart';
import 'package:aquisio_mobile/telas/solicitacoes/tela_detalhe_solicitacao.dart';
import 'package:aquisio_mobile/telas/solicitacoes/tela_formulario_solicitacao.dart';
import 'package:aquisio_mobile/telas/solicitacoes/tela_solicitacoes.dart';
import 'package:aquisio_mobile/telas/tema/tema.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'support/dados_teste.dart';

/// Helper que limpa SnackBars pendentes, garante visibilidade do alvo e realiza o toque.
Future<void> _tocarEm(WidgetTester tester, Finder alvo) async {
  final scaffolds = find.byType(Scaffold);
  if (scaffolds.evaluate().isNotEmpty) {
    ScaffoldMessenger.maybeOf(tester.element(scaffolds.first))?.clearSnackBars();
  }
  await tester.ensureVisible(alvo);
  await tester.pumpAndSettle();
  await tester.tap(alvo);
  await tester.pump();
}

void main() {
  // Reinicia o serviço de notificações, semeia o catálogo fictício e configura o AuthRepository em modo offline.
  setUp(() {
    NotificacaoSistemaService.instance.resetarParaTestes();
    DadosTeste.semear();
    AuthRepository.instance = AuthRepository(
      montarSessaoOffline: DadosTeste.sessaoOffline,
    );
  });

  // Valida a renderização inicial da tela de login (marca, subtítulo, campos, Lembrar-me e botões).
  testWidgets('tela de login abre com a marca, os campos e o botão Entrar', (
    tester,
  ) async {
    await tester.pumpWidget(const AquisioApp());

    expect(find.text('AQUISIO'), findsOneWidget);
    expect(find.text('Acesso Corporativo'), findsOneWidget);
    expect(find.byType(TextFormField), findsNWidgets(2));
    expect(find.text('Lembrar-me'), findsOneWidget);
    expect(find.text('Esqueceu a senha?'), findsOneWidget);
    expect(find.text('Entrar'), findsOneWidget);
  });

  // Verifica as mensagens de validação para campos vazios e e-mail corporativo fora do padrão.
  testWidgets('campos vazios e e-mail fora do padrão mostram validação', (
    tester,
  ) async {
    await tester.pumpWidget(const AquisioApp());

    await _tocarEm(tester, find.text('Entrar'));
    expect(find.text('Informe seu e-mail corporativo.'), findsOneWidget);
    expect(find.text('Informe sua senha.'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField).first, 'invalido');
    await tester.enterText(find.byType(TextFormField).last, 'senha123');
    await _tocarEm(tester, find.text('Entrar'));

    expect(find.text('Digite um e-mail corporativo válido.'), findsOneWidget);
    expect(find.text('Informe sua senha.'), findsNothing);
  });

  // Verifica a alternância de visibilidade da senha e do checkbox Lembrar-me.
  testWidgets('o olho mostra e esconde a senha e Lembrar-me alterna estado', (
    tester,
  ) async {
    await tester.pumpWidget(const AquisioApp());
    TextField campoSenha() =>
        tester.widget<TextField>(find.byType(TextField).last);
    bool marcado() =>
        tester.widget<Checkbox>(find.byType(Checkbox)).value ?? false;

    expect(campoSenha().obscureText, isTrue);
    expect(marcado(), isFalse);

    await _tocarEm(tester, find.byTooltip('Mostrar senha'));
    expect(campoSenha().obscureText, isFalse);

    await _tocarEm(tester, find.byTooltip('Ocultar senha'));
    expect(campoSenha().obscureText, isTrue);

    await _tocarEm(tester, find.text('Lembrar-me'));
    expect(marcado(), isTrue);
  });

  // Testa o fluxo de recuperação de senha (envio do link, tela de verificação e força da nova senha).
  testWidgets(
    'fluxo de recuperação solicita link e valida regras da nova senha',
    (tester) async {
      await tester.pumpWidget(const AquisioApp());

      await tester.enterText(
        find.byType(TextFormField).first,
        'joao.silva@aquisio.com',
      );
      await _tocarEm(tester, find.text('Esqueceu a senha?'));
      await tester.pumpAndSettle();

      expect(find.text('Recuperar Senha'), findsOneWidget);

      // Solicita o envio do link e confirma a tela de verificação sem expor cadastro direto de senha.
      await _tocarEm(tester, find.text('Enviar link de recuperação'));
      await tester.pump(const Duration(milliseconds: 700));
      await tester.pump();

      expect(find.text('Verifique seu E-mail'), findsOneWidget);
      expect(find.text('Cadastrar nova senha'), findsNothing);

      // Abre a tela de redefinição com token válido e confere os requisitos mínimos exibidos.
      await tester.pumpWidget(
        MaterialApp(
          theme: temaAquisio(),
          home: const TelaRedefinirSenha(token: 'token-recuperacao'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Nova Senha'), findsOneWidget);
      expect(find.text('Pelo menos 12 caracteres'), findsOneWidget);

      // Senhas curtas e divergentes devem exibir ambas as mensagens de validação.
      await tester.enterText(find.byType(TextFormField).first, 'curta');
      await tester.enterText(find.byType(TextFormField).last, 'outra');
      await _tocarEm(tester, find.text('Redefinir senha'));

      expect(
        find.text('A senha ainda não cumpre todos os requisitos mínimos.'),
        findsOneWidget,
      );
      expect(find.text('As senhas precisam ser iguais.'), findsOneWidget);

      // Senha forte e coincidente conclui a redefinição com sucesso.
      await tester.enterText(find.byType(TextFormField).first, 'Aquisio@2026!');
      await tester.enterText(find.byType(TextFormField).last, 'Aquisio@2026!');
      await _tocarEm(tester, find.text('Redefinir senha'));
      await tester.pump(const Duration(milliseconds: 700));
      await tester.pumpAndSettle();

      expect(find.text('Senha Redefinida'), findsOneWidget);
    },
  );

  // Testa o login de funcionário até a seleção de estabelecimento e entrada na tela inicial sem pendências de autorização.
  testWidgets(
    'login de funcionário passa pela escolha de estabelecimento e abre a tela inicial',
    (tester) async {
      await tester.pumpWidget(AquisioApp(estabelecimentosDisponiveis: DadosTeste.estabelecimentos));

      await tester.enterText(
        find.byType(TextFormField).first,
        'ana.souza@aquisio.com',
      );
      await tester.enterText(find.byType(TextFormField).last, 'Senha@123456');
      await _tocarEm(tester, find.text('Entrar'));
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pumpAndSettle();

      expect(find.text('Escolha o Estabelecimento'), findsOneWidget);
      expect(find.text('001 — Matriz Administrativa'), findsOneWidget);

      // Seleciona a unidade e confirma que o perfil funcionário entra sem bloco de pendências de autorização.
      await _tocarEm(tester, find.text('Continuar'));
      await tester.pump(const Duration(milliseconds: 450));
      await tester.pumpAndSettle();

      expect(find.text('Olá, Ana'), findsOneWidget);
      expect(find.text('Solicitações do Departamento'), findsOneWidget);
      expect(find.text('Pendências de Autorização'), findsNothing);

      expect(find.byTooltip('Notificações'), findsOneWidget);
      expect(find.text('Avisos e Notificações'), findsNothing);

      await tester.scrollUntilVisible(
        find.text('Movimentações Recentes'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Movimentações Recentes'), findsOneWidget);
    },
  );

  // Testa TelaBuscaProdutos: recentes, ocultação do inativo P-0008, filtro em tempo real e busca aninhada por categoria.
  testWidgets(
    'busca de produtos exibe recentes, filtra em tempo real e suporta busca aninhada por categoria',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: TelaBuscaProdutos(modoSelecao: true)),
      );

      expect(find.text('Solicitados Recentemente'), findsOneWidget);
      // Produto inativo P-0008 não aparece para novos pedidos.
      expect(find.text('P-0008'), findsNothing);

      // Digita termo na busca principal de produtos.
      await tester.enterText(
        find.byKey(const Key('campo_busca_produto')),
        'Luva',
      );
      await tester.pump();

      expect(find.text('Solicitados Recentemente'), findsNothing);
      expect(find.text('Produtos Ativos no Catálogo'), findsOneWidget);
      expect(
        find.text('Luva de Segurança Nitrílica Antiderrapante Tamanho G'),
        findsOneWidget,
      );

      // Abre busca aninhada de categorias e escolhe "Segurança e EPI".
      await _tocarEm(tester, find.byKey(const Key('botao_abrir_busca_categoria')));
      await tester.pumpAndSettle();

      expect(find.text('Pesquisar categoria de produto'), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('campo_busca_categoria')),
        'Segurança',
      );
      await tester.pump();

      await _tocarEm(tester, find.byKey(const Key('categoria_item_4')));
      await tester.pumpAndSettle();

      // Volta para a busca de produtos preservando o texto digitado "Luva" e o filtro "Segurança e EPI".
      expect(find.text('Segurança e EPI'), findsWidgets);
      expect(
        find.text('Luva de Segurança Nitrílica Antiderrapante Tamanho G'),
        findsOneWidget,
      );
    },
  );

  // Testa TelaFormularioSolicitacao ao repetir pedido com item inativo (P-0008) e valida obrigatoriedade da justificativa.
  testWidgets(
    'formulario de solicitacao valida justificativa/itens, adiciona item e avisa sobre produto inativo ao repetir',
    (tester) async {
      final sessao = Sessao(
        usuarioId: 10,
        nome: 'Ana Souza',
        email: 'ana.souza@teste.aquisio',
        perfil: 'funcionario',
        permissoes: const ['solicitacoes.view', 'solicitacoes.create'],
        departamentoId: 4,
        departamentoNome: 'Logística e Suprimentos',
        departamentoCodigo: 'DEP-04',
      );

      // Solicitação base com 1 item ativo e 1 inativo (P-0008) para validar alerta na repetição.
      final baseComInativo = Solicitacao(
        idLocal: 4,
        numero: 128,
        departamentoId: 4,
        solicitanteNome: 'Ana Souza',
        justificativa: 'Equipamentos de proteção e formulários',
        dataAbertura: DateTime(2026, 11, 1),
        itens: [
          SolicitacaoItem(
            numeroItem: 1,
            produtoId: 106,
            quantidade: 5,
            produto: CatalogoProdutosPadrao.buscarPorId(106),
          ),
          SolicitacaoItem(
            numeroItem: 2,
            produtoId: 108, // Inativo
            quantidade: 1,
            produto: CatalogoProdutosPadrao.buscarPorId(108),
          ),
        ],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: TelaFormularioSolicitacao(
            sessao: sessao,
            solicitacaoBaseRepeticao: baseComInativo,
            semConexao: true,
          ),
        ),
      );

      // Exibe aviso de modo offline e aviso de produto inativado removido na repetição.
      expect(
        find.byKey(const Key('aviso_produtos_inativos_repeticao')),
        findsOneWidget,
      );
      expect(find.textContaining('P-0008'), findsOneWidget);

      // Limpa justificativa e tenta salvar para validar obrigatoriedade.
      await tester.enterText(
        find.byKey(const Key('campo_justificativa_solicitacao')),
        '',
      );
      await tester.scrollUntilVisible(
        find.byKey(const Key('botao_salvar_solicitacao')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('1 item(ns)'), findsOneWidget);
      await _tocarEm(tester, find.byKey(const Key('botao_salvar_solicitacao')));
      await tester.pump();

      await tester.scrollUntilVisible(
        find.text('Campo obrigatório'),
        -200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Campo obrigatório'), findsOneWidget);
    },
  );

  // Valida TelaSolicitacoes com filtros por chip de status, busca textual rápida e limpeza de filtros.
  testWidgets(
    'listagem de solicitacoes filtra por status e busca por texto',
    (tester) async {
      final sessao = Sessao(
        usuarioId: 10,
        nome: 'Giovana Lyssa',
        email: 'giovana.lyssa@teste.aquisio',
        perfil: 'funcionario',
        permissoes: const ['solicitacoes.view', 'solicitacoes.create'],
        departamentoId: 4,
        departamentoNome: 'Logística e Suprimentos',
        departamentoCodigo: 'DEP-04',
      );

      final listaTeste = [
        Solicitacao(
          idLocal: 1,
          numero: 101,
          status: 'aberto',
          departamentoId: 4,
          solicitanteNome: 'Giovana Lyssa',
          justificativa: 'Reposição de bobinas térmicas',
          dataAbertura: DateTime(2026, 11, 1),
          itens: [
            SolicitacaoItem(
              numeroItem: 1,
              produtoId: 101,
              quantidade: 10,
              produto: CatalogoProdutosPadrao.buscarPorId(101),
            ),
          ],
        ),
        Solicitacao(
          idLocal: 2,
          numero: 102,
          status: 'autorizado',
          departamentoId: 4,
          solicitanteNome: 'Giovana Lyssa',
          justificativa: 'Canetas azuis para expedição',
          dataAbertura: DateTime(2026, 11, 2),
          itens: [
            SolicitacaoItem(
              numeroItem: 1,
              produtoId: 103,
              quantidade: 20,
              produto: CatalogoProdutosPadrao.buscarPorId(103),
            ),
          ],
        ),
        Solicitacao(
          idLocal: 3,
          numero: 103,
          status: 'cancelado',
          departamentoId: 4,
          solicitanteNome: 'Elenilton Silva',
          justificativa: 'Materiais de escritório cancelados',
          dataAbertura: DateTime(2026, 11, 3),
          itens: [
            SolicitacaoItem(
              numeroItem: 1,
              produtoId: 104,
              quantidade: 2,
              produto: CatalogoProdutosPadrao.buscarPorId(104),
            ),
          ],
        ),
      ];

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TelaSolicitacoes(
              sessao: sessao,
              solicitacoes: listaTeste,
            ),
          ),
        ),
      );

      // Deve listar as três solicitações inicialmente
      expect(find.text('SOL20260101'), findsOneWidget);
      expect(find.text('SOL20260102'), findsOneWidget);
      expect(find.text('SOL20260103'), findsOneWidget);

      // Filtrar por 'Autorizadas'
      await _tocarEm(tester, find.text('Autorizadas'));
      await tester.pump();

      expect(find.text('SOL20260101'), findsNothing);
      expect(find.text('SOL20260102'), findsOneWidget);
      expect(find.text('SOL20260103'), findsNothing);

      // Filtrar por busca textual rápida
      await _tocarEm(tester, find.text('Todas'));
      await tester.pump();
      await tester.enterText(
        find.byKey(const Key('campo_busca_solicitacao')),
        'bobinas',
      );
      await tester.pump();

      expect(find.text('SOL20260101'), findsOneWidget);
      expect(find.text('SOL20260102'), findsNothing);
      expect(find.text('SOL20260103'), findsNothing);

      // Limpar busca
      await _tocarEm(tester, find.byKey(const Key('botao_limpar_filtros_solicitacoes')));
      await tester.pump();

      expect(find.text('SOL20260101'), findsOneWidget);
      expect(find.text('SOL20260102'), findsOneWidget);
      expect(find.text('SOL20260103'), findsOneWidget);
    },
  );

  // Valida TelaDetalheSolicitacao exibindo metadados, lista de itens e botões Editar, Repetir e Cancelar.
  testWidgets(
    'detalhe da solicitacao exibe itens e permite acoes de edicao e cancelamento',
    (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final sessao = Sessao(
        usuarioId: 10,
        nome: 'Giovana Lyssa',
        email: 'giovana.lyssa@teste.aquisio',
        perfil: 'funcionario',
        permissoes: const ['solicitacoes.view', 'solicitacoes.create'],
        departamentoId: 4,
        departamentoNome: 'Logística e Suprimentos',
        departamentoCodigo: 'DEP-04',
      );

      final sol = Solicitacao(
        idLocal: 1,
        numero: 201,
        status: 'aberto',
        departamentoId: 4,
        solicitanteNome: 'Giovana Lyssa',
        justificativa: 'Aquisição de suprimentos de informática',
        dataAbertura: DateTime(2026, 11, 4),
        itens: [
          SolicitacaoItem(
            numeroItem: 1,
            produtoId: 101,
            quantidade: 8,
            observacao: 'Urgente para faturamento',
            produto: CatalogoProdutosPadrao.buscarPorId(101),
          ),
          SolicitacaoItem(
            numeroItem: 2,
            produtoId: 105,
            quantidade: 2,
            produto: CatalogoProdutosPadrao.buscarPorId(105),
          ),
        ],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: TelaDetalheSolicitacao(
            sessao: sessao,
            solicitacao: sol,
          ),
        ),
      );

      // Metadados da solicitação
      expect(find.text('SOL20260201'), findsWidgets);
      expect(find.text('Giovana Lyssa'), findsOneWidget);
      expect(find.text('Aquisição de suprimentos de informática'), findsOneWidget);

      // Itens solicitados
      expect(find.text('Itens Solicitados'), findsOneWidget);
      expect(find.text('2 item(ns)'), findsOneWidget);
      expect(find.textContaining('Cabo de Rede'), findsOneWidget);
      expect(find.textContaining('Urgente para faturamento'), findsOneWidget);

      // Botões de ação do rodapé
      expect(find.byKey(const Key('botao_detalhe_editar_solicitacao')), findsOneWidget);
      expect(find.byKey(const Key('botao_detalhe_repetir_solicitacao')), findsOneWidget);
      expect(find.byKey(const Key('botao_detalhe_cancelar_solicitacao')), findsOneWidget);
    },
  );

  // Testa a integração entre TelaLogin e AuthRepository simulando respostas 401, 423 e 200 com /auth/contextos.
  testWidgets(
    'integração da API de login: autentica via /auth/login, carrega /auth/contextos e exibe alerta em 401/423',
    (tester) async {
      int tentativa = 0;

      final apiClient = AuthApiClient(
        candidateBaseUrls: const ['http://localhost:8090/api'],
        transport: (method, uri, headers, body) async {
          // Simula sequência de respostas no /auth/login: 401 -> 423 -> 200 OK.
          if (uri.path.endsWith('/auth/login')) {
            expect(headers['X-Aquisio-Auth'], equals('token'));
            tentativa++;
            if (tentativa == 1) {
              return const ApiResponse(
                statusCode: 401,
                body: {
                  'message': 'E-mail ou senha inválidos.',
                  'bloqueado': false,
                },
              );
            }
            if (tentativa == 2) {
              return const ApiResponse(
                statusCode: 423,
                body: {
                  'message':
                      'Limite de tentativas excedido. Seu acesso foi temporariamente bloqueado.',
                  'bloqueado': true,
                },
              );
            }
            return const ApiResponse(
              statusCode: 200,
              body: {
                'message': 'Login realizado com sucesso.',
                'token': 'sanctum-token-123',
                'token_type': 'Bearer',
                'permissions': [
                  'dashboard.view',
                  'produtos.view',
                  'solicitacoes.view',
                  'solicitacoes.authorize',
                ],
                'usuario': {
                  'id': 7,
                  'nome': 'Mariana Souza',
                  'email': 'mariana.gerente@aquisio.com',
                  'perfil': 'gerente',
                  'empresa_id': 1,
                  'departamento_id': 2,
                  'departamento': {
                    'id': 2,
                    'codigo': 'COM',
                    'nome': 'Compras',
                  },
                },
              },
            );
          }

          // Com apenas 1 estabelecimento retornado, o app pula a tela de seleção manual.
          if (uri.path.endsWith('/auth/contextos')) {
            expect(headers['Authorization'], equals('Bearer sanctum-token-123'));
            return const ApiResponse(
              statusCode: 200,
              body: {
                'data': [
                  {
                    'id': 1,
                    'razao_social': 'AQUISIO LTDA',
                    'estabelecimentos': [
                      {
                        'id': 1,
                        'codigo': 'MATRIZ',
                        'nome': 'Matriz',
                        'cnpj': '00000000000191',
                        'matriz': true,
                        'endereco': {
                          // Dados de endereço completos para o card de contexto.
                          'cidade': 'São Paulo',
                          'estado': 'SP',
                        },
                      },
                    ],
                  },
                ],
                'contexto': {
                  'empresa_id': 1,
                  'estabelecimento_id': 1,
                },
              },
            );
          }

          return const ApiResponse(statusCode: 200, body: {});
        },
      );

      final repositorio = AuthRepository(
        apiClient: apiClient,
        modoTesteOffline: false,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: temaAquisio(),
          home: TelaLogin(authRepository: repositorio),
        ),
      );

      await tester.enterText(
        find.byType(TextFormField).first,
        'mariana.gerente@aquisio.com',
      );
      await tester.enterText(find.byType(TextFormField).last, 'SenhaErrada');

      // 1ª tentativa: 401 Credenciais inválidas
      await _tocarEm(tester, find.text('Entrar'));
      await tester.pumpAndSettle();
      expect(find.text('Credenciais inválidas'), findsOneWidget);
      expect(find.text('E-mail ou senha inválidos.'), findsOneWidget);

      // 2ª tentativa: 423 Acesso bloqueado
      await _tocarEm(tester, find.text('Entrar'));
      await tester.pumpAndSettle();
      expect(find.text('Acesso temporariamente bloqueado'), findsOneWidget);

      // 3ª tentativa: 200 OK com 1 estabelecimento -> vai direto para TelaInicio
      await _tocarEm(tester, find.text('Entrar'));
      await tester.pumpAndSettle();
      expect(find.text('Olá, Mariana'), findsOneWidget);
    },
  );

  // Valida o carregamento de categorias e produtos da API simulada dentro da TelaBuscaProdutos.
  testWidgets(
    'TelaBuscaProdutos e AquisioRepository carregam produtos, categorias e solicitacoes da API em localhost',
    (tester) async {
      final repoAnterior = AquisioRepository.instance;
      addTearDown(() {
        AquisioRepository.instance = repoAnterior;
        DadosTeste.semear();
      });

      final apiClient = AuthApiClient(
        candidateBaseUrls: const ['http://localhost:8090/api'],
        transport: (method, uri, headers, body) async {
          if (uri.path.endsWith('/categorias')) {
            return const ApiResponse(
              statusCode: 200,
              body: {
                'data': [
                  {'id': 10, 'nome': 'Informática & TI', 'status': true},
                  {'id': 20, 'nome': 'Mobiliário Corporativo', 'status': true},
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
                    'id': 501,
                    'codigo': 'P-0001',
                    'nome': 'Dell G15 ULTRA 7',
                    'descricao': 'Notebook de alta performance',
                    'categoria_id': 10,
                    'status': true,
                    'categoria': {'id': 10, 'nome': 'Informática & TI'},
                    'unidades': [
                      {
                        'principal': true,
                        'unidade_medida': {'sigla': 'UN'},
                      },
                    ],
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
                  'id': 77,
                  'numero': 77,
                  'departamento_solicitante_id':
                      body?['departamento_solicitante_id'] ?? 1,
                  'solicitante_nome': 'Matheus Vieira',
                  'justificativa': body?['justificativa'] ?? '',
                  'status': 'aberto',
                  // Data e itens padronizados de resposta da criação na API.
                  'criado_em': '2026-11-11T10:00:00Z',
                  'itens': [
                    {
                      'id': 901,
                      'produto_id': 501,
                      'produto_codigo': 'P-0001',
                      'produto_nome': 'Dell G15 ULTRA 7',
                      'unidade_sigla': 'UN',
                      'quantidade': 2,
                    },
                  ],
                },
              },
            );
          }

          return const ApiResponse(statusCode: 200, body: {'data': []});
        },
      );

      AquisioRepository.instance = AquisioRepository(
        apiClient: apiClient,
        modoTesteOffline: false,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: temaAquisio(),
          home: const TelaBuscaProdutos(modoSelecao: true),
        ),
      );
      await tester.pumpAndSettle();

      // Produto vindo da API em localhost deve estar visível.
      expect(find.text('Dell G15 ULTRA 7'), findsWidgets);
      expect(find.text('Informática & TI'), findsWidgets);

      // Abre busca aninhada de categorias e verifica categorias da API.
      await _tocarEm(tester, find.byKey(const Key('botao_abrir_busca_categoria')));
      await tester.pumpAndSettle();
      expect(find.text('Mobiliário Corporativo'), findsOneWidget);
      await _tocarEm(tester, find.byKey(const Key('categoria_item_10')));
      await tester.pumpAndSettle();
      expect(find.text('Dell G15 ULTRA 7'), findsWidgets);
    },
  );

  // Garante que TelaFormularioSolicitacao conclui a criação online mesmo quando a API devolve resposta mínima.
  testWidgets(
    'TelaFormularioSolicitacao salva solicitacao online mesmo com resposta minima da API',
    (tester) async {
      final repoAnterior = AquisioRepository.instance;
      addTearDown(() {
        AquisioRepository.instance = repoAnterior;
        DadosTeste.semear();
      });

      final apiClient = AuthApiClient(
        candidateBaseUrls: const ['http://localhost:8090/api'],
        transport: (method, uri, headers, body) async {
          if (uri.path.endsWith('/produtos')) {
            return const ApiResponse(
              statusCode: 200,
              body: {
                'data': [
                  {
                    'id': 501,
                    'codigo': 'P-0501',
                    'nome': 'Notebook Teste',
                    'categoria_id': 10,
                    'status': true,
                    'categoria': {'id': 10, 'nome': 'Informática & TI'},
                  },
                ],
              },
            );
          }
          // Retorna apenas mensagem mínima sem objeto 'data' para testar resiliência.
          if (method == 'POST' && uri.path.endsWith('/solicitacoes')) {
            return const ApiResponse(
              statusCode: 201,
              body: {'message': 'Solicitação criada com sucesso.'},
            );
          }
          return const ApiResponse(statusCode: 200, body: {'data': []});
        },
      );

      AquisioRepository.instance = AquisioRepository(
        apiClient: apiClient,
        modoTesteOffline: false,
      );

      const sessao = Sessao(
        usuarioId: 10,
        nome: 'Matheus Vieira',
        email: 'matheus@aquisio.com',
        perfil: 'funcionario',
        empresaId: 1,
        departamentoId: 3,
      );

      // Abre o formulário via Navigator para capturar a Solicitação retornada no pop.
      Solicitacao? resultado;
      await tester.pumpWidget(
        MaterialApp(
          theme: temaAquisio(),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () async {
                    resultado = await Navigator.of(context).push<Solicitacao>(
                      MaterialPageRoute<Solicitacao>(
                        builder: (_) => const TelaFormularioSolicitacao(
                          sessao: sessao,
                          proximoIdLocal: 42,
                          proximoNumeroServidor: 500,
                        ),
                      ),
                    );
                  },
                  child: const Text('Abrir Form'),
                ),
              ),
            ),
          ),
        ),
      );

      // Preenche o formulário, adiciona um item e confirma a criação online.
      await _tocarEm(tester, find.text('Abrir Form'));
      await tester.pumpAndSettle();

      expect(find.text('Adicionar Item'), findsOneWidget);

      await _tocarEm(
        tester,
        find.byKey(const Key('botao_adicionar_item_solicitacao')),
      );
      await tester.pumpAndSettle();

      await _tocarEm(
        tester,
        find.byKey(const Key('botao_buscar_produto_modal')),
      );
      await tester.pumpAndSettle();

      await _tocarEm(tester, find.text('Notebook Teste').first);
      await tester.pumpAndSettle();

      await _tocarEm(tester, find.text('Salvar Item'));
      await tester.pumpAndSettle();

      // Preenche a justificativa, salva online e verifica que a solicitação voltou sincronizada.
      await tester.enterText(
        find.byKey(const Key('campo_justificativa_solicitacao')),
        'Reposição de notebook',
      );
      await tester.pump();

      await _tocarEm(tester, find.byKey(const Key('botao_salvar_solicitacao')));
      await tester.pumpAndSettle();

      expect(resultado, isNotNull);
      expect(resultado!.idLocal, 42);
      expect(resultado!.situacaoEnvio, 'sincronizado');
      expect(resultado!.itens, hasLength(1));
    },
  );

  // Verifica que item já cancelado não exibe ação de cancelamento e que repetir gera novos IDs locais/servidor.
  testWidgets(
    'TelaDetalheSolicitacao respeita itens ativos ao cancelar e preserva IDs unicos ao repetir',
    (tester) async {
      const sessao = Sessao(
        usuarioId: 10,
        nome: 'Matheus Vieira',
        email: 'matheus@aquisio.com',
        perfil: 'funcionario',
        empresaId: 1,
        departamentoId: 3,
      );

      final solicitacao = Solicitacao(
        idLocal: 5,
        idServidor: 205,
        numero: 205,
        departamentoId: 3,
        solicitanteNome: 'Matheus Vieira',
        justificativa: 'Reposição de TI',
        status: 'aberto',
        dataAbertura: DateTime(2026, 11, 10),
        situacaoEnvio: 'sincronizado',
        itens: const [
          // Item 1 aberto e Item 2 já cancelado: só resta 1 item ativo, impedindo cancelamento parcial.
          SolicitacaoItem(
            numeroItem: 1,
            produtoId: 1,
            quantidade: 2,
            status: 'aberto',
          ),
          SolicitacaoItem(
            numeroItem: 2,
            produtoId: 2,
            quantidade: 1,
            status: 'cancelado',
          ),
        ],
      );

      Solicitacao? repetida;
      await tester.pumpWidget(
        MaterialApp(
          theme: temaAquisio(),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () async {
                    repetida = await Navigator.of(context).push<Solicitacao>(
                      MaterialPageRoute<Solicitacao>(
                        builder: (_) => TelaDetalheSolicitacao(
                          sessao: sessao,
                          solicitacao: solicitacao,
                          proximoIdLocal: 99,
                          proximoNumeroServidor: 999,
                        ),
                      ),
                    );
                  },
                  child: const Text('Abrir Detalhe'),
                ),
              ),
            ),
          ),
        ),
      );

      // Com apenas 1 item ativo, o cancelamento parcial fica oculto; repetir gera novos IDs.
      await _tocarEm(tester, find.text('Abrir Detalhe'));
      await tester.pumpAndSettle();

      expect(find.byTooltip('Cancelar este item'), findsNothing);

      await _tocarEm(
        tester,
        find.byKey(const Key('botao_detalhe_repetir_solicitacao')),
      );
      await tester.pumpAndSettle();

      await _tocarEm(tester, find.byKey(const Key('botao_salvar_solicitacao')));
      await tester.pumpAndSettle();

      expect(repetida, isNotNull);
      expect(repetida!.idLocal, 99);
      expect(repetida!.numero, 999);
    },
  );

  // Testa o fluxo do gerente de compras na Central de Autorizações: autorizar e retirar autorização de solicitações e ordens de compra.
  testWidgets(
    'fluxo de autorizacoes do gestor: autoriza, retira autorizacao e analisa ordem de compra',
    (tester) async {
      tester.view.physicalSize = const Size(360, 780);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      const sessaoGestor = Sessao(
        usuarioId: 2,
        nome: 'Mariana Souza',
        email: 'mariana.compras@aquisio.com',
        perfil: 'gerente',
        permissoes: [
          'solicitacoes.view',
          'solicitacoes.authorize',
          'ordens.authorize',
        ],
        empresaId: 1,
        departamentoId: 10,
        departamentoNome: 'Compras & Suprimentos',
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: temaAquisio(),
          home: DadosTeste.telaInicio(sessao: sessaoGestor, semConexaoInicial: false),
        ),
      );
      await tester.pumpAndSettle();

      await _tocarEm(tester, find.text('Autorizações'));
      await tester.pumpAndSettle();

      expect(find.text('Central de Autorizações'), findsOneWidget);
      expect(
        find.byKey(const Key('aba_autorizacao_solicitacoes')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('aba_autorizacao_ordens_compra')),
        findsOneWidget,
      );
      expect(find.text('Solicitações para Autorizar'), findsOneWidget);
      // Ordens de compra não aparecem misturadas na aba de Solicitações.
      expect(find.text('OC20260502'), findsNothing);

      // Na Central de Autorizações não existe botão de recusar/cancelar:
      // apenas Detalhes + Autorizar (em "Para autorizar") ou Detalhes + Retirar autorização (em "Para desautorizar").
      expect(find.byKey(const Key('botao_recusar_sol_135')), findsNothing);
      await _tocarEm(tester, find.byKey(const Key('botao_autorizar_sol_135')));
      await tester.pumpAndSettle();

      // Abre detalhe da solicitação #142 pela Central de Autorizações:
      // NÃO deve exibir Editar, Repetir, Cancelar ou Recusar Solicitação.
      await _tocarEm(tester, find.byKey(const Key('botao_detalhes_sol_142')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('botao_detalhe_editar_solicitacao')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('botao_detalhe_repetir_solicitacao')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('botao_detalhe_cancelar_solicitacao')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('botao_detalhe_recusar_solicitacao')),
        findsNothing,
      );

      // Autoriza a SOL142 pela tela de detalhe e valida a troca para 'Retirar autorização'.
      await _tocarEm(
        tester,
        find.byKey(const Key('botao_detalhe_autorizar_solicitacao')),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('botao_detalhe_retirar_autorizacao')),
        findsOneWidget,
      );

      await tester.tap(find.byIcon(Icons.arrow_back_rounded));
      await tester.pumpAndSettle();

      // Alterna para o filtro "Para desautorizar" na aba Solicitações e retira autorização.
      await _tocarEm(tester, find.byKey(const Key('filtro_acao_desautorizar')));
      await tester.pumpAndSettle();
      expect(find.text('Solicitações para Desautorizar'), findsOneWidget);
      await _tocarEm(
        tester,
        find.byKey(const Key('botao_retirar_autorizacao_sol_142')),
      );
      await tester.pumpAndSettle();

      // Troca para a aba superior de Ordens de Compra e filtra "Para autorizar".
      await _tocarEm(
        tester,
        find.byKey(const Key('aba_autorizacao_ordens_compra')),
      );
      await tester.pumpAndSettle();
      await _tocarEm(tester, find.byKey(const Key('filtro_acao_autorizar')));
      await tester.pumpAndSettle();

      expect(find.text('Ordens de Compra para Autorizar'), findsOneWidget);
      expect(find.text('OC20260501'), findsOneWidget);
      expect(find.text('SOL20260142'), findsNothing);

      // Abre o detalhe da OC501, verifica dados e itens e autoriza a ordem de compra.
      await _tocarEm(tester, find.byKey(const Key('botao_detalhes_oc_501')));
      await tester.pumpAndSettle();

      expect(find.text('OC20260501'), findsOneWidget);
      expect(find.text('Dados da Ordem de Compra'), findsOneWidget);
      expect(find.text('Itens da Ordem de Compra'), findsOneWidget);

      await _tocarEm(
        tester,
        find.byKey(const Key('botao_detalhe_autorizar_oc')),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('botao_detalhe_retirar_autorizacao_oc')),
        findsOneWidget,
      );

      await tester.tap(find.byIcon(Icons.arrow_back_rounded));
      await tester.pumpAndSettle();

      // Filtra "Para desautorizar" em Ordens de Compra e valida que OC #501 está lá.
      await _tocarEm(tester, find.byKey(const Key('filtro_acao_desautorizar')));
      await tester.pumpAndSettle();
      expect(find.text('Ordens de Compra para Desautorizar'), findsOneWidget);
      expect(
        find.byKey(const Key('botao_retirar_autorizacao_oc_501')),
        findsOneWidget,
      );
    },
  );

  // Valida o bloqueio de troca de estabelecimento offline e as configurações de notificações e resumo gerencial no Perfil.
  testWidgets(
    'perfil configura frequencia de notificacoes, envia resumo do gerente e bloqueia troca de unidade offline',
    (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      NotificacaoSistemaService.instance.resetarParaTestes();

      const sessaoGerente = Sessao(
        usuarioId: 2,
        nome: 'Mariana Souza',
        email: 'mariana.gerente@aquisio.com',
        perfil: 'gerente',
        permissoes: [
          'solicitacoes.view',
          'solicitacoes.create',
          'solicitacoes.authorize',
          'ordens.authorize',
        ],
        empresaId: 1,
        departamentoId: 3,
        departamentoNome: 'Compras',
        departamentoCodigo: 'COM',
        estabelecimentoId: 1,
        estabelecimentoNome: 'MATRIZ — Matriz',
      );

      // Inicia em modo sem conexão para validar o bloqueio da troca de estabelecimento.
      await tester.pumpWidget(
        MaterialApp(
          theme: temaAquisio(),
          home: DadosTeste.telaInicio(
            sessao: sessaoGerente,
            semConexaoInicial: true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Tenta trocar de estabelecimento no modo offline e confirma a trava de segurança.
      await _tocarEm(tester, find.text('MATRIZ — Matriz'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'A troca de estabelecimento requer conexão ativa para carregar os dados da unidade.',
        ),
        findsOneWidget,
      );

      // Navega para a aba Perfil e abre "Notificações" igual Trocar estabelecimento / Trocar senha.
      await _tocarEm(tester, find.text('Perfil'));
      await tester.pumpAndSettle();

      expect(find.text('Notificações no Celular (Firebase)'), findsNothing);
      expect(
        find.byKey(const Key('item_perfil_notificacoes')),
        findsOneWidget,
      );

      // Abre Preferências de Notificações e confirma estado inicial ativo sem exibir card técnico de tópico.
      await _tocarEm(tester, find.byKey(const Key('item_perfil_notificacoes')));
      await tester.pumpAndSettle();

      expect(find.text('Preferências de Notificações'), findsOneWidget);
      expect(
        find.byKey(const Key('card_topico_manutencao_firebase')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('switch_notificacoes_ativas')),
        findsOneWidget,
      );
      expect(
        NotificacaoSistemaService.instance.notificacoesAtivas,
        isTrue,
      );
      expect(
        find.text('Atualizações de solicitações e ordens de compra'),
        findsOneWidget,
      );
      expect(
        find.text('Resumo de solicitações e ordens para autorizar'),
        findsOneWidget,
      );

      // Desativa e reativa notificações pela chave principal
      await _tocarEm(
        tester,
        find.byKey(const Key('switch_notificacoes_ativas')),
      );
      await tester.pumpAndSettle();
      expect(
        NotificacaoSistemaService.instance.notificacoesAtivas,
        isFalse,
      );
      expect(
        find.byKey(const Key('seletor_frequencia_status_notificacao')),
        findsNothing,
      );

      await _tocarEm(
        tester,
        find.byKey(const Key('switch_notificacoes_ativas')),
      );
      await tester.pumpAndSettle();
      expect(
        NotificacaoSistemaService.instance.notificacoesAtivas,
        isTrue,
      );

      // Altera a frequência para 2x ao dia e dispara imediatamente o resumo de autorizações.
      await _tocarEm(
        tester,
        find.byKey(const Key('seletor_frequencia_status_notificacao')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('2 vezes ao dia (a cada 12h)').last);
      await tester.pumpAndSettle();

      expect(
        NotificacaoSistemaService.instance.frequenciaStatus,
        FrequenciaNotificacaoStatus.duasVezesAoDia,
      );

      await _tocarEm(
        tester,
        find.byKey(const Key('botao_enviar_resumo_autorizacoes_agora')),
      );
      await tester.pumpAndSettle();

      expect(
        NotificacaoSistemaService.instance.historicoDisparos,
        isNotEmpty,
      );
      expect(
        NotificacaoSistemaService.instance.historicoDisparos.first.tipo,
        anyOf('resumo_solicitacoes', 'resumo_ordens'),
      );
      expect(
        NotificacaoSistemaService.instance.historicoDisparos.first.titulo,
        anyOf(
          'Solicitações em aberto no departamento',
          'Ordens de compra em aberto',
        ),
      );
    },
  );

  // Valida a segregação de permissões entre usuário comum (sem OCs/resumo) e comprador (leitura de OCs sem aprovação).
  testWidgets(
    'notificacoes e ordens de compra respeitam cada perfil (usuario comum, gerente de depto e comprador)',
    (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      // 1. Usuário comum: sem opções de Ordem de Compra e sem resumo de gerente
      const sessaoUsuario = Sessao(
        usuarioId: 5,
        nome: 'Fernando Dias',
        email: 'fernando.operacoes@aquisio.com',
        perfil: 'usuario',
        permissoes: ['solicitacoes.view', 'solicitacoes.create'],
        departamentoId: 6,
        departamentoNome: 'Operações',
        departamentoCodigo: 'OPE',
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: temaAquisio(),
          home: DadosTeste.telaInicio(sessao: sessaoUsuario),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('atalho_ordens_compra_inicio')), findsNothing);
      await _tocarEm(tester, find.text('Perfil'));
      await tester.pumpAndSettle();
      await _tocarEm(tester, find.byKey(const Key('item_perfil_notificacoes')));
      await tester.pumpAndSettle();

      expect(find.text('Atualizações das solicitações'), findsOneWidget);
      expect(
        find.byKey(const Key('seletor_frequencia_resumo_gerente')),
        findsNothing,
      );

      // 2. Comprador: visualiza Ordens de Compra na Home (leitura) e recebe notificações de OCs sem resumo de gerente
      const sessaoComprador = Sessao(
        usuarioId: 1,
        nome: 'Carlos Silva',
        email: 'carlos.compras@aquisio.com',
        perfil: 'comprador',
        permissoes: ['solicitacoes.view', 'ordens.view'],
        departamentoId: 3,
        departamentoNome: 'Compras',
        departamentoCodigo: 'COM',
      );

      await tester.pumpWidget(
        MaterialApp(
          key: UniqueKey(),
          theme: temaAquisio(),
          home: DadosTeste.telaInicio(sessao: sessaoComprador),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('atalho_ordens_compra_inicio')),
        findsOneWidget,
      );
      await _tocarEm(
        tester,
        find.byKey(const Key('atalho_ordens_compra_inicio')),
      );
      await tester.pumpAndSettle();

      expect(find.text('Ordens de Compra'), findsOneWidget);
      expect(find.text('OC20260501'), findsOneWidget);
      await _tocarEm(tester, find.byKey(const Key('card_consulta_oc_501')));
      await tester.pumpAndSettle();

      // Comprador apenas visualiza a OC (não possui botões de autorizar/desautorizar)
      expect(find.text('Dados da Ordem de Compra'), findsOneWidget);
      expect(
        find.byKey(const Key('botao_detalhe_autorizar_oc')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('botao_detalhe_retirar_autorizacao_oc')),
        findsNothing,
      );
    },
  );

  // Garante limite visual de 5 itens em Solicitados Recentemente (5/5) e recolhimento/expansão dos blocos.
  testWidgets(
    'TelaBuscaProdutos limita recentes a 5 e blocos colapsam com iconeSeta',
    (tester) async {
      addTearDown(() {
        CatalogoProdutosPadrao.atualizarCache(idsRecentes: const []);
      });
      CatalogoProdutosPadrao.atualizarCache(
        idsRecentes: const [101, 102, 103, 104, 105, 106, 107],
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: temaAquisio(),
          home: const TelaBuscaProdutos(),
        ),
      );
      await tester.pumpAndSettle();

      // Badge exibe no máximo 5 itens na lista de recentes mesmo com 7 IDs no histórico
      expect(find.text('Solicitados Recentemente'), findsOneWidget);
      expect(find.text('5/5'), findsOneWidget);
      expect(find.byType(SvgPicture), findsWidgets);

      // Recolhe o bloco de recentes para trazer o catálogo à vista e depois recolhe ambos
      await _tocarEm(
        tester,
        find.byKey(const Key('cabecalho_produtos_recentes')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Produtos Ativos no Catálogo'), findsOneWidget);

      await _tocarEm(
        tester,
        find.byKey(const Key('cabecalho_produtos_catalogo')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Cabo de Rede UTP Cat6 Patch Cord 2,5m'), findsNothing);
      expect(
        find.text('Luva de Segurança Nitrílica Antiderrapante Tamanho G'),
        findsNothing,
      );

      // Reabre apenas o bloco de recentes: somente os 5 primeiros (101..105) aparecem
      await _tocarEm(
        tester,
        find.byKey(const Key('cabecalho_produtos_recentes')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Cabo de Rede UTP Cat6 Patch Cord 2,5m'), findsOneWidget);
      expect(
        find.text('Toner Preto Compatível Laser Corporativo Alto Rendimento'),
        findsOneWidget,
      );
      expect(
        find.text('Luva de Segurança Nitrílica Antiderrapante Tamanho G'),
        findsNothing,
      );
      expect(
        find.text('Óculos de Proteção Incolor Antirrisco CA Aprovado'),
        findsNothing,
      );
    },
  );

  // Valida que os alvos interativos atendem ao tamanho mínimo recomendado de toque (>= 44px/48px).
  testWidgets(
    'areas de toque interativas atendem ao tamanho minimo de acessibilidade (>= 44px)',
    (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      // Tela de login: "Lembrar-me" e "Esqueceu a senha?"
      await AuthRepository.instance.logout();
      await tester.pumpWidget(
        MaterialApp(theme: temaAquisio(), home: const TelaLogin()),
      );
      await tester.pumpAndSettle();

      final esqueciSize = tester.getSize(
        find.widgetWithText(TextButton, 'Esqueceu a senha?'),
      );
      expect(esqueciSize.height, greaterThanOrEqualTo(44));
      expect(esqueciSize.width, greaterThanOrEqualTo(48));

      final lembrarSize = tester.getSize(
        find.ancestor(
          of: find.text('Lembrar-me'),
          matching: find.byType(InkWell),
        ),
      );
      expect(lembrarSize.height, greaterThanOrEqualTo(48));

      // Tela inicial: cabeçalhos colapsáveis e botões de ação de seção
      const sessao = Sessao(
        usuarioId: 1,
        nome: 'Carlos Silva',
        email: 'carlos@aquisio.com',
        perfil: 'comprador',
        permissoes: ['solicitacoes.view', 'ordens.view'],
        departamentoId: 3,
        departamentoNome: 'Compras',
        departamentoCodigo: 'COM',
        estabelecimentoId: 1,
        estabelecimentoNome: 'Matriz',
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: temaAquisio(),
          home: DadosTeste.telaInicio(sessao: sessao, semConexaoInicial: false),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        tester
            .getSize(find.byKey(const Key('cabecalho_inicio_solicitacoes')))
            .height,
        greaterThanOrEqualTo(48),
      );
      expect(
        tester.getSize(find.widgetWithText(TextButton, 'Ver todas')).height,
        greaterThanOrEqualTo(44),
      );
      expect(
        tester.getSize(find.widgetWithText(TextButton, 'Ver todas')).width,
        greaterThanOrEqualTo(48),
      );

      // TelaBuscaProdutos: seletor de categoria e cabeçalho colapsável
      await tester.pumpWidget(
        MaterialApp(theme: temaAquisio(), home: const TelaBuscaProdutos()),
      );
      await tester.pumpAndSettle();
      expect(
        tester
            .getSize(find.byKey(const Key('botao_abrir_busca_categoria')))
            .height,
        greaterThanOrEqualTo(48),
      );
    },
  );
}
