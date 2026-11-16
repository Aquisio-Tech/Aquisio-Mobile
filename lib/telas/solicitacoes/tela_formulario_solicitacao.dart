import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../data/auth_api_client.dart';
import '../../model/produto.dart';
import '../../model/sessao.dart';
import '../../model/solicitacao.dart';
import '../../model/solicitacao_item.dart';
import '../../repository/aquisio_repository.dart';
import '../produtos/tela_busca_produtos.dart';
import '../tema/cores.dart';
import '../widgets/fundo_quadriculado.dart';

/// Tela de cadastro, edição e repetição de solicitação de compra.
///
/// - Preenche automaticamente o departamento e o solicitante a partir da sessão;
/// - Exige justificativa preenchida, ao menos 1 item e quantidade maior que zero;
/// - Permite adicionar, editar e excluir itens usando a busca de produtos;
/// - Permite repetir uma solicitação anterior copiando seus itens ativos e
///   avisando caso algum produto tenha sido inativado no catálogo;
/// - Registra como `aguardando_envio` quando salva sem conexão com a internet.
class TelaFormularioSolicitacao extends StatefulWidget {
  const TelaFormularioSolicitacao({
    super.key,
    required this.sessao,
    this.solicitacaoExistente,
    this.solicitacaoBaseRepeticao,
    this.semConexao = false,
    this.proximoIdLocal = 10,
    this.proximoNumeroServidor = 143,
  });

  /// Dados do usuário e departamento logado.
  final Sessao sessao;

  /// Solicitação aberta sendo editada (`null` quando for novo cadastro ou repetição).
  final Solicitacao? solicitacaoExistente;

  /// Solicitação anterior usada como base para a opção "Repetir solicitação".
  final Solicitacao? solicitacaoBaseRepeticao;

  /// Indica se o aparelho está sem internet no momento do salvamento.
  final bool semConexao;

  /// Próximo identificador local disponível no SQLite/memória.
  final int proximoIdLocal;

  /// Próximo número oficial gerado quando sincronizado online.
  final int proximoNumeroServidor;

  @override
  State<TelaFormularioSolicitacao> createState() =>
      _TelaFormularioSolicitacaoState();
}

class _TelaFormularioSolicitacaoState extends State<TelaFormularioSolicitacao> {
  late final TextEditingController _justificativaCtrl;
  late List<SolicitacaoItem> _itens;
  final List<String> _produtosInativosRemovidos = [];

  String? _erroJustificativa;
  String? _erroGeral;
  bool _salvando = false;

  static const _sombraPainel = [
    BoxShadow(color: Color(0x0D0F172A), blurRadius: 3, offset: Offset(0, 1)),
  ];

  bool get _modoEdicao => widget.solicitacaoExistente != null;
  bool get _modoRepeticao => widget.solicitacaoBaseRepeticao != null;

  @override
  void initState() {
    super.initState();
    final existente = widget.solicitacaoExistente;
    final baseRepeticao = widget.solicitacaoBaseRepeticao;

    if (existente != null) {
      _justificativaCtrl = TextEditingController(text: existente.justificativa);
      _itens = existente.itens
          .where((item) => item.status != 'cancelado')
          .toList();
    } else if (baseRepeticao != null) {
      _justificativaCtrl = TextEditingController(
        text: baseRepeticao.justificativa,
      );
      _itens = [];
      for (final item in baseRepeticao.itens) {
        final produtoCatalogo =
            CatalogoProdutosPadrao.buscarPorId(item.produtoId) ?? item.produto;
        if (produtoCatalogo != null && !produtoCatalogo.status) {
          _produtosInativosRemovidos.add(
            '${produtoCatalogo.codigo} — ${produtoCatalogo.nome}',
          );
          continue;
        }
        _itens.add(
          SolicitacaoItem(
            numeroItem: _itens.length + 1,
            produtoId: item.produtoId,
            quantidade: item.quantidade,
            observacao: item.observacao,
            status: 'aberto',
            produto: produtoCatalogo,
          ),
        );
      }
    } else {
      _justificativaCtrl = TextEditingController();
      _itens = [];
    }

    if (!widget.semConexao && !AquisioRepository.instance.modoTesteOffline) {
      AquisioRepository.instance.sincronizarCatalogo().ignore();
    }
  }

