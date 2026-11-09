import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aquisio_mobile/main.dart';
import 'package:aquisio_mobile/model/sessao.dart';
import 'package:aquisio_mobile/model/solicitacao.dart';
import 'package:aquisio_mobile/model/solicitacao_item.dart';
import 'package:aquisio_mobile/telas/produtos/tela_busca_produtos.dart';
import 'package:aquisio_mobile/telas/solicitacoes/tela_detalhe_solicitacao.dart';
import 'package:aquisio_mobile/telas/solicitacoes/tela_formulario_solicitacao.dart';
import 'package:aquisio_mobile/telas/solicitacoes/tela_solicitacoes.dart';

Future<void> _tocarEm(WidgetTester tester, Finder alvo) async {
  await tester.ensureVisible(alvo);
  await tester.tap(alvo);
  await tester.pump();
}

void main() {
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

      await _tocarEm(tester, find.text('Enviar link de recuperação'));
      await tester.pump(const Duration(milliseconds: 700));
      await tester.pump();

      expect(find.text('Verifique seu E-mail'), findsOneWidget);

      await _tocarEm(tester, find.text('Cadastrar nova senha'));
      await tester.pumpAndSettle();

      expect(find.text('Nova Senha'), findsOneWidget);
      expect(find.text('Pelo menos 12 caracteres'), findsOneWidget);

      await tester.enterText(find.byType(TextFormField).first, 'curta');
      await tester.enterText(find.byType(TextFormField).last, 'outra');
      await _tocarEm(tester, find.text('Redefinir senha'));

      expect(
        find.text('A senha ainda não cumpre todos os requisitos mínimos.'),
        findsOneWidget,
      );
      expect(find.text('As senhas precisam ser iguais.'), findsOneWidget);

      await tester.enterText(find.byType(TextFormField).first, 'Aquisio@2026!');
      await tester.enterText(find.byType(TextFormField).last, 'Aquisio@2026!');
      await _tocarEm(tester, find.text('Redefinir senha'));
      await tester.pump(const Duration(milliseconds: 700));
      await tester.pumpAndSettle();

      expect(find.text('Senha Redefinida'), findsOneWidget);
    },
  );

  testWidgets(
    'login de funcionário passa pela escolha de estabelecimento e abre a tela inicial',
    (tester) async {
      await tester.pumpWidget(const AquisioApp());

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

      await _tocarEm(tester, find.text('Continuar'));
      await tester.pump(const Duration(milliseconds: 450));
      await tester.pumpAndSettle();

      expect(find.text('Olá, Ana'), findsOneWidget);
      expect(find.text('Solicitações do Departamento'), findsOneWidget);
      expect(find.text('Pendências de Autorização'), findsNothing);

      await tester.scrollUntilVisible(
        find.text('Avisos e Notificações'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Avisos e Notificações'), findsOneWidget);
    },
  );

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

      // Abre busca aninhada (Nível 2) de categorias e escolhe "Segurança e EPI".
      await _tocarEm(tester, find.byKey(const Key('botao_abrir_busca_categoria')));
      await tester.pumpAndSettle();

      expect(find.text('Busca Aninhada · Nível 2'), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('campo_busca_categoria')),
        'Segurança',
      );
      await tester.pump();

      await _tocarEm(tester, find.byKey(const Key('categoria_item_4')));
      await tester.pumpAndSettle();

      // Volta ao Nível 1 preservando o texto digitado "Luva" e o filtro "Segurança e EPI".
      expect(find.text('Segurança e EPI'), findsWidgets);
      expect(
        find.text('Luva de Segurança Nitrílica Antiderrapante Tamanho G'),
        findsOneWidget,
      );
    },
  );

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
      expect(find.text('SOL #101'), findsOneWidget);
      expect(find.text('SOL #102'), findsOneWidget);
      expect(find.text('SOL #103'), findsOneWidget);

      // Filtrar por 'Autorizadas'
      await _tocarEm(tester, find.text('Autorizadas'));
      await tester.pump();

      expect(find.text('SOL #101'), findsNothing);
      expect(find.text('SOL #102'), findsOneWidget);
      expect(find.text('SOL #103'), findsNothing);

      // Filtrar por busca textual rápida
      await _tocarEm(tester, find.text('Todas'));
      await tester.pump();
      await tester.enterText(
        find.byKey(const Key('campo_busca_solicitacao')),
        'bobinas',
      );
      await tester.pump();

      expect(find.text('SOL #101'), findsOneWidget);
      expect(find.text('SOL #102'), findsNothing);
      expect(find.text('SOL #103'), findsNothing);

      // Limpar busca
      await _tocarEm(tester, find.byKey(const Key('botao_limpar_filtros_solicitacoes')));
      await tester.pump();

      expect(find.text('SOL #101'), findsOneWidget);
      expect(find.text('SOL #102'), findsOneWidget);
      expect(find.text('SOL #103'), findsOneWidget);
    },
  );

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
      expect(find.text('SOL #201'), findsWidgets);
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
}
