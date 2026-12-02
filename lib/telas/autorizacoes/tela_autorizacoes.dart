import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../data/auth_api_client.dart';
import '../../model/ordem_compra.dart';
import '../../model/sessao.dart';
import '../../model/solicitacao.dart';
import '../../model/solicitacao_item.dart';
import '../../repository/aquisio_repository.dart';
import '../solicitacoes/tela_detalhe_solicitacao.dart';
import '../tema/cores.dart';
import '../widgets/fundo_quadriculado.dart';
import 'componentes_autorizacao.dart';
import 'tela_detalhe_ordem_compra.dart';

/// Abas superiores da Central de Autorizações.
enum AbaModuloAutorizacao { solicitacoes, ordensCompra }

/// Filtro de ação dentro da aba selecionada (autorizar vs retirar autorização).
enum FiltroAcaoAutorizacao { paraAutorizar, paraDesautorizar }

/// Tela da Central de Autorizações para Gerentes de Departamento e Gerentes de Compras.
///
/// Reúne de forma separada os fluxos de `Solicitacoes/Autorizacoes` e
/// `Compras/OrdensCompra/Autorizacoes`:
/// - Divide Solicitações e Ordens de Compra em duas abas superiores independentes;
/// - Em cada aba, permite alternar entre os filtros `Para autorizar` e `Para desautorizar`;
/// - Impede criar, editar ou repetir pedidos por meio da Central de Autorizações (`modoAutorizacao: true`).
class TelaAutorizacoes extends StatefulWidget {
  const TelaAutorizacoes({
    super.key,
    required this.sessao,
    required this.solicitacoes,
    required this.ordensCompra,
    this.abaInicial,
    this.incorporada = false,
    this.semConexao = false,
    this.aoAtualizarSolicitacao,
    this.aoAtualizarOrdem,
    this.aoRecarregar,
  });

  final Sessao sessao;
  final List<Solicitacao> solicitacoes;
  final List<OrdemCompra> ordensCompra;
  final AbaModuloAutorizacao? abaInicial;
  final bool incorporada;
  final bool semConexao;
  final ValueChanged<Solicitacao>? aoAtualizarSolicitacao;
  final ValueChanged<OrdemCompra>? aoAtualizarOrdem;
  final Future<void> Function()? aoRecarregar;

  @override
  State<TelaAutorizacoes> createState() => _TelaAutorizacoesState();
}

/// Estado da Central de Autorizações que controla abas, pesquisa textual e filtro de ação.
class _TelaAutorizacoesState extends State<TelaAutorizacoes> {
  /// Controlador do campo de busca compartilhado entre as abas.
  final _buscaCtrl = TextEditingController();

  /// Aba atualmente exibida (`solicitacoes` ou `ordensCompra`).
  late AbaModuloAutorizacao _abaAtiva;

  /// Filtro de ação selecionado (`paraAutorizar` ou `paraDesautorizar`).
  FiltroAcaoAutorizacao _filtroAcao = FiltroAcaoAutorizacao.paraAutorizar;

  /// Define a aba inicial respeitando as permissões da sessão.
  @override
  void initState() {
    super.initState();
    _abaAtiva = _resolverAbaPermitida(widget.abaInicial);
  }

