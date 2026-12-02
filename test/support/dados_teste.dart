import 'package:aquisio_mobile/model/categoria.dart';
import 'package:aquisio_mobile/model/notificacao.dart';
import 'package:aquisio_mobile/model/ordem_compra.dart';
import 'package:aquisio_mobile/model/ordem_compra_item.dart';
import 'package:aquisio_mobile/model/produto.dart';
import 'package:aquisio_mobile/model/sessao.dart';
import 'package:aquisio_mobile/model/solicitacao.dart';
import 'package:aquisio_mobile/model/solicitacao_item.dart';
import 'package:aquisio_mobile/telas/estabelecimento/tela_selecao_estabelecimento.dart';
import 'package:aquisio_mobile/telas/inicio/tela_inicio.dart';
import 'package:aquisio_mobile/telas/produtos/tela_busca_produtos.dart';

/// Dados fictícios usados exclusivamente nos testes automatizados.
///
/// Nada deste arquivo existe no código de produção: o app real só exibe dados
/// vindos da API (ou do cache SQLite da última sincronização).
class DadosTeste {
  const DadosTeste._();

  // Categorias base usadas na busca aninhada e nos filtros do catálogo.
  static const List<Categoria> categorias = [
    Categoria(id: 1, nome: 'Informática e Periféricos'),
    Categoria(id: 2, nome: 'Material de Expediente'),
    Categoria(id: 3, nome: 'Insumos de Impressão'),
    Categoria(id: 4, nome: 'Segurança e EPI'),
    Categoria(id: 5, nome: 'Copa e Limpeza'),
  ];

  // Catálogo fictício com produtos ativos (101..107) e 1 inativo (108 / P-0008)
  // para validar filtros de busca e o alerta ao repetir solicitações com item descontinuado.
  static const List<Produto> produtos = [
    // Produtos ativos de TI usados na busca por nome/categoria e em itens de OC.
    Produto(
      id: 101,
      codigo: 'P-0001',
      nome: 'Cabo de Rede UTP Cat6 Patch Cord 2,5m',
      descricao: 'Cabo certificado RJ45 para estações de trabalho e switches',
      categoriaId: 1,
      unidadeSigla: 'UN',
      status: true,
      categoria: Categoria(id: 1, nome: 'Informática e Periféricos'),
    ),
    Produto(
      id: 102,
      codigo: 'P-0002',
      nome: 'Teclado USB ABNT2 Corporativo Preto',
      descricao: 'Teclado padrão ABNT2 resistente a respingos com cabo de 1,8m',
      categoriaId: 1,
      unidadeSigla: 'UN',
      status: true,
      categoria: Categoria(id: 1, nome: 'Informática e Periféricos'),
    ),
    // Itens de expediente e logística usados nos testes de busca e solicitações.
    Produto(
      id: 103,
      codigo: 'P-0003',
      nome: 'Papel Sulfite A4 Alcalino 75g (Caixa c/ 10 resmas)',
      descricao: 'Caixa fechada com 5.000 folhas para impressoras a laser',
      categoriaId: 2,
      unidadeSigla: 'CX',
      status: true,
      categoria: Categoria(id: 2, nome: 'Material de Expediente'),
    ),
    Produto(
      id: 104,
      codigo: 'P-0004',
      nome: 'Rolo de Etiqueta Térmica Adesiva 100x150mm',
      descricao: 'Etiqueta BOPP para expedição logística e identificação de lotes',
      categoriaId: 2,
      unidadeSigla: 'RL',
      status: true,
      categoria: Categoria(id: 2, nome: 'Material de Expediente'),
    ),
    // Insumo de impressão ativo para validar filtro por categoria e lista de recentes.
    Produto(
      id: 105,
      codigo: 'P-0005',
      nome: 'Toner Preto Compatível Laser Corporativo Alto Rendimento',
      descricao: 'Rendimento estimado de 10.000 páginas com cobertura de 5%',
      categoriaId: 3,
      unidadeSigla: 'UN',
      status: true,
      categoria: Categoria(id: 3, nome: 'Insumos de Impressão'),
    ),
    // EPIs ativos da categoria Segurança e EPI para testes de busca por categoria.
    Produto(
      id: 106,
      codigo: 'P-0006',
      nome: 'Luva de Segurança Nitrílica Antiderrapante Tamanho G',
      descricao: 'Proteção mecânica e química para manuseio no almoxarifado',
      categoriaId: 4,
      unidadeSigla: 'PAR',
      status: true,
      categoria: Categoria(id: 4, nome: 'Segurança e EPI'),
    ),
    Produto(
      id: 107,
      codigo: 'P-0007',
      nome: 'Óculos de Proteção Incolor Antirrisco CA Aprovado',
      descricao: 'Lente em policarbonato com proteção lateral integrada',
      categoriaId: 4,
      unidadeSigla: 'UN',
      status: true,
      categoria: Categoria(id: 4, nome: 'Segurança e EPI'),
    ),
    // Produto descontinuado (status: false): oculto na busca normal e sinalizado ao repetir pedido.
    Produto(
      id: 108,
      codigo: 'P-0008',
      nome: 'Formulário Contínuo Matricial 80 Colunas 2 Vias',
      descricao: 'Item descontinuado no catálogo de compras',
      categoriaId: 2,
      unidadeSigla: 'CX',
      status: false,
      categoria: Categoria(id: 2, nome: 'Material de Expediente'),
    ),
  ];

