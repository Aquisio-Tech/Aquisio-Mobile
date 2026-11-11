import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../data/auth_api_client.dart';
import '../../model/categoria.dart';
import '../../model/produto.dart';
import '../../repository/aquisio_repository.dart';
import '../tema/cores.dart';
import '../widgets/fundo_quadriculado.dart';

/// Catálogo de categorias e produtos armazenado localmente (atualizado pela API
/// em `localhost:8090/api` e com fallback offline para consulta sem internet).
class CatalogoProdutosPadrao {
  const CatalogoProdutosPadrao._();

  static List<Categoria>? _categoriasSincronizadas;
  static List<Produto>? _produtosSincronizados;
  static List<int>? _idsRecentesSincronizados;

  /// Categorias sincronizadas com a API (ou padrão offline).
  static List<Categoria> get categoriasAtuais =>
      _categoriasSincronizadas ?? categorias;

  /// Produtos sincronizados com a API (ou padrão offline).
  static List<Produto> get produtosAtuais =>
      _produtosSincronizados ?? produtos;

  /// IDs dos produtos solicitados recentemente pelo departamento.
  static List<int> get idsRecentesAtuais =>
      _idsRecentesSincronizados ??
      (_produtosSincronizados != null
          ? _produtosSincronizados!
                .where((p) => p.status)
                .take(3)
                .map((p) => p.id)
                .toList()
          : idsRecentesPadrao);

  /// Atualiza o cache local com os registros vindos da API.
  static void atualizarCache({
    List<Produto>? produtos,
    List<Categoria>? categorias,
    List<int>? idsRecentes,
  }) {
    if (produtos != null) {
      _produtosSincronizados = List<Produto>.unmodifiable(produtos);
    }
    if (categorias != null) {
      _categoriasSincronizadas = List<Categoria>.unmodifiable(categorias);
    }
    if (idsRecentes != null) {
      _idsRecentesSincronizados = List<int>.unmodifiable(idsRecentes);
    }
  }

  /// Restaura o catálogo para o estado inicial.
  static void limparCache() {
    _produtosSincronizados = null;
    _categoriasSincronizadas = null;
    _idsRecentesSincronizados = null;
  }

  /// Lista de categorias ativas do catálogo local padrão (fallback offline).
  static const List<Categoria> categorias = [
    Categoria(id: 1, nome: 'Informática e Periféricos'),
    Categoria(id: 2, nome: 'Material de Expediente'),
    Categoria(id: 3, nome: 'Insumos de Impressão'),
    Categoria(id: 4, nome: 'Segurança e EPI'),
    Categoria(id: 5, nome: 'Copa e Limpeza'),
  ];

  /// Catálogo local padrão de produtos (fallback offline e testes).
  static const List<Produto> produtos = [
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

  /// Identificadores dos produtos solicitados recentemente pelo departamento.
  static const List<int> idsRecentesPadrao = [103, 105, 101];

  /// Busca um produto pelo ID no catálogo sincronizado ou local (incluindo inativos).
  static Produto? buscarPorId(int id) {
    final sincronizados = _produtosSincronizados;
    if (sincronizados != null) {
      for (final produto in sincronizados) {
        if (produto.id == id) return produto;
      }
    }
    for (final produto in produtos) {
      if (produto.id == id) return produto;
    }
    return null;
  }
}

/// Tela e componente de busca de produtos com busca aninhada por categoria.
///
/// Segue o comportamento do `LookupModal` do sistema web:
/// - Sincroniza produtos (`GET /api/produtos`) e categorias (`GET /api/categorias`) da API;
/// - Filtragem em tempo real por código, nome ou descrição a cada letra digitada;
/// - Exibição dos produtos solicitados recentemente no topo antes de digitar;
/// - Busca aninhada (Nível 2) para pesquisar e escolher uma `Categoria` sem
///   perder o texto digitado na busca principal de produtos;
/// - Tratamento do botão voltar do aparelho para retornar um nível na busca.
class TelaBuscaProdutos extends StatefulWidget {
  const TelaBuscaProdutos({
    super.key,
    this.modoSelecao = false,
    this.incorporada = false,
    this.produtos,
    this.categorias,
    this.idsRecentes,
    this.aoSelecionarProduto,
  });

  /// Quando `true`, exibe o botão de seleção para retornar o `Produto` ao formulário.
  final bool modoSelecao;

  /// Quando `true`, renderiza apenas o conteúdo interno (para uso na aba Produtos).
  final bool incorporada;

