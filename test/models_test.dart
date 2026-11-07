import 'package:aquisio_mobile/model/categoria.dart';
import 'package:aquisio_mobile/model/fila_sincronizacao.dart';
import 'package:aquisio_mobile/model/notificacao.dart';
import 'package:aquisio_mobile/model/ordem_compra.dart';
import 'package:aquisio_mobile/model/produto.dart';
import 'package:aquisio_mobile/model/sessao.dart';
import 'package:aquisio_mobile/model/solicitacao.dart';
import 'package:aquisio_mobile/model/solicitacao_item.dart';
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
}