  /// Identificadores de produtos recentes usados nos testes.
  static const List<int> idsRecentes = [103, 105, 101];

  /// Busca um produto fictício pelo ID (incluindo inativos).
  static Produto? buscarProdutoPorId(int id) {
    for (final produto in produtos) {
      if (produto.id == id) return produto;
    }
    return null;
  }

  /// Carrega o catálogo fictício no cache em memória do app (chamar no setUp).
  static void semear() {
    CatalogoProdutosPadrao.atualizarCache(
      produtos: produtos,
      categorias: categorias,
      idsRecentes: idsRecentes,
    );
  }

  /// Monta a TelaInicio já populada com solicitações, notificações e ordens fictícias.
  static TelaInicio telaInicio({required Sessao sessao, bool? semConexaoInicial}) {
    return TelaInicio(
      sessao: sessao,
      semConexaoInicial: semConexaoInicial,
      estabelecimentos: estabelecimentos,
      solicitacoesIniciais: solicitacoes(sessao),
      notificacoesIniciais: notificacoes(),
      ordensCompraIniciais: ordensCompra(),
    );
  }

  // Matriz e filiais fictícias para testar seleção de estabelecimento e troca de unidade.
  static const List<OpcaoEstabelecimento> estabelecimentos = [
    OpcaoEstabelecimento(
      id: 1,
      codigo: '001',
      nome: 'Matriz Administrativa',
      cnpj: '12.345.678/0001-90',
      cidadeUf: 'São Paulo - SP',
      matriz: true,
    ),
    OpcaoEstabelecimento(
      id: 2,
      codigo: '002',
      nome: 'Filial Operacional Sul',
      cnpj: '12.345.678/0002-71',
      cidadeUf: 'Curitiba - PR',
    ),
    OpcaoEstabelecimento(
      id: 3,
      codigo: '003',
      nome: 'Centro de Distribuição Interior',
      cnpj: '12.345.678/0003-52',
      cidadeUf: 'Campinas - SP',
    ),
  ];