  /// Catálogo customizado de produtos (quando omitido, usa os dados sincronizados da API).
  final List<Produto>? produtos;

  /// Catálogo customizado de categorias para a busca aninhada.
  final List<Categoria>? categorias;

  /// IDs dos produtos solicitados recentemente que aparecem no topo antes da digitação.
  final List<int>? idsRecentes;

  /// Callback opcional acionado ao escolher um produto.
  final ValueChanged<Produto>? aoSelecionarProduto;

  @override
  State<TelaBuscaProdutos> createState() => _TelaBuscaProdutosState();
}

class _TelaBuscaProdutosState extends State<TelaBuscaProdutos> {
  final _buscaProdutoCtrl = TextEditingController();
  final _buscaCategoriaCtrl = TextEditingController();

  late List<Produto> _catalogoProdutos;
  late List<Categoria> _catalogoCategorias;
  late List<int> _idsRecentes;

  Categoria? _categoriaSelecionada;
  bool _buscandoCategoria = false;
  bool _carregandoApi = false;
  String? _erroSincronizacao;

  static const _sombraPainel = [
    BoxShadow(
      color: Color(0x0D0F172A),
      blurRadius: 3,
      offset: Offset(0, 1),
    ),
  ];

  @override
  void initState() {
    super.initState();
    _catalogoProdutos = widget.produtos ?? CatalogoProdutosPadrao.produtosAtuais;
    _catalogoCategorias =
        widget.categorias ?? CatalogoProdutosPadrao.categoriasAtuais;
    _idsRecentes = widget.idsRecentes ?? CatalogoProdutosPadrao.idsRecentesAtuais;

    if (widget.produtos == null &&
        widget.categorias == null &&
        !AquisioRepository.instance.modoTesteOffline) {
      _sincronizarCatalogoDaApi();
    }
  }

  @override
  void didUpdateWidget(covariant TelaBuscaProdutos oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.produtos != oldWidget.produtos) {
      _catalogoProdutos =
          widget.produtos ?? CatalogoProdutosPadrao.produtosAtuais;
    }
    if (widget.categorias != oldWidget.categorias) {
      _catalogoCategorias =
          widget.categorias ?? CatalogoProdutosPadrao.categoriasAtuais;
    }
    if (widget.idsRecentes != oldWidget.idsRecentes) {
      _idsRecentes =
          widget.idsRecentes ?? CatalogoProdutosPadrao.idsRecentesAtuais;
    }
  }