  /// Atualiza a aba ativa quando a tela pai altera a sub-aba solicitada ou as permissões.
  @override
  void didUpdateWidget(covariant TelaAutorizacoes oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.abaInicial != null &&
        widget.abaInicial != oldWidget.abaInicial) {
      _abaAtiva = _resolverAbaPermitida(widget.abaInicial);
    } else {
      _abaAtiva = _resolverAbaPermitida(_abaAtiva);
    }
  }

  /// Retorna uma das abas visíveis ao usuário caso a preferência não seja permitida.
  AbaModuloAutorizacao _resolverAbaPermitida(AbaModuloAutorizacao? preferida) {
    final podeSol = widget.sessao.podeAutorizarSolicitacoes;
    final podeOc = widget.sessao.podeAutorizarOrdensCompra;
    if (preferida == AbaModuloAutorizacao.ordensCompra && podeOc) {
      return AbaModuloAutorizacao.ordensCompra;
    }
    if (preferida == AbaModuloAutorizacao.solicitacoes && podeSol) {
      return AbaModuloAutorizacao.solicitacoes;
    }
    if (podeSol) return AbaModuloAutorizacao.solicitacoes;
    return AbaModuloAutorizacao.ordensCompra;
  }

  /// Libera o controller do campo de busca ao fechar a tela.
  @override
  void dispose() {
    _buscaCtrl.dispose();
    super.dispose();
  }

  /// Renderiza um ícone SVG da pasta de assets com cor e tamanho configuráveis.
  Widget _iconeSvg(String nomeArquivo, {double tamanho = 16, Color? cor}) {
    return SvgPicture.asset(
      'assets/icones/$nomeArquivo',
      width: tamanho,
      height: tamanho,
      fit: BoxFit.contain,
      colorFilter: cor != null ? ColorFilter.mode(cor, BlendMode.srcIn) : null,
    );
  }

  /// Formata a data no padrão curto `dd/mm/aaaa`.
  String _formatarDataCurta(DateTime data) {
    final d = data.day.toString().padLeft(2, '0');
    final m = data.month.toString().padLeft(2, '0');
    final a = data.year.toString();
    return '$d/$m/$a';
  }

  /// Retorna o código oficial formatado ou `Rascunho local` quando ainda não sincronizado.
  String _codigoSolicitacao(Solicitacao s) =>
      s.codigoFormatado ?? 'Rascunho local';

  /// Filtra as solicitações visíveis na aba conforme busca textual e código formatado.
  bool _correspondeBuscaSolicitacao(Solicitacao s) {
    final termo = _buscaCtrl.text.trim().toLowerCase().replaceAll('#', '');
    if (termo.isEmpty) return true;
    final cod = _codigoSolicitacao(s).toLowerCase();
    return cod.contains(termo) ||
        (s.numero?.toString().contains(termo) ?? false) ||
        s.justificativa.toLowerCase().contains(termo) ||
        s.solicitanteNome.toLowerCase().contains(termo);
  }

  /// Filtra as ordens de compra conforme busca por número ou fornecedor.
  bool _correspondeBuscaOrdem(OrdemCompra oc) {
    final termo = _buscaCtrl.text.trim().toLowerCase().replaceAll('#', '');
    if (termo.isEmpty) return true;
    final cod = oc.codigoFormatado.toLowerCase();
    return cod.contains(termo) ||
        oc.numero.toString().contains(termo) ||
        oc.fornecedorNome.toLowerCase().contains(termo) ||
        oc.compradorNome.toLowerCase().contains(termo);
  }

  /// Solicitações abertas, já enviadas ao servidor e aptas para autorização do gestor.
  List<Solicitacao> get _solicitacoesParaAutorizar {
    final lista = widget.solicitacoes
        .where((s) => s.status == 'aberto' && !s.pendenteSincronizacao)
        .where(_correspondeBuscaSolicitacao)
        .toList()
      ..sort((a, b) => a.dataAbertura.compareTo(b.dataAbertura)); // Mais antigas primeiro (ordem de chegada).
    return lista;
  }

  /// Solicitações já autorizadas que ainda não entraram em cotação ou ordem.
  List<Solicitacao> get _solicitacoesParaDesautorizar {
    final lista = widget.solicitacoes
        .where((s) => solicitacaoPodeRetirarAutorizacao(s, widget.sessao))
        .where(_correspondeBuscaSolicitacao)
        .toList()
      ..sort((a, b) => b.dataAbertura.compareTo(a.dataAbertura)); // Mais recentes primeiro.
    return lista;
  }

  /// Ordens de compra em aberto aguardando autorização do gerente de compras.
  List<OrdemCompra> get _ordensParaAutorizar {
    return widget.ordensCompra
        .where((oc) => oc.podeAutorizar)
        .where(_correspondeBuscaOrdem)
        .toList();
  }

  /// Ordens de compra autorizadas que ainda permitem retirada de autorização.
  List<OrdemCompra> get _ordensParaDesautorizar {
    return widget.ordensCompra
        .where((oc) => oc.podeRetirarAutorizacao)
        .where(_correspondeBuscaOrdem)
        .toList();
  }

  /// Abre o detalhe da solicitação em modo autorização (somente leitura dos itens).
  Future<void> _abrirDetalhesSolicitacao(Solicitacao sol) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => TelaDetalheSolicitacao(
          sessao: widget.sessao,
          solicitacao: sol,
          semConexao: widget.semConexao,
          modoAutorizacao: true, // Impede criar, editar ou cancelar itens pelo fluxo de autorização.
          aoAtualizarSolicitacao: widget.aoAtualizarSolicitacao,
        ),
      ),
    );
  }

  /// Abre o detalhe da ordem de compra para análise e autorização.
  Future<void> _abrirDetalhesOrdemCompra(OrdemCompra oc) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => TelaDetalheOrdemCompra(
          sessao: widget.sessao,
          ordemCompra: oc,
          semConexao: widget.semConexao,
          aoAtualizarOrdem: widget.aoAtualizarOrdem,
        ),
      ),
    );
  }

  /// Autoriza a solicitação na API (exigindo conexão) e atualiza a lista na tela inicial.
  Future<void> _autorizarSolicitacao(Solicitacao sol) async {
    // Decisões de autorização nunca entram na fila offline para evitar divergência de estado.
    if (widget.semConexao) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('A autorização requer conexão ativa com a API.'),
          backgroundColor: CoresAquisio.aviso,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    // Monta uma cópia local já autorizada para atualizar a lista ao concluir.
    Solicitacao atualizada = Solicitacao(
      idLocal: sol.idLocal,
      idServidor: sol.idServidor,
      numero: sol.numero,
      departamentoId: sol.departamentoId,
      solicitanteNome: sol.solicitanteNome,
      justificativa: sol.justificativa,
      status: 'autorizado',
      dataAbertura: sol.dataAbertura,
      dataAutorizacao: DateTime.now(),
      autorizadoPor: widget.sessao.nome,
      situacaoEnvio: 'sincronizado',
      itens: [
        for (final item in sol.itens)
          item.status == 'aberto'
              ? SolicitacaoItem(
                  idLocal: item.idLocal,
                  solicitacaoId: item.solicitacaoId,
                  idServidor: item.idServidor,
                  numeroItem: item.numeroItem,
                  produtoId: item.produtoId,
                  quantidade: item.quantidade,
                  observacao: item.observacao,
                  status: 'autorizado',
                  produto: item.produto,
                )
              : item,
      ],
    );

    // Envia a autorização para o servidor com o gerente responsável.
    if (!AquisioRepository.instance.modoTesteOffline &&
        sol.idServidor != null) {
      try {
        atualizada = await AquisioRepository.instance.autorizarSolicitacao(
          sol,
          gerenteId: widget.sessao.usuarioId,
        );
      } on AuthApiException catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.message),
            backgroundColor: CoresAquisio.erro,
            behavior: SnackBarBehavior.floating,
          ),
        );
        return;
      }
    }

    // Atualiza a lista na tela principal e exibe confirmação.
    if (!mounted) return;
    widget.aoAtualizarSolicitacao?.call(atualizada);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Solicitação ${_codigoSolicitacao(atualizada)} autorizada!',
        ),
        backgroundColor: CoresAquisio.sucesso,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  /// Retira a autorização da solicitação caso não possua itens em cotação/ordem.
  Future<void> _retirarAutorizacaoSolicitacao(Solicitacao sol) async {
    if (widget.semConexao) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'A retirada de autorização requer conexão ativa com a API.',
          ),
          backgroundColor: CoresAquisio.aviso,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    // Monta uma cópia local voltando o status para 'aberto'.
    Solicitacao atualizada = Solicitacao(
      idLocal: sol.idLocal,
      idServidor: sol.idServidor,
      numero: sol.numero,
      departamentoId: sol.departamentoId,
      solicitanteNome: sol.solicitanteNome,
      justificativa: sol.justificativa,
      status: 'aberto',
      dataAbertura: sol.dataAbertura,
      situacaoEnvio: 'sincronizado',
      itens: [
        for (final item in sol.itens)
          item.status == 'autorizado' // Reverte para aberto apenas os itens que estavam autorizados.
              ? SolicitacaoItem(
                  idLocal: item.idLocal,
                  solicitacaoId: item.solicitacaoId,
                  idServidor: item.idServidor,
                  numeroItem: item.numeroItem,
                  produtoId: item.produtoId,
                  quantidade: item.quantidade,
                  observacao: item.observacao,
                  status: 'aberto',
                  produto: item.produto,
                )
              : item,
      ],
    );

    // Envia a alteração ao servidor limpando o gerente responsável e a data de autorização.
    if (!AquisioRepository.instance.modoTesteOffline &&
        sol.idServidor != null) {
      final idServidor = sol.idServidor!;
      try {
        atualizada = await AquisioRepository.instance.atualizarSolicitacao(
          idServidor,
          {
            'status': 'aberto',
            'gerente_responsavel_id': null,
            'data_autorizacao': null,
          },
          rascunho: atualizada,
        );
      } on AuthApiException catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.message),
            backgroundColor: CoresAquisio.erro,
            behavior: SnackBarBehavior.floating,
          ),
        );
        return;
      }
    }

    // Atualiza a lista na tela principal e informa a retirada da autorização.
    if (!mounted) return;
    widget.aoAtualizarSolicitacao?.call(atualizada);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Autorização da ${_codigoSolicitacao(atualizada)} retirada.',
        ),
        backgroundColor: CoresAquisio.aviso,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  /// Autoriza ou retira a autorização de uma ordem de compra.
  Future<void> _alternarAutorizacaoOrdem(
    OrdemCompra ordem,
    String novoStatus,
  ) async {
    // Exige conexão ativa; decisões sobre ordens de compra não entram na fila offline.
    if (widget.semConexao) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'A autorização de ordens de compra requer conexão com a API.',
          ),
          backgroundColor: CoresAquisio.aviso,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    OrdemCompra atualizada = OrdemCompra(
      id: ordem.id,
      numero: ordem.numero,
      fornecedorNome: ordem.fornecedorNome,
      compradorNome: ordem.compradorNome,
      dataEmissao: ordem.dataEmissao,
      valorTotal: ordem.valorTotal,
      status: novoStatus,
      dataAutorizacao: novoStatus == 'autorizado' ? DateTime.now() : null,
      itens: ordem.itens,
    );

    // Envia a alteração de status ao servidor quando fora do modo offline de teste.
    if (!AquisioRepository.instance.modoTesteOffline) {
      try {
        atualizada = await AquisioRepository.instance
            .atualizarStatusOrdemCompra(
              ordem,
              novoStatus: novoStatus,
              aprovadorId: widget.sessao.usuarioId,
            );
      } on AuthApiException catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.message),
            backgroundColor: CoresAquisio.erro,
            behavior: SnackBarBehavior.floating,
          ),
        );
        return;
      }
    }

    if (!mounted) return;
    widget.aoAtualizarOrdem?.call(atualizada);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          novoStatus == 'autorizado'
              ? 'Ordem de Compra ${atualizada.codigoFormatado} autorizada!'
              : 'Autorização da ${atualizada.codigoFormatado} retirada.',
        ),
        backgroundColor: novoStatus == 'autorizado'
            ? CoresAquisio.sucesso
            : CoresAquisio.aviso,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final podeSol = widget.sessao.podeAutorizarSolicitacoes;
    final podeOc = widget.sessao.podeAutorizarOrdensCompra;
    final ambasAlcadas = podeSol && podeOc;

    final solAutorizar = _solicitacoesParaAutorizar;
    final solDesautorizar = _solicitacoesParaDesautorizar;
    final ocAutorizar = _ordensParaAutorizar;
    final ocDesautorizar = _ordensParaDesautorizar;

    final naAbaSolicitacoes = _abaAtiva == AbaModuloAutorizacao.solicitacoes;
    final modoParaAutorizar =
        _filtroAcao == FiltroAcaoAutorizacao.paraAutorizar;

    final qtdAutorizarAtiva =
        naAbaSolicitacoes ? solAutorizar.length : ocAutorizar.length;
    final qtdDesautorizarAtiva =
        naAbaSolicitacoes ? solDesautorizar.length : ocDesautorizar.length;

    final solicitacoesVisiveis =
        modoParaAutorizar ? solAutorizar : solDesautorizar;
    final ordensVisiveis = modoParaAutorizar ? ocAutorizar : ocDesautorizar;

    final corpo = RefreshIndicator(
      color: CoresAquisio.primaria,
      onRefresh: () async => await widget.aoRecarregar?.call(),
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _cartaoCabecalho(),
            // Exibe as abas superiores somente quando o usuário pode autorizar os dois módulos.
            if (ambasAlcadas) ...[
              const SizedBox(height: 12),
              _barraAbasSuperiores(
                pendentesSolicitacoes: solAutorizar.length,
                pendentesOrdens: ocAutorizar.length,
              ),
            ],
            const SizedBox(height: 12),
            _campoPesquisa(),
            const SizedBox(height: 10),
            _filtrosAcao(
              totalParaAutorizar: qtdAutorizarAtiva,
              totalParaDesautorizar: qtdDesautorizarAtiva,
            ),
            const SizedBox(height: 16),
            if (naAbaSolicitacoes && podeSol) ...[
              _tituloSecao(
                icone: 'iconeAutorizarSol.svg',
                titulo: modoParaAutorizar
                    ? 'Solicitações para Autorizar'
                    : 'Solicitações para Desautorizar',
                quantidade: solicitacoesVisiveis.length,
              ),
              const SizedBox(height: 8),
              if (solicitacoesVisiveis.isEmpty)
                _estadoVazio(
                  modoParaAutorizar
                      ? 'Nenhuma solicitação aberta aguardando autorização.'
                      : 'Nenhuma solicitação autorizada disponível para retirar autorização.',
                )
              else
                for (final sol in solicitacoesVisiveis) _cartaoSolicitacao(sol),
            ] else if (!naAbaSolicitacoes && podeOc) ...[
              _tituloSecao(
                icone: 'iconeOrdensCompra.svg',
                titulo: modoParaAutorizar
                    ? 'Ordens de Compra para Autorizar'
                    : 'Ordens de Compra para Desautorizar',
                quantidade: ordensVisiveis.length,
              ),
              const SizedBox(height: 8),
              if (ordensVisiveis.isEmpty)
                _estadoVazio(
                  modoParaAutorizar
                      ? 'Nenhuma ordem de compra aberta aguardando autorização.'
                      : 'Nenhuma ordem de compra autorizada disponível para retirar autorização.',
                )
              else
                for (final oc in ordensVisiveis) _cartaoOrdemCompra(oc),
            ],
          ],
        ),
      ),
    );

    // Quando incorporada na navegação por abas, dispensa barra superior própria.
    if (widget.incorporada) {
      return corpo;
    }

    return Scaffold(
      backgroundColor: CoresAquisio.fundo,
      appBar: AppBar(
        backgroundColor: CoresAquisio.superficie,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          onPressed: () => Navigator.of(context).pop(),
          icon: const Icon(
            Icons.arrow_back_rounded,
            color: CoresAquisio.texto,
          ),
        ),
        titleSpacing: 0,
        title: Row(
          children: [
            _iconeSvg(
              'iconeAutorizarSol.svg',
              tamanho: 18,
              cor: CoresAquisio.primaria,
            ),
            const SizedBox(width: 8),
            const Text(
              'Autorizações',
              style: TextStyle(
                fontFamily: 'Montserrat',
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: CoresAquisio.texto,
              ),
            ),
          ],
        ),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, color: CoresAquisio.borda),
        ),
      ),
      body: FundoQuadriculado(child: corpo),
    );
  }

  /// Cabeçalho informativo da Central de Autorizações.
  Widget _cartaoCabecalho() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: CoresAquisio.superficie,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: CoresAquisio.borda),
      ),
      child: Row(
        children: [
          _iconeSvg(
            'iconeAutorizarSol.svg',
            tamanho: 20,
            cor: CoresAquisio.primaria,
          ),
          const SizedBox(width: 10),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Central de Autorizações',
                  style: TextStyle(
                    fontFamily: 'Montserrat',
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: CoresAquisio.texto,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Barra superior para alternar entre as abas Solicitações e Ordens de Compra.
  Widget _barraAbasSuperiores({
    required int pendentesSolicitacoes,
    required int pendentesOrdens,
  }) {
    Widget itemAba({
      required Key chave,
      required AbaModuloAutorizacao valor,
      required String icone,
      required String rotulo,
      required int pendentes,
    }) {
      final selecionada = _abaAtiva == valor;
      return Expanded(
        child: InkWell(
          key: chave,
          borderRadius: BorderRadius.circular(10),
          onTap: () => setState(() => _abaAtiva = valor),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
            decoration: BoxDecoration(
              color: selecionada
                  ? CoresAquisio.primaria
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _iconeSvg(
                  icone,
                  tamanho: 15,
                  cor: selecionada
                      ? Colors.white
                      : CoresAquisio.textoSecundario,
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    rotulo,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: selecionada
                          ? Colors.white
                          : CoresAquisio.textoSecundario,
                    ),
                  ),
                ),
                const SizedBox(width: 5),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 1.5,
                  ),
                  decoration: BoxDecoration(
                    color: selecionada
                        ? Colors.white.withValues(alpha: 0.22)
                        : CoresAquisio.superficieSuave,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '$pendentes',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: selecionada
                          ? Colors.white
                          : CoresAquisio.textoSecundario,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: CoresAquisio.superficie,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: CoresAquisio.borda),
      ),
      child: Row(
        children: [
          itemAba(
            chave: const Key('aba_autorizacao_solicitacoes'),
            valor: AbaModuloAutorizacao.solicitacoes,
            icone: 'iconeAutorizarSol.svg',
            rotulo: 'Solicitações',
            pendentes: pendentesSolicitacoes,
          ),
          const SizedBox(width: 4),
          itemAba(
            chave: const Key('aba_autorizacao_ordens_compra'),
            valor: AbaModuloAutorizacao.ordensCompra,
            icone: 'iconeAutorizarOC.svg',
            rotulo: 'Ordens de Compra',
            pendentes: pendentesOrdens,
          ),
        ],
      ),
    );
  }

  /// Campo de busca textual para filtrar solicitações ou ordens de compra.
  Widget _campoPesquisa() {
    // Adapta o texto de exemplo do campo ao módulo ativo.
    final possuiTexto = _buscaCtrl.text.trim().isNotEmpty;
    final dica = _abaAtiva == AbaModuloAutorizacao.solicitacoes
        ? 'Filtrar solicitação por número, justificativa ou solicitante...'
        : 'Filtrar ordem por número, fornecedor ou comprador...';
    return TextField(
      key: const Key('campo_busca_autorizacoes'),
      controller: _buscaCtrl,
      onChanged: (_) => setState(() {}),
      decoration: InputDecoration(
        hintText: dica,
        hintStyle: const TextStyle(fontSize: 13, color: CoresAquisio.dica),
        prefixIcon: Padding(
          padding: const EdgeInsets.all(12),
          child: _iconeSvg(
            'iconeLupa.svg',
            tamanho: 16,
            cor: CoresAquisio.textoSuave,
          ),
        ),
        suffixIcon: possuiTexto
            ? IconButton(
                tooltip: 'Limpar filtro',
                onPressed: () => setState(() => _buscaCtrl.clear()),
                icon: _iconeSvg(
                  'iconeApagar.svg',
                  tamanho: 16,
                  cor: CoresAquisio.textoSuave,
                ),
              )
            : null,
        filled: true,
        fillColor: CoresAquisio.superficie,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 12,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: CoresAquisio.borda),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(
            color: CoresAquisio.primaria,
            width: 1.4,
          ),
        ),
      ),
    );
  }

  /// Filtros entre itens pendentes de autorização e já autorizados.
  Widget _filtrosAcao({
    required int totalParaAutorizar,
    required int totalParaDesautorizar,
  }) {
    Widget chip({
      required Key chave,
      required String rotulo,
      required FiltroAcaoAutorizacao valor,
    }) {
      final selecionado = _filtroAcao == valor;
      return ChoiceChip(
        key: chave,
        label: Text(rotulo),
        selected: selecionado,
        onSelected: (_) => setState(() => _filtroAcao = valor),
        selectedColor: CoresAquisio.primariaClara,
        backgroundColor: CoresAquisio.superficie,
        labelStyle: TextStyle(
          fontSize: 12.5,
          fontWeight: selecionado ? FontWeight.w700 : FontWeight.w500,
          color: selecionado
              ? CoresAquisio.primaria
              : CoresAquisio.textoSecundario,
        ),
        side: BorderSide(
          color: selecionado ? CoresAquisio.primaria : CoresAquisio.borda,
        ),
        showCheckmark: false,
      );
    }

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          chip(
            chave: const Key('filtro_acao_autorizar'),
            rotulo: 'Para autorizar ($totalParaAutorizar)',
            valor: FiltroAcaoAutorizacao.paraAutorizar,
          ),
          const SizedBox(width: 8),
          chip(
            chave: const Key('filtro_acao_desautorizar'),
            rotulo: 'Para desautorizar ($totalParaDesautorizar)',
            valor: FiltroAcaoAutorizacao.paraDesautorizar,
          ),
        ],
      ),
    );
  }

  /// Título de seção com contador de itens exibido acima das listas.
  Widget _tituloSecao({
    required String icone,
    required String titulo,
    required int quantidade,
  }) {
    return Row(
      children: [
        _iconeSvg(icone, tamanho: 16, cor: CoresAquisio.primaria),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            titulo,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontFamily: 'Montserrat',
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: CoresAquisio.texto,
            ),
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(
            color: CoresAquisio.primariaClara,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: CoresAquisio.infoBorda),
          ),
          child: Text(
            '$quantidade',
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: CoresAquisio.primaria,
            ),
          ),
        ),
      ],
    );
  }

  /// Mensagem padrão exibida quando não há registros para o filtro atual.
  Widget _estadoVazio(String mensagem) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: CoresAquisio.superficie,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: CoresAquisio.borda),
      ),
      child: Text(
        mensagem,
        style: const TextStyle(fontSize: 13, color: CoresAquisio.textoSuave),
      ),
    );
  }

  /// Cartão de solicitação com resumo, ações rápidas de autorização e acesso aos detalhes.
  Widget _cartaoSolicitacao(Solicitacao sol) {
    final codigo = _codigoSolicitacao(sol);
    final idChave = sol.numero ?? sol.idServidor;
    final aberta = sol.status == 'aberto';
    final podeDesautorizar =
        solicitacaoPodeRetirarAutorizacao(sol, widget.sessao);

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: CoresAquisio.superficie,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: CoresAquisio.borda),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      codigo,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: CoresAquisio.primaria,
                      ),
                    ),
                    Text(
                      '• ${_formatarDataCurta(sol.dataAbertura)}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: CoresAquisio.textoSuave,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              PilulaStatusCompra(status: sol.status),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            sol.justificativa,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: CoresAquisio.texto,
            ),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              _iconeSvg(
                'iconeUsuario.svg',
                tamanho: 13,
                cor: CoresAquisio.textoSuave,
              ),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  '${sol.solicitanteNome} • ${sol.itens.length} item(ns)',
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    color: CoresAquisio.textoSuave,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerRight,
            child: Wrap(
              alignment: WrapAlignment.end,
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton(
                  key: Key('botao_detalhes_sol_$idChave'),
                  onPressed: () => _abrirDetalhesSolicitacao(sol),
                  child: const Text('Detalhes'),
                ),
                if (aberta)
                  FilledButton(
                    key: Key('botao_autorizar_sol_$idChave'),
                    onPressed: () => _autorizarSolicitacao(sol),
                    style: FilledButton.styleFrom(
                      backgroundColor: CoresAquisio.sucesso,
                    ),
                    child: const Text('Autorizar'),
                  )
                else if (podeDesautorizar)
                  OutlinedButton(
                    key: Key('botao_retirar_autorizacao_sol_$idChave'),
                    onPressed: () => _retirarAutorizacaoSolicitacao(sol),
                    child: const Text('Retirar autorização'),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Cartão de ordem de compra com fornecedor, valor total e ações de autorização.
  Widget _cartaoOrdemCompra(OrdemCompra oc) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: CoresAquisio.superficie,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: CoresAquisio.borda),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      oc.codigoFormatado,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: CoresAquisio.primaria,
                      ),
                    ),
                    Text(
                      '• ${_formatarDataCurta(oc.dataEmissao)}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: CoresAquisio.textoSuave,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              PilulaStatusCompra(status: oc.status),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            oc.fornecedorNome,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: CoresAquisio.texto,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Comprador: ${oc.compradorNome} • Total: ${formatarMoedaPtBr(oc.valorTotal)}',
            style: const TextStyle(
              fontSize: 12,
              color: CoresAquisio.textoSuave,
            ),
          ),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerRight,
            child: Wrap(
              alignment: WrapAlignment.end,
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton(
                  key: Key('botao_detalhes_oc_${oc.numero}'),
                  onPressed: () => _abrirDetalhesOrdemCompra(oc),
                  child: const Text('Detalhes'),
                ),
                if (oc.podeAutorizar || oc.podeRetirarAutorizacao)
                  oc.podeAutorizar
                      ? FilledButton(
                          key: Key('botao_autorizar_oc_${oc.numero}'),
                          onPressed: () =>
                              _alternarAutorizacaoOrdem(oc, 'autorizado'),
                          style: FilledButton.styleFrom(
                            backgroundColor: CoresAquisio.sucesso,
                          ),
                          child: const Text('Autorizar OC'),
                        )
                      : OutlinedButton(
                          key: Key(
                            'botao_retirar_autorizacao_oc_${oc.numero}',
                          ),
                          onPressed: () =>
                              _alternarAutorizacaoOrdem(oc, 'aberto'),
                          child: const Text('Retirar autorização'),
                        ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