  /// Gera solicitações cobrindo status (aberto, autorizado, concluido),
  /// situação de envio (sincronizado vs. aguardando_envio) e item inativo (id 108) na SOL128.
  static List<Solicitacao> solicitacoes(Sessao sessao) {
    final agora = DateTime.now();
    final deptoId = sessao.departamentoId ?? 10;

    return [
      // SOL142 (aberto/sincronizado): solicitação recente com 2 itens para testes de autorização e detalhe.
      Solicitacao(
        idLocal: 1,
        idServidor: 142,
        numero: 142,
        departamentoId: deptoId,
        solicitanteNome: sessao.nome,
        justificativa: 'Reposição de insumos operacionais da quinzena',
        status: 'aberto',
        situacaoEnvio: 'sincronizado',
        dataAbertura: agora.subtract(const Duration(hours: 3)),
        itens: [
          SolicitacaoItem(
            idLocal: 1,
            idServidor: 501,
            solicitacaoId: 1,
            numeroItem: 1,
            produtoId: 103,
            quantidade: 4,
            observacao: 'Urgente para o fechamento da quinzena',
            status: 'aberto',
            produto: buscarProdutoPorId(103),
          ),
          // Item 2 da SOL142 (Toner 105) compõe pedido multi-item na listagem e detalhe.
          SolicitacaoItem(
            idLocal: 2,
            idServidor: 502,
            solicitacaoId: 1,
            numeroItem: 2,
            produtoId: 105,
            quantidade: 2,
            status: 'aberto',
            produto: buscarProdutoPorId(105),
          ),
        ],
      ),
      // SOL139 (autorizado/sincronizado): cobre retirada de autorização e histórico aprovado.
      Solicitacao(
        idLocal: 2,
        idServidor: 139,
        numero: 139,
        departamentoId: deptoId,
        solicitanteNome: sessao.nome,
        justificativa: 'Substituição de periféricos e cabos de rede',
        status: 'autorizado',
        autorizadoPor: 'Coordenação Departamental',
        dataAutorizacao: agora.subtract(const Duration(days: 1)),
        situacaoEnvio: 'sincronizado',
        dataAbertura: agora.subtract(const Duration(days: 2)),
        itens: [
          SolicitacaoItem(
            idLocal: 3,
            idServidor: 488,
            solicitacaoId: 2,
            numeroItem: 1,
            produtoId: 101,
            quantidade: 10,
            status: 'aberto',
            produto: buscarProdutoPorId(101),
          ),
          // Item 2 da SOL139 (Teclado 102) complementa a solicitação já autorizada.
          SolicitacaoItem(
            idLocal: 4,
            idServidor: 489,
            solicitacaoId: 2,
            numeroItem: 2,
            produtoId: 102,
            quantidade: 3,
            status: 'aberto',
            produto: buscarProdutoPorId(102),
          ),
        ],
      ),
      // SOL135 (aberto/sincronizado): pedido de outro solicitante da equipe na fila de autorização.
      Solicitacao(
        idLocal: 3,
        idServidor: 135,
        numero: 135,
        departamentoId: deptoId,
        solicitanteNome: 'Equipe ${sessao.departamentoNome ?? 'Operações'}',
        justificativa: 'Materiais de expediente e etiquetas térmicas',
        status: 'aberto',
        situacaoEnvio: 'sincronizado',
        dataAbertura: agora.subtract(const Duration(days: 3)),
        itens: [
          SolicitacaoItem(
            idLocal: 5,
            idServidor: 470,
            solicitacaoId: 3,
            numeroItem: 1,
            produtoId: 104,
            quantidade: 6,
            status: 'aberto',
            produto: buscarProdutoPorId(104),
          ),
        ],
      ),
      // SOL128 (concluido): contém o produto inativo 108 para validar o alerta ao repetir pedido.
      Solicitacao(
        idLocal: 4,
        idServidor: 128,
        numero: 128,
        departamentoId: deptoId,
        solicitanteNome: sessao.nome,
        justificativa: 'Equipamentos de proteção individual (EPI)',
        status: 'concluido',
        situacaoEnvio: 'sincronizado',
        dataAbertura: agora.subtract(const Duration(days: 7)),
        itens: [
          SolicitacaoItem(
            idLocal: 6,
            idServidor: 430,
            solicitacaoId: 4,
            numeroItem: 1,
            produtoId: 106,
            quantidade: 12,
            status: 'aberto',
            produto: buscarProdutoPorId(106),
          ),
          // Item 2 da SOL128 referencia o produto inativo 108 para validar remoção e aviso ao repetir.
          SolicitacaoItem(
            idLocal: 7,
            idServidor: 431,
            solicitacaoId: 4,
            numeroItem: 2,
            produtoId: 108,
            quantidade: 1,
            status: 'aberto',
            produto: buscarProdutoPorId(108),
          ),
        ],
      ),
      // Rascunho local sem idServidor (aguardando_envio): simula solicitação criada offline na fila.
      Solicitacao(
        idLocal: 5,
        departamentoId: deptoId,
        solicitanteNome: sessao.nome,
        justificativa: 'Cartuchos e toners reserva para impressoras',
        status: 'aberto',
        situacaoEnvio: 'aguardando_envio',
        dataAbertura: agora.subtract(const Duration(minutes: 25)),
        itens: [
          SolicitacaoItem(
            idLocal: 8,
            solicitacaoId: 5,
            numeroItem: 1,
            produtoId: 105,
            quantidade: 2,
            status: 'aberto',
            produto: buscarProdutoPorId(105),
          ),
        ],
      ),
    ];
  }

  /// Notificações de exemplo (lidas e não lidas) vinculadas às solicitações SOL139 e SOL128.
  static List<Notificacao> notificacoes() {
    final agora = DateTime.now();
    return [
      // Não lidas vinculadas à SOL139 para testar badge e marcação de leitura.
      Notificacao(
        id: 1,
        assunto: 'Solicitação SOL139 autorizada',
        mensagem: 'Os itens da solicitação SOL139 foram liberados para o departamento de compras.',
        categoria: 'solicitacao',
        lida: false,
        data: agora.subtract(const Duration(hours: 1)),
        referenciaTipo: 'solicitacao',
        referenciaId: 139,
      ),
      Notificacao(
        id: 2,
        assunto: 'Cotação iniciada para SOL139',
        mensagem: 'O comprador iniciou a coleta de propostas com fornecedores homologados.',
        categoria: 'cotacao',
        lida: false,
        data: agora.subtract(const Duration(hours: 4)),
        referenciaTipo: 'solicitacao',
        referenciaId: 139,
      ),
      // Notificação já lida vinculada à SOL128 para validar diferenciação visual na central.
      Notificacao(
        id: 3,
        assunto: 'Solicitação SOL128 concluída',
        mensagem: 'Todos os itens solicitados foram entregues ao almoxarifado.',
        categoria: 'solicitacao',
        lida: true,
        data: agora.subtract(const Duration(days: 2)),
        referenciaTipo: 'solicitacao',
        referenciaId: 128,
      ),
    ];
  }