  Future<void> _sincronizarCatalogoDaApi() async {
    if (_carregandoApi) return;
    setState(() {
      _carregandoApi = true;
      _erroSincronizacao = null;
    });

    try {
      final resultado = await AquisioRepository.instance.sincronizarCatalogo();
      if (!mounted) return;
      setState(() {
        _catalogoProdutos = resultado.produtos;
        _catalogoCategorias = resultado.categorias;
        _idsRecentes = CatalogoProdutosPadrao.idsRecentesAtuais;
        _carregandoApi = false;
      });
    } on AuthApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _carregandoApi = false;
        _erroSincronizacao = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _carregandoApi = false;
        _erroSincronizacao =
            'Não foi possível atualizar os produtos da API no momento.';
      });
    }
  }

  @override
  void dispose() {
    _buscaProdutoCtrl.dispose();
    _buscaCategoriaCtrl.dispose();
    super.dispose();
  }

  /// Produtos ativos filtrados pelo termo digitado e pela categoria escolhida.
  List<Produto> get _produtosFiltrados {
    final termo = _buscaProdutoCtrl.text.trim().toLowerCase();
    return _catalogoProdutos.where((produto) {
      // Apenas produtos ativos ficam disponíveis para novos pedidos.
      if (!produto.status) return false;

      if (_categoriaSelecionada != null &&
          produto.categoriaId != _categoriaSelecionada!.id) {
        return false;
      }

      if (termo.isEmpty) return true;

      final codigoMatch = produto.codigo.toLowerCase().contains(termo);
      final nomeMatch = produto.nome.toLowerCase().contains(termo);
      final descricaoMatch =
          (produto.descricao ?? '').toLowerCase().contains(termo);

      return codigoMatch || nomeMatch || descricaoMatch;
    }).toList();
  }

  /// Produtos solicitados recentemente (exibidos antes de digitar ou filtrar).
  List<Produto> get _produtosRecentes {
    final mapa = {
      for (final p in _catalogoProdutos)
        if (p.status) p.id: p,
    };
    return [
      for (final id in _idsRecentes)
        if (mapa.containsKey(id)) mapa[id]!,
    ];
  }

  /// Categorias ativas filtradas pelo termo digitado no nível aninhado.
  List<Categoria> get _categoriasFiltradas {
    final termo = _buscaCategoriaCtrl.text.trim().toLowerCase();
    return _catalogoCategorias.where((cat) {
      if (!cat.status) return false;
      if (termo.isEmpty) return true;
      return cat.nome.toLowerCase().contains(termo) ||
          cat.id.toString().contains(termo);
    }).toList();
  }

  void _abrirBuscaAninhadaCategoria() {
    setState(() {
      _buscaCategoriaCtrl.clear();
      _buscandoCategoria = true;
    });
  }

  void _voltarParaBuscaProdutos() {
    setState(() {
      _buscandoCategoria = false;
    });
  }

  void _selecionarCategoria(Categoria categoria) {
    setState(() {
      _categoriaSelecionada = categoria;
      _buscandoCategoria = false;
    });
  }

  void _limparFiltros() {
    setState(() {
      _buscaProdutoCtrl.clear();
      _categoriaSelecionada = null;
    });
  }

  void _selecionarProduto(Produto produto) {
    if (widget.aoSelecionarProduto != null) {
      widget.aoSelecionarProduto!(produto);
      return;
    }
    if (widget.modoSelecao) {
      Navigator.of(context).pop(produto);
    }
  }

  Widget _iconeSvg(String nomeArquivo, {double tamanho = 16, Color? cor}) {
    return SvgPicture.asset(
      'assets/icones/$nomeArquivo',
      width: tamanho,
      height: tamanho,
      fit: BoxFit.contain,
      colorFilter: cor != null ? ColorFilter.mode(cor, BlendMode.srcIn) : null,
    );
  }

  InputDecoration _decoracaoCampo({
    required String dica,
    Widget? prefixo,
    Widget? sufixo,
  }) {
    OutlineInputBorder borda(Color cor, [double largura = 1.0]) {
      return OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: cor, width: largura),
      );
    }

    return InputDecoration(
      hintText: dica,
      hintStyle: const TextStyle(fontSize: 13.5, color: CoresAquisio.dica),
      filled: true,
      fillColor: CoresAquisio.superficieCampo,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      prefixIcon: prefixo,
      suffixIcon: sufixo,
      enabledBorder: borda(CoresAquisio.bordaCampo),
      focusedBorder: borda(CoresAquisio.primaria, 1.8),
    );
  }

  @override
  Widget build(BuildContext context) {
    final conteudo = PopScope(
      canPop: !_buscandoCategoria,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _buscandoCategoria) {
          _voltarParaBuscaProdutos();
        }
      },
      child: _buscandoCategoria
          ? _construirNivelBuscaCategoria()
          : _construirNivelBuscaProdutos(),
    );

    if (widget.incorporada) {
      return conteudo;
    }

    return Scaffold(
      backgroundColor: CoresAquisio.fundo,
      appBar: AppBar(
        backgroundColor: CoresAquisio.superficie,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          tooltip: _buscandoCategoria
              ? 'Voltar para Busca de Produtos'
              : 'Fechar',
          onPressed: () {
            if (_buscandoCategoria) {
              _voltarParaBuscaProdutos();
            } else {
              Navigator.of(context).pop();
            }
          },
          icon: const Icon(
            Icons.arrow_back,
            size: 20,
            color: CoresAquisio.texto,
          ),
        ),
        titleSpacing: 0,
        title: Row(
          children: [
            _iconeSvg(
              _buscandoCategoria ? 'iconeCategorias.svg' : 'iconeLupa.svg',
              tamanho: 18,
              cor: CoresAquisio.primaria,
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                _buscandoCategoria ? 'Buscar Categoria' : 'Buscar Produto',
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontFamily: 'Montserrat',
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: CoresAquisio.texto,
                ),
              ),
            ),
            if (_buscandoCategoria) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: CoresAquisio.primariaClara,
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: CoresAquisio.infoBorda),
                ),
                child: const Text(
                  'Nível 2',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: CoresAquisio.primaria,
                  ),
                ),
              ),
            ],
          ],
        ),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, color: CoresAquisio.borda),
        ),
      ),
      body: FundoQuadriculado(child: conteudo),
    );
  }

  /// Constrói o Nível 1: busca de produtos com filtro aninhado de categoria
  /// e seção de produtos solicitados recentemente.
  Widget _construirNivelBuscaProdutos() {
    final possuiFiltroAtivo =
        _buscaProdutoCtrl.text.trim().isNotEmpty ||
        _categoriaSelecionada != null;
    final filtrados = _produtosFiltrados;
    final recentes = _produtosRecentes;

    return RefreshIndicator(
      color: CoresAquisio.primaria,
      onRefresh: _sincronizarCatalogoDaApi,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          if (widget.incorporada) ...[
            _cabecalhoAbaProdutos(),
            const SizedBox(height: 14),
          ],
          if (_carregandoApi) ...[
            const LinearProgressIndicator(
              minHeight: 3,
              color: CoresAquisio.primaria,
              backgroundColor: CoresAquisio.primariaClara,
            ),
            const SizedBox(height: 10),
          ],
          if (_erroSincronizacao != null) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: CoresAquisio.avisoFundo,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: CoresAquisio.avisoBorda),
              ),
              child: Row(
                children: [
                  _iconeSvg(
                    'iconeAlerta.svg',
                    tamanho: 16,
                    cor: CoresAquisio.aviso,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _erroSincronizacao!,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: CoresAquisio.aviso,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
          _painelFiltrosProdutos(possuiFiltroAtivo),
          const SizedBox(height: 14),
          if (!possuiFiltroAtivo && recentes.isNotEmpty) ...[
            _secaoRecentes(recentes),
            const SizedBox(height: 14),
          ],
          _painelResultadosProdutos(filtrados),
        ],
      ),
    );
  }

  Widget _cabecalhoAbaProdutos() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: CoresAquisio.superficie,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: CoresAquisio.borda),
        boxShadow: _sombraPainel,
      ),
      child: Row(
        children: [
          _iconeSvg(
            'iconeProdutos.svg',
            tamanho: 20,
            cor: CoresAquisio.primaria,
          ),
          const SizedBox(width: 10),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Catálogo de Produtos',
                  style: TextStyle(
                    fontFamily: 'Montserrat',
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: CoresAquisio.texto,
                  ),
                ),
                SizedBox(height: 2),
                Text(
                  'Consulta por código, nome, descrição e busca aninhada por categoria.',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: CoresAquisio.textoSuave,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            key: const Key('botao_atualizar_catalogo_produtos'),
            tooltip: 'Sincronizar com a API',
            onPressed: _carregandoApi ? null : _sincronizarCatalogoDaApi,
            icon: _iconeSvg(
              'iconeAtualizar.svg',
              tamanho: 18,
              cor: _carregandoApi ? CoresAquisio.dica : CoresAquisio.primaria,
            ),
          ),
        ],
      ),
    );
  }

  Widget _painelFiltrosProdutos(bool possuiFiltroAtivo) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: CoresAquisio.superficie,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: CoresAquisio.borda),
        boxShadow: _sombraPainel,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'FILTROS DE BUSCA',
                style: TextStyle(
                  fontFamily: 'Montserrat',
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.4,
                  color: CoresAquisio.textoSuave,
                ),
              ),
              if (possuiFiltroAtivo)
                InkWell(
                  key: const Key('botao_limpar_filtros_produto'),
                  onTap: _limparFiltros,
                  borderRadius: BorderRadius.circular(4),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 2,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _iconeSvg(
                          'iconeApagar.svg',
                          tamanho: 13,
                          cor: CoresAquisio.primaria,
                        ),
                        const SizedBox(width: 4),
                        const Text(
                          'Limpar filtros',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: CoresAquisio.primaria,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          const Text(
            'Pesquisar produto',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: CoresAquisio.textoSecundario,
            ),
          ),
          const SizedBox(height: 6),
          TextField(
            key: const Key('campo_busca_produto'),
            controller: _buscaProdutoCtrl,
            onChanged: (_) => setState(() {}),
            style: const TextStyle(fontSize: 13.5, color: CoresAquisio.texto),
            decoration: _decoracaoCampo(
              dica: 'Código, nome ou descrição...',
              prefixo: Padding(
                padding: const EdgeInsets.all(12),
                child: _iconeSvg(
                  'iconeLupa.svg',
                  tamanho: 16,
                  cor: CoresAquisio.textoSuave,
                ),
              ),
              sufixo: _buscaProdutoCtrl.text.isNotEmpty
                  ? IconButton(
                      onPressed: () => setState(() => _buscaProdutoCtrl.clear()),
                      icon: const Icon(
                        Icons.close,
                        size: 16,
                        color: CoresAquisio.textoSuave,
                      ),
                    )
                  : null,
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            'Categoria (busca aninhada)',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: CoresAquisio.textoSecundario,
            ),
          ),
          const SizedBox(height: 6),
          InkWell(
            key: const Key('botao_abrir_busca_categoria'),
            onTap: _abrirBuscaAninhadaCategoria,
            borderRadius: BorderRadius.circular(12),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
              decoration: BoxDecoration(
                color: CoresAquisio.superficieCampo,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: _categoriaSelecionada != null
                      ? CoresAquisio.primaria
                      : CoresAquisio.bordaCampo,
                ),
              ),
              child: Row(
                children: [
                  _iconeSvg(
                    'iconeCategorias.svg',
                    tamanho: 16,
                    cor: _categoriaSelecionada != null
                        ? CoresAquisio.primaria
                        : CoresAquisio.textoSuave,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _categoriaSelecionada?.nome ??
                          'Selecionar categoria em busca aninhada...',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: _categoriaSelecionada != null
                            ? FontWeight.w600
                            : FontWeight.w400,
                        color: _categoriaSelecionada != null
                            ? CoresAquisio.texto
                            : CoresAquisio.textoSuave,
                      ),
                    ),
                  ),
                  if (_categoriaSelecionada != null)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: InkWell(
                        onTap: () =>
                            setState(() => _categoriaSelecionada = null),
                        child: const Icon(
                          Icons.close,
                          size: 16,
                          color: CoresAquisio.textoSuave,
                        ),
                      ),
                    ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: CoresAquisio.superficieCampo,
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: CoresAquisio.borda),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _iconeSvg(
                          'iconeLupa.svg',
                          tamanho: 13,
                          cor: CoresAquisio.primaria,
                        ),
                        const SizedBox(width: 4),
                        const Text(
                          'Buscar',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: CoresAquisio.primaria,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _secaoRecentes(List<Produto> recentes) {
    return Container(
      decoration: BoxDecoration(
        color: CoresAquisio.superficie,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: CoresAquisio.borda),
        boxShadow: _sombraPainel,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            decoration: const BoxDecoration(
              color: CoresAquisio.superficieCampo,
              border: Border(bottom: BorderSide(color: CoresAquisio.borda)),
            ),
            child: const Text(
              'Solicitados Recentemente',
              style: TextStyle(
                fontFamily: 'Montserrat',
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: CoresAquisio.textoSecundario,
              ),
            ),
          ),
          for (var i = 0; i < recentes.length; i++) ...[
            if (i > 0) const Divider(height: 1, color: CoresAquisio.borda),
            _linhaProduto(recentes[i], destaqueRecente: true),
          ],
        ],
      ),
    );
  }

  Widget _painelResultadosProdutos(List<Produto> produtos) {
    return Container(
      decoration: BoxDecoration(
        color: CoresAquisio.superficie,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: CoresAquisio.borda),
        boxShadow: _sombraPainel,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            decoration: const BoxDecoration(
              color: CoresAquisio.superficieCampo,
              border: Border(bottom: BorderSide(color: CoresAquisio.borda)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Produtos Ativos no Catálogo',
                  style: TextStyle(
                    fontFamily: 'Montserrat',
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: CoresAquisio.textoSecundario,
                  ),
                ),
                Text(
                  '${produtos.length} registro(s)',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: CoresAquisio.textoSuave,
                  ),
                ),
              ],
            ),
          ),
          if (produtos.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(
                child: Text(
                  'Nenhum registro encontrado para os filtros informados.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    color: CoresAquisio.textoSuave,
                  ),
                ),
              ),
            )
          else
            for (var i = 0; i < produtos.length; i++) ...[
              if (i > 0) const Divider(height: 1, color: CoresAquisio.borda),
              _linhaProduto(produtos[i]),
            ],
        ],
      ),
    );
  }

  Widget _linhaProduto(Produto produto, {bool destaqueRecente = false}) {
    final podeClicar =
        widget.modoSelecao || widget.aoSelecionarProduto != null;

    return InkWell(
      key: Key(
        '${destaqueRecente ? "recente" : "produto"}_item_${produto.codigo}',
      ),
      onTap: podeClicar ? () => _selecionarProduto(produto) : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        produto.codigo,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: CoresAquisio.primaria,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 1.5,
                        ),
                        decoration: BoxDecoration(
                          color: CoresAquisio.superficieCampo,
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(color: CoresAquisio.borda),
                        ),
                        child: Text(
                          produto.unidadeSigla ?? 'UN',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: CoresAquisio.textoSecundario,
                          ),
                        ),
                      ),
                      if (produto.categoria != null)
                        Text(
                          produto.categoria!.nome,
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: CoresAquisio.textoSuave,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    produto.nome,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: CoresAquisio.texto,
                    ),
                  ),
                  if (produto.descricao != null &&
                      produto.descricao!.trim().isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      produto.descricao!,
                      style: const TextStyle(
                        fontSize: 12,
                        color: CoresAquisio.textoSuave,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (podeClicar) ...[
              const SizedBox(width: 10),
              OutlinedButton(
                onPressed: () => _selecionarProduto(produto),
                style: OutlinedButton.styleFrom(
                  foregroundColor: CoresAquisio.primaria,
                  side: const BorderSide(color: CoresAquisio.infoBorda),
                  backgroundColor: CoresAquisio.primariaClara,
                  minimumSize: const Size(0, 32),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                child: const Text(
                  'Selecionar',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// Constrói o Nível 2: busca aninhada de categorias (`LookupModal` nível 2).
  Widget _construirNivelBuscaCategoria() {
    final categorias = _categoriasFiltradas;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: CoresAquisio.superficie,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: CoresAquisio.borda),
            boxShadow: _sombraPainel,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  OutlinedButton.icon(
                    key: const Key('botao_voltar_busca_produto'),
                    onPressed: _voltarParaBuscaProdutos,
                    icon: const Icon(Icons.arrow_back, size: 15),
                    label: const Text('Voltar para Produtos'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: CoresAquisio.textoSecundario,
                      side: const BorderSide(color: CoresAquisio.bordaCampo),
                      minimumSize: const Size(0, 32),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: CoresAquisio.primariaClara,
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: CoresAquisio.infoBorda),
                    ),
                    child: const Text(
                      'Busca Aninhada · Nível 2',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: CoresAquisio.primaria,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              const Text(
                'Pesquisar categoria de produto',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: CoresAquisio.textoSecundario,
                ),
              ),
              const SizedBox(height: 6),
              TextField(
                key: const Key('campo_busca_categoria'),
                controller: _buscaCategoriaCtrl,
                onChanged: (_) => setState(() {}),
                style: const TextStyle(fontSize: 13.5, color: CoresAquisio.texto),
                decoration: _decoracaoCampo(
                  dica: 'Digite o nome da categoria...',
                  prefixo: Padding(
                    padding: const EdgeInsets.all(12),
                    child: _iconeSvg(
                      'iconeLupa.svg',
                      tamanho: 16,
                      cor: CoresAquisio.textoSuave,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Container(
          decoration: BoxDecoration(
            color: CoresAquisio.superficie,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: CoresAquisio.borda),
            boxShadow: _sombraPainel,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 11,
                ),
                decoration: const BoxDecoration(
                  color: CoresAquisio.superficieCampo,
                  border: Border(bottom: BorderSide(color: CoresAquisio.borda)),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Categorias Cadastradas',
                      style: TextStyle(
                        fontFamily: 'Montserrat',
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: CoresAquisio.textoSecundario,
                      ),
                    ),
                    Text(
                      '${categorias.length} categoria(s)',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: CoresAquisio.textoSuave,
                      ),
                    ),
                  ],
                ),
              ),
              if (categorias.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(
                    child: Text(
                      'Nenhuma categoria encontrada.',
                      style: TextStyle(
                        fontSize: 13,
                        color: CoresAquisio.textoSuave,
                      ),
                    ),
                  ),
                )
              else
                for (var i = 0; i < categorias.length; i++) ...[
                  if (i > 0) const Divider(height: 1, color: CoresAquisio.borda),
                  InkWell(
                    key: Key('categoria_item_${categorias[i].id}'),
                    onTap: () => _selecionarCategoria(categorias[i]),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      child: Row(
                        children: [
                          Text(
                            'CAT-${categorias[i].id.toString().padLeft(2, '0')}',
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: CoresAquisio.primaria,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              categorias[i].nome,
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                                color: CoresAquisio.texto,
                              ),
                            ),
                          ),
                          const Text(
                            'Selecionar',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: CoresAquisio.primaria,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
            ],
          ),
        ),
      ],
    );
  }
}