  @override
  void dispose() {
    _justificativaCtrl.dispose();
    super.dispose();
  }

  String _formatarData(DateTime data) {
    final d = data.day.toString().padLeft(2, '0');
    final m = data.month.toString().padLeft(2, '0');
    final a = data.year.toString();
    return '$d/$m/$a';
  }

  String _formatarQuantidade(double valor) {
    if (valor == valor.roundToDouble()) {
      return valor.toInt().toString();
    }
    return valor.toString().replaceAll('.', ',');
  }

  double get _volumeTotalPecas {
    var soma = 0.0;
    for (final item in _itens) {
      soma += item.quantidade;
    }
    return soma;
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

  InputDecoration _decoracaoCampo({required String dica, String? erro}) {
    OutlineInputBorder borda(Color cor, [double largura = 1.0]) {
      return OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: cor, width: largura),
      );
    }

    return InputDecoration(
      hintText: dica,
      hintStyle: const TextStyle(fontSize: 13.5, color: CoresAquisio.dica),
      errorText: erro,
      filled: true,
      fillColor: CoresAquisio.superficieCampo,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      enabledBorder: borda(CoresAquisio.bordaCampo),
      focusedBorder: borda(CoresAquisio.primaria, 1.8),
      errorBorder: borda(CoresAquisio.erro, 1.2),
      focusedErrorBorder: borda(CoresAquisio.erro, 1.8),
    );
  }

  /// Abre o modal de inclusão ou edição de item da solicitação (`SolicitacaoItemFormModal`).
  Future<void> _abrirFormularioItem({
    SolicitacaoItem? itemAtual,
    int? indiceEdicao,
  }) async {
    Produto? produtoSelecionado =
        itemAtual?.produto ??
        (itemAtual != null
            ? CatalogoProdutosPadrao.buscarPorId(itemAtual.produtoId)
            : null);

    final qtdCtrl = TextEditingController(
      text: itemAtual != null ? _formatarQuantidade(itemAtual.quantidade) : '1',
    );
    final obsCtrl = TextEditingController(text: itemAtual?.observacao ?? '');

    String? erroProduto;
    String? erroQuantidade;

    final itemSalvo = await showModalBottomSheet<SolicitacaoItem>(
      context: context,
      isScrollControlled: true,
      backgroundColor: CoresAquisio.superficie,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(8)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, atualizarModal) {
            Future<void> escolherProduto() async {
              final escolhido = await Navigator.of(ctx).push<Produto>(
                MaterialPageRoute<Produto>(
                  builder: (_) => const TelaBuscaProdutos(modoSelecao: true),
                ),
              );
              if (escolhido != null) {
                atualizarModal(() {
                  produtoSelecionado = escolhido;
                  erroProduto = null;
                });
              }
            }

            void confirmarItem() {
              final qtdTexto = qtdCtrl.text.trim().replaceAll(',', '.');
              final qtd = double.tryParse(qtdTexto);

              atualizarModal(() {
                erroProduto = produtoSelecionado == null
                    ? 'Selecione um produto ativo do catálogo'
                    : null;
                erroQuantidade = (qtd == null || qtd <= 0)
                    ? 'Informe uma quantidade maior que zero'
                    : null;
              });

              if (erroProduto != null || erroQuantidade != null) return;

              final prod = produtoSelecionado!;
              final novoItem = SolicitacaoItem(
                idLocal: itemAtual?.idLocal,
                solicitacaoId: itemAtual?.solicitacaoId,
                idServidor: itemAtual?.idServidor,
                numeroItem: indiceEdicao != null
                    ? indiceEdicao + 1
                    : _itens.length + 1,
                produtoId: prod.id,
                quantidade: qtd!,
                observacao: obsCtrl.text.trim().isEmpty
                    ? null
                    : obsCtrl.text.trim(),
                status: itemAtual?.status ?? 'aberto',
                produto: prod,
              );

              Navigator.of(ctx).pop(novoItem);
            }

            final paddingInferior = MediaQuery.of(ctx).viewInsets.bottom;

            return SafeArea(
              child: Padding(
                padding: EdgeInsets.fromLTRB(20, 16, 20, 20 + paddingInferior),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          _iconeSvg(
                            'iconeSolicitacoes.svg',
                            tamanho: 18,
                            cor: CoresAquisio.primaria,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              indiceEdicao != null
                                  ? 'Editar Item #${indiceEdicao + 1}'
                                  : 'Inserir Item na Solicitação',
                              style: const TextStyle(
                                fontFamily: 'Montserrat',
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: CoresAquisio.texto,
                              ),
                            ),
                          ),
                          IconButton(
                            onPressed: () => Navigator.of(ctx).pop(),
                            icon: const Icon(
                              Icons.close,
                              size: 18,
                              color: CoresAquisio.textoSuave,
                            ),
                          ),
                        ],
                      ),
                      const Divider(color: CoresAquisio.borda),
                      const SizedBox(height: 8),
                      const Text(
                        'Produto *',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: CoresAquisio.textoSecundario,
                        ),
                      ),
                      const SizedBox(height: 6),
                      InkWell(
                        key: const Key('botao_buscar_produto_modal'),
                        onTap: escolherProduto,
                        borderRadius: BorderRadius.circular(4),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 11,
                          ),
                          decoration: BoxDecoration(
                            color: CoresAquisio.superficie,
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(
                              color: erroProduto != null
                                  ? CoresAquisio.erro
                                  : CoresAquisio.bordaCampo,
                            ),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  produtoSelecionado != null
                                      ? '${produtoSelecionado!.codigo} — ${produtoSelecionado!.nome}'
                                      : 'Buscar produto cadastrado...',
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: produtoSelecionado != null
                                        ? FontWeight.w600
                                        : FontWeight.w400,
                                    color: produtoSelecionado != null
                                        ? CoresAquisio.texto
                                        : CoresAquisio.textoSuave,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              _iconeSvg(
                                'iconeLupa.svg',
                                tamanho: 16,
                                cor: CoresAquisio.primaria,
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (erroProduto != null) ...[
                        const SizedBox(height: 4),
                        Text(
                          erroProduto!,
                          style: const TextStyle(
                            fontSize: 12,
                            color: CoresAquisio.erro,
                          ),
                        ),
                      ],
                      const SizedBox(height: 12),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            flex: 2,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Quantidade *',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: CoresAquisio.textoSecundario,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                TextField(
                                  key: const Key('campo_quantidade_item'),
                                  controller: qtdCtrl,
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                        decimal: true,
                                      ),
                                  decoration: _decoracaoCampo(
                                    dica: '1',
                                    erro: erroQuantidade,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Unidade',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: CoresAquisio.textoSecundario,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Container(
                                  height: 40,
                                  alignment: Alignment.centerLeft,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                  ),
                                  decoration: BoxDecoration(
                                    color: CoresAquisio.superficieCampo,
                                    borderRadius: BorderRadius.circular(4),
                                    border: Border.all(
                                      color: CoresAquisio.borda,
                                    ),
                                  ),
                                  child: Text(
                                    produtoSelecionado?.unidadeSigla ?? 'UN',
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: CoresAquisio.textoSuave,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'Observação / Especificação Adicional',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: CoresAquisio.textoSecundario,
                        ),
                      ),
                      const SizedBox(height: 6),
                      TextField(
                        key: const Key('campo_observacao_item'),
                        controller: obsCtrl,
                        decoration: _decoracaoCampo(
                          dica: 'Ex: Urgência, marca de preferência ou detalhes técnicos...',
                        ),
                      ),
                      const SizedBox(height: 18),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          OutlinedButton(
                            onPressed: () => Navigator.of(ctx).pop(),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: CoresAquisio.textoSecundario,
                              side: const BorderSide(
                                color: CoresAquisio.bordaCampo,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(4),
                              ),
                            ),
                            child: const Text('Cancelar'),
                          ),
                          const SizedBox(width: 8),
                          FilledButton(
                            key: const Key('botao_salvar_item_modal'),
                            onPressed: confirmarItem,
                            style: FilledButton.styleFrom(
                              elevation: 0,
                              backgroundColor: CoresAquisio.primaria,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(4),
                              ),
                            ),
                            child: const Text('Salvar Item'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );

    if (itemSalvo == null || !mounted) return;

    setState(() {
      _erroGeral = null;
      if (indiceEdicao != null) {
        _itens[indiceEdicao] = itemSalvo;
      } else {
        _itens.add(itemSalvo);
      }
      _renumerarItens();
    });
  }

  void _renumerarItens() {
    _itens = [
      for (var i = 0; i < _itens.length; i++)
        SolicitacaoItem(
          idLocal: _itens[i].idLocal,
          solicitacaoId: _itens[i].solicitacaoId,
          idServidor: _itens[i].idServidor,
          numeroItem: i + 1,
          produtoId: _itens[i].produtoId,
          quantidade: _itens[i].quantidade,
          observacao: _itens[i].observacao,
          status: _itens[i].status,
          produto: _itens[i].produto,
        ),
    ];
  }

  /// Exibe o diálogo de confirmação de exclusão de item idêntico ao `ConfirmDialog` web.
  Future<void> _confirmarExclusaoItem(int indice) async {
    final item = _itens[indice];
    final nomeProd = item.produto?.nome ?? 'Item #${indice + 1}';
    final sigla = item.produto?.unidadeSigla ?? 'UN';

    final confirmar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: CoresAquisio.superficie,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        title: const Text(
          'Confirmar Exclusão de Item',
          style: TextStyle(
            fontFamily: 'Montserrat',
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: CoresAquisio.texto,
          ),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Tem certeza que deseja remover este item da solicitação? Esta ação não pode ser desfeita.',
              style: TextStyle(
                fontSize: 13,
                height: 1.45,
                color: CoresAquisio.textoSecundario,
              ),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: CoresAquisio.superficieCampo,
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: CoresAquisio.borda),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Produto: $nomeProd',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: CoresAquisio.texto,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Quantidade: ${_formatarQuantidade(item.quantidade)} $sigla',
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: CoresAquisio.textoSecundario,
                    ),
                  ),
                  if (item.observacao != null &&
                      item.observacao!.trim().isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      'Observação: ${item.observacao}',
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: CoresAquisio.textoSuave,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            key: const Key('botao_confirmar_exclusao_item'),
            onPressed: () => Navigator.of(ctx).pop(true),
            style: FilledButton.styleFrom(
              elevation: 0,
              backgroundColor: CoresAquisio.erro,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            child: const Text('Excluir Item'),
          ),
        ],
      ),
    );

    if (confirmar != true || !mounted) return;

    setState(() {
      _itens.removeAt(indice);
      _renumerarItens();
    });
  }

  Future<void> _salvarSolicitacao() async {
    if (_salvando) return;
    final justificativa = _justificativaCtrl.text.trim();
    setState(() {
      _erroJustificativa = justificativa.isEmpty ? 'Campo obrigatório' : null;
      _erroGeral = null;
    });

    if (_erroJustificativa != null) return;

    if (_itens.isEmpty) {
      setState(() {
        _erroGeral = 'Adicione pelo menos um item à solicitação.';
      });
      return;
    }

    for (var i = 0; i < _itens.length; i++) {
      if (_itens[i].quantidade <= 0) {
        setState(() {
          _erroGeral = 'Linha ${i + 1}: informe uma quantidade maior que zero.';
        });
        return;
      }
    }

    final existente = widget.solicitacaoExistente;
    final rascunhoLocal = Solicitacao(
      idLocal: existente?.idLocal ?? widget.proximoIdLocal,
      idServidor: existente?.idServidor,
      numero: existente?.numero,
      departamentoId:
          existente?.departamentoId ?? (widget.sessao.departamentoId ?? 1),
      solicitanteNome: existente?.solicitanteNome ?? widget.sessao.nome,
      justificativa: justificativa,
      status: existente?.status ?? 'aberto',
      dataAbertura: existente?.dataAbertura ?? DateTime.now(),
      situacaoEnvio: 'aguardando_envio',
      itens: _itens,
    );

    if (widget.semConexao || AquisioRepository.instance.modoTesteOffline) {
      final situacaoEnvio = widget.semConexao
          ? 'aguardando_envio'
          : 'sincronizado';
      final numeroOficial =
          existente?.numero ??
          (widget.semConexao ? null : widget.proximoNumeroServidor);

      final solicitacaoSalva = Solicitacao(
        idLocal: existente?.idLocal ?? widget.proximoIdLocal,
        idServidor: existente?.idServidor ?? numeroOficial,
        numero: numeroOficial,
        departamentoId:
            existente?.departamentoId ?? (widget.sessao.departamentoId ?? 1),
        solicitanteNome: existente?.solicitanteNome ?? widget.sessao.nome,
        justificativa: justificativa,
        status: existente?.status ?? 'aberto',
        dataAbertura: existente?.dataAbertura ?? DateTime.now(),
        situacaoEnvio: situacaoEnvio,
        itens: _itens,
      );

      Navigator.of(context).pop(solicitacaoSalva);
      return;
    }

    setState(() => _salvando = true);

    try {
      final Solicitacao confirmada;
      if (_modoEdicao && (existente?.idServidor ?? existente?.numero) != null) {
        final idServidor = (existente!.idServidor ?? existente.numero)!;
        confirmada = await AquisioRepository.instance.atualizarSolicitacao(
          idServidor,
          rascunhoLocal.toApiMap(usuarioSolicitanteId: widget.sessao.usuarioId),
          rascunho: rascunhoLocal,
        );
      } else {
        confirmada = await AquisioRepository.instance.criarSolicitacao(
          rascunhoLocal,
          usuarioSolicitanteId: widget.sessao.usuarioId,
        );
      }
      if (!mounted) return;
      Navigator.of(context).pop(confirmada);
    } on AuthApiException catch (e) {
      if (!mounted) return;
      if (e.semConexao) {
        Navigator.of(context).pop(rascunhoLocal);
        return;
      }
      setState(() {
        _salvando = false;
        _erroGeral = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _salvando = false;
        _erroGeral = 'Não foi possível salvar a solicitação no servidor.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final existente = widget.solicitacaoExistente;
    final codigoExibicao = existente != null
        ? (existente.numero != null
              ? 'SOL #${existente.numero}'
              : 'Rascunho local')
        : 'SOL-GERADO';
    final dataExibicao = _formatarData(
      existente?.dataAbertura ?? DateTime.now(),
    );
    final deptoExibicao = widget.sessao.departamentoCodigo != null
        ? '${widget.sessao.departamentoCodigo} — ${widget.sessao.departamentoNome ?? "Operações"}'
        : (widget.sessao.departamentoNome ?? 'Operações');

    return Scaffold(
      backgroundColor: CoresAquisio.fundo,
      appBar: AppBar(
        backgroundColor: CoresAquisio.superficie,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          onPressed: () => Navigator.of(context).pop(),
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
              'iconeSolicitacoes.svg',
              tamanho: 18,
              cor: CoresAquisio.primaria,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                _modoEdicao
                    ? 'Edição de Solicitação - $codigoExibicao'
                    : _modoRepeticao
                    ? 'Repetir Solicitação de Compra'
                    : 'Cadastro de Solicitação de Compra',
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontFamily: 'Montserrat',
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                  color: CoresAquisio.texto,
                ),
              ),
            ),
          ],
        ),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, color: CoresAquisio.borda),
        ),
      ),
      body: FundoQuadriculado(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (widget.semConexao) ...[
              _avisoModoOffline(),
              const SizedBox(height: 12),
            ],
            if (_produtosInativosRemovidos.isNotEmpty) ...[
              _avisoProdutosInativados(),
              const SizedBox(height: 12),
            ],
            _secaoDadosGerais(
              codigoExibicao: codigoExibicao,
              dataExibicao: dataExibicao,
              deptoExibicao: deptoExibicao,
            ),
            const SizedBox(height: 14),
            _secaoItensSolicitados(),
            if (_erroGeral != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: CoresAquisio.erroFundo,
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: CoresAquisio.erroBorda),
                ),
                child: Text(
                  _erroGeral!,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: CoresAquisio.erroTexto,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _salvando
                        ? null
                        : () => Navigator.of(context).pop(),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: CoresAquisio.textoSecundario,
                      backgroundColor: CoresAquisio.superficie,
                      side: const BorderSide(color: CoresAquisio.bordaCampo),
                      minimumSize: const Size(0, 42),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    child: const Text('Cancelar'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: FilledButton(
                    key: const Key('botao_salvar_solicitacao'),
                    onPressed: _salvando ? null : _salvarSolicitacao,
                    style: FilledButton.styleFrom(
                      elevation: 0,
                      backgroundColor: CoresAquisio.primaria,
                      minimumSize: const Size(0, 42),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    child: _salvando
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Text(
                            _modoEdicao
                                ? 'Salvar Alterações'
                                : 'Salvar Solicitação',
                          ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  Widget _avisoModoOffline() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: CoresAquisio.avisoFundo,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: CoresAquisio.avisoBorda),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _iconeSvg('iconeAlerta.svg', tamanho: 16, cor: CoresAquisio.aviso),
          const SizedBox(width: 8),
          const Expanded(
            child: Text(
              'Aparelho sem conexão. A solicitação será salva localmente como "Aguardando envio" e receberá o número oficial assim que sincronizar.',
              style: TextStyle(
                fontSize: 12,
                height: 1.4,
                fontWeight: FontWeight.w600,
                color: CoresAquisio.aviso,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _avisoProdutosInativados() {
    return Container(
      key: const Key('aviso_produtos_inativos_repeticao'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: CoresAquisio.avisoFundo,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: CoresAquisio.avisoBorda),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _iconeSvg(
                'iconeAlerta.svg',
                tamanho: 16,
                cor: CoresAquisio.aviso,
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Produto(s) inativado(s) não incluído(s) na repetição:',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: CoresAquisio.aviso,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          for (final prod in _produtosInativosRemovidos)
            Text(
              '• $prod',
              style: const TextStyle(
                fontSize: 12,
                color: CoresAquisio.textoSecundario,
              ),
            ),
        ],
      ),
    );
  }

  Widget _secaoDadosGerais({
    required String codigoExibicao,
    required String dataExibicao,
    required String deptoExibicao,
  }) {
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
              '1. Dados Gerais da Solicitação',
              style: TextStyle(
                fontFamily: 'Montserrat',
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: CoresAquisio.texto,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _campoSomenteLeitura('Código', codigoExibicao),
                    ),
                    const SizedBox(width: 10),
                    Expanded(child: _campoSomenteLeitura('Data', dataExibicao)),
                  ],
                ),
                const SizedBox(height: 10),
                _campoSomenteLeitura('Departamento *', deptoExibicao),
                const SizedBox(height: 10),
                _campoSomenteLeitura('Solicitante *', widget.sessao.nome),
                const SizedBox(height: 12),
                const Text(
                  'Justificativa *',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: CoresAquisio.textoSecundario,
                  ),
                ),
                const SizedBox(height: 6),
                TextField(
                  key: const Key('campo_justificativa_solicitacao'),
                  controller: _justificativaCtrl,
                  maxLines: 3,
                  onChanged: (_) {
                    if (_erroJustificativa != null) {
                      setState(() => _erroJustificativa = null);
                    }
                  },
                  decoration: _decoracaoCampo(
                    dica: 'Motivo da solicitação de compra...',
                    erro: _erroJustificativa,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _campoSomenteLeitura(String rotulo, String valor) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          rotulo,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: CoresAquisio.textoSuave,
          ),
        ),
        const SizedBox(height: 4),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          decoration: BoxDecoration(
            color: CoresAquisio.superficieCampo,
            borderRadius: BorderRadius.circular(4),
            border: Border.all(color: CoresAquisio.borda),
          ),
          child: Text(
            valor,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: CoresAquisio.textoSecundario,
            ),
          ),
        ),
      ],
    );
  }

  Widget _secaoItensSolicitados() {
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
                  '2. Itens Solicitados',
                  style: TextStyle(
                    fontFamily: 'Montserrat',
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: CoresAquisio.texto,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: CoresAquisio.primariaClara,
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: CoresAquisio.infoBorda),
                  ),
                  child: Text(
                    '${_itens.length} item(ns)',
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: CoresAquisio.primaria,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: CoresAquisio.superficieCampo,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: CoresAquisio.borda),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'TOTAL DE LINHAS',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: CoresAquisio.textoSuave,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${_itens.length} ${_itens.length == 1 ? "item" : "itens"}',
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                color: CoresAquisio.texto,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'VOLUME DE PEÇAS',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: CoresAquisio.textoSuave,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${_formatarQuantidade(_volumeTotalPecas)} unid.',
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                color: CoresAquisio.primaria,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton.icon(
                    key: const Key('botao_adicionar_item_solicitacao'),
                    onPressed: () => _abrirFormularioItem(),
                    icon: _iconeSvg(
                      'iconeInserir.svg',
                      tamanho: 14,
                      cor: Colors.white,
                    ),
                    label: const Text('Adicionar Item'),
                    style: FilledButton.styleFrom(
                      elevation: 0,
                      backgroundColor: CoresAquisio.primaria,
                      minimumSize: const Size(0, 36),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                if (_itens.isEmpty)
                  Container(
                    padding: const EdgeInsets.all(22),
                    decoration: BoxDecoration(
                      color: CoresAquisio.superficieCampo,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: CoresAquisio.borda),
                    ),
                    child: const Text(
                      'Nenhum item adicionado ainda. Toque em + Adicionar Item acima para incluir produtos.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: CoresAquisio.textoSuave,
                      ),
                    ),
                  )
                else
                  Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: CoresAquisio.borda),
                    ),
                    child: Column(
                      children: [
                        for (var i = 0; i < _itens.length; i++) ...[
                          if (i > 0)
                            const Divider(height: 1, color: CoresAquisio.borda),
                          _linhaItemSolicitado(i, _itens[i]),
                        ],
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _linhaItemSolicitado(int indice, SolicitacaoItem item) {
    final produto =
        item.produto ?? CatalogoProdutosPadrao.buscarPorId(item.produtoId);
    final codigo = produto?.codigo ?? 'ITEM-${item.numeroItem}';
    final nome = produto?.nome ?? 'Produto #${item.produtoId}';
    final sigla = produto?.unidadeSigla ?? 'UN';

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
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
                      '#${indice + 1} · $codigo',
                      style: const TextStyle(
                        fontSize: 12,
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
                        'Qtd: ${_formatarQuantidade(item.quantidade)} $sigla',
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: CoresAquisio.texto,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  nome,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: CoresAquisio.texto,
                  ),
                ),
                if (item.observacao != null &&
                    item.observacao!.trim().isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    'Obs: ${item.observacao}',
                    style: const TextStyle(
                      fontSize: 12,
                      color: CoresAquisio.textoSuave,
                    ),
                  ),
                ],
              ],
            ),
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                key: Key('botao_editar_item_$indice'),
                tooltip: 'Editar este item',
                onPressed: () =>
                    _abrirFormularioItem(itemAtual: item, indiceEdicao: indice),
                icon: _iconeSvg(
                  'iconeEditar.svg',
                  tamanho: 16,
                  cor: CoresAquisio.textoSecundario,
                ),
              ),
              IconButton(
                key: Key('botao_excluir_item_$indice'),
                tooltip: 'Excluir este item',
                onPressed: () => _confirmarExclusaoItem(indice),
                icon: _iconeSvg(
                  'iconeExcluir.svg',
                  tamanho: 16,
                  cor: CoresAquisio.erro,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