  /// Ordens de compra em aberto (OC 501 e 502) para testes de autorização e consulta.
  static List<OrdemCompra> ordensCompra() {
    final agora = DateTime.now();
    return [
      // OC 501 (aberto): ordem com 2 itens para validar subtotal, detalhe e autorização.
      OrdemCompra(
        id: 1,
        numero: 501,
        fornecedorNome: 'Tech Suprimentos Corporativos Ltda',
        compradorNome: 'Comprador Responsável',
        dataEmissao: agora.subtract(const Duration(days: 1)),
        valorTotal: 4280.00,
        status: 'aberto',
        itens: [
          OrdemCompraItem(
            id: 1001,
            ordemCompraId: 1,
            produtoId: 101,
            quantidade: 10,
            precoUnitario: 320.00,
            condicaoPagamento: '28 dias boleto',
            prazoEntrega: 5,
            subtotal: 3200.00,
            produto: buscarProdutoPorId(101),
          ),
          // Item 2 da OC 501 (Teclado 102) soma 1080,00 ao subtotal para fechar valorTotal 4280,00.
          OrdemCompraItem(
            id: 1002,
            ordemCompraId: 1,
            produtoId: 102,
            quantidade: 3,
            precoUnitario: 360.00,
            condicaoPagamento: '28 dias boleto',
            prazoEntrega: 5,
            subtotal: 1080.00,
            produto: buscarProdutoPorId(102),
          ),
        ],
      ),
      // OC 502 (aberto): segunda ordem para testar listagem e separação da aba de solicitações.
      OrdemCompra(
        id: 2,
        numero: 502,
        fornecedorNome: 'Papelaria e Logística Integrada S/A',
        compradorNome: 'Comprador Responsável',
        dataEmissao: agora.subtract(const Duration(hours: 6)),
        valorTotal: 1850.50,
        status: 'aberto',
        itens: [
          OrdemCompraItem(
            id: 1003,
            ordemCompraId: 2,
            produtoId: 104,
            quantidade: 5,
            precoUnitario: 370.10,
            condicaoPagamento: '30/60 dias',
            prazoEntrega: 7,
            subtotal: 1850.50,
            produto: buscarProdutoPorId(104),
          ),
        ],
      ),
    ];
  }

  /// Constrói uma Sessao sintética a partir do e-mail para testes offline.
  /// E-mails contendo 'compras', 'diretor' ou 'gerente' recebem permissões de autorização.
  static Sessao sessaoOffline(String email) {
    // Extrai e capitaliza o nome exibido a partir do prefixo do e-mail.
    final prefixo = email.split('@').first;
    final partes = prefixo
        .split(RegExp(r'[._-]+'))
        .where((p) => p.isNotEmpty)
        .toList();
    final nomeFormatado = partes.isEmpty
        ? 'Usuário AQUISIO'
        : partes
              .map(
                (p) => '${p[0].toUpperCase()}${p.substring(1).toLowerCase()}',
              )
              .join(' ');

    // Define permissões e departamento simulados conforme palavras-chave no e-mail.
    final ehGerenteCompras =
        email.contains('compras') || email.contains('diretor');
    final ehGerente = ehGerenteCompras || email.contains('gerente');

    final permissoes = <String>[
      'solicitacoes.view',
      'solicitacoes.create',
      if (ehGerente) 'solicitacoes.authorize',
      if (ehGerenteCompras) 'ordens.authorize',
    ];

    return Sessao(
      usuarioId: 1,
      nome: nomeFormatado,
      email: email,
      perfil: ehGerente ? 'gerente' : 'funcionario',
      permissoes: permissoes,
      empresaId: 1,
      departamentoId: ehGerenteCompras ? 10 : 1,
      departamentoNome: ehGerenteCompras ? 'Compras & Suprimentos' : 'TI',
      departamentoCodigo: ehGerenteCompras ? 'compras' : 'ti',
      ultimaSincronizacao: DateTime.now(),
    );
  }
}
