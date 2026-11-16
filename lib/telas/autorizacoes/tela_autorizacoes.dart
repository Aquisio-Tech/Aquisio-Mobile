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

/// Filtro de seção na Central de Autorizações quando o gestor possui ambas as alçadas.
enum FiltroModuloAutorizacao { tudo, solicitacoes, ordensCompra }

/// Tela da Central de Autorizações para Gerentes de Departamento e Gerentes de Compras.
///
/// Reúne os fluxos de `Solicitacoes/Autorizacoes` e `Compras/OrdensCompra/Autorizacoes`:
/// - Gerente de departamento visualiza e autoriza/recusa solicitações abertas da equipe;
/// - Gerente de compras visualiza, analisa e autoriza/retira autorização de ordens de compra;
/// - Suporta abertura independente ou incorporada na aba do menu inferior (`incorporada: true`).
class TelaAutorizacoes extends StatefulWidget {
  const TelaAutorizacoes({
    super.key,
    required this.sessao,
    required this.solicitacoes,
    required this.ordensCompra,
    this.incorporada = false,
    this.semConexao = false,
    this.aoAtualizarSolicitacao,
    this.aoAtualizarOrdem,
    this.aoRecarregar,
  });

  final Sessao sessao;
  final List<Solicitacao> solicitacoes;
  final List<OrdemCompra> ordensCompra;
  final bool incorporada;
  final bool semConexao;
  final ValueChanged<Solicitacao>? aoAtualizarSolicitacao;
  final ValueChanged<OrdemCompra>? aoAtualizarOrdem;
  final Future<void> Function()? aoRecarregar;

  @override
  State<TelaAutorizacoes> createState() => _TelaAutorizacoesState();
}

class _TelaAutorizacoesState extends State<TelaAutorizacoes> {
  final _buscaCtrl = TextEditingController();
  FiltroModuloAutorizacao _filtroModulo = FiltroModuloAutorizacao.tudo;

  @override
  void dispose() {
    _buscaCtrl.dispose();
    super.dispose();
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

  String _formatarDataCurta(DateTime data) {
    final d = data.day.toString().padLeft(2, '0');
    final m = data.month.toString().padLeft(2, '0');
    final a = data.year.toString();
    return '$d/$m/$a';
  }

  List<Solicitacao> get _solicitacoesFiltradas {
    final termo = _buscaCtrl.text.trim().toLowerCase();
    final lista =
        widget.solicitacoes
            .where((s) => s.status == 'aberto' && !s.pendenteSincronizacao)
            .where((s) {
              if (termo.isEmpty) return true;
              final cod = 'sol #${s.numero ?? s.idServidor ?? ''}'.toLowerCase();
              return cod.contains(termo) ||
                  s.justificativa.toLowerCase().contains(termo) ||
                  s.solicitanteNome.toLowerCase().contains(termo);
            })
            .toList()
          ..sort((a, b) => a.dataAbertura.compareTo(b.dataAbertura));
    return lista;
  }

  List<OrdemCompra> get _ordensFiltradas {
    final termo = _buscaCtrl.text.trim().toLowerCase();
    return widget.ordensCompra.where((oc) {
      if (termo.isEmpty) return true;
      final cod = 'oc #${oc.numero}'.toLowerCase();
      return cod.contains(termo) ||
          oc.fornecedorNome.toLowerCase().contains(termo) ||
          oc.compradorNome.toLowerCase().contains(termo);
    }).toList();
  }

  Future<void> _abrirDetalhesSolicitacao(Solicitacao sol) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => TelaDetalheSolicitacao(
          sessao: widget.sessao,
          solicitacao: sol,
          semConexao: widget.semConexao,
          aoAtualizarSolicitacao: widget.aoAtualizarSolicitacao,
        ),
      ),
    );
  }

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

  Future<void> _autorizarSolicitacao(Solicitacao sol) async {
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
      itens: sol.itens,
    );

    if (!AquisioRepository.instance.modoTesteOffline &&
        (sol.idServidor ?? sol.numero) != null) {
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

    if (!mounted) return;
    widget.aoAtualizarSolicitacao?.call(atualizada);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Solicitação SOL #${atualizada.numero ?? atualizada.idServidor} autorizada!',
        ),
        backgroundColor: CoresAquisio.sucesso,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _recusarSolicitacao(Solicitacao sol) async {
    if (widget.semConexao) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('A recusa de solicitações requer conexão com a API.'),
          backgroundColor: CoresAquisio.aviso,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    final motivoCtrl = TextEditingController();
    String? erroMotivo;

    final confirmou = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, atualizar) => AlertDialog(
          backgroundColor: CoresAquisio.superficie,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          title: Text(
            'Recusar SOL #${sol.numero ?? sol.idServidor}',
            style: const TextStyle(
              fontFamily: 'Montserrat',
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: CoresAquisio.texto,
            ),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Informe o parecer/motivo da recusa (obrigatório):',
                style: TextStyle(
                  fontSize: 13,
                  color: CoresAquisio.textoSecundario,
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                key: const Key('campo_motivo_recusa_solicitacao'),
                controller: motivoCtrl,
                maxLines: 2,
                decoration: InputDecoration(
                  hintText: 'Motivo da recusa...',
                  errorText: erroMotivo,
                  filled: true,
                  fillColor: CoresAquisio.superficieCampo,
                  contentPadding: const EdgeInsets.all(12),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(
                      color: CoresAquisio.bordaCampo,
                    ),
                  ),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Voltar'),
            ),
            FilledButton(
              key: const Key('botao_confirmar_recusa_solicitacao'),
              onPressed: () {
                if (motivoCtrl.text.trim().isEmpty) {
                  atualizar(() => erroMotivo = 'Informe o motivo da recusa.');
                  return;
                }
                Navigator.of(ctx).pop(true);
              },
              style: FilledButton.styleFrom(backgroundColor: CoresAquisio.erro),
              child: const Text('Recusar'),
            ),
          ],
        ),
      ),
    );

    if (confirmou != true || !mounted) return;
    final motivo = motivoCtrl.text.trim();

    Solicitacao atualizada = Solicitacao(
      idLocal: sol.idLocal,
      idServidor: sol.idServidor,
      numero: sol.numero,
      departamentoId: sol.departamentoId,
      solicitanteNome: sol.solicitanteNome,
      justificativa: sol.justificativa,
      status: 'cancelado',
      dataAbertura: sol.dataAbertura,
      motivoCancelamento: motivo,
      situacaoEnvio: 'sincronizado',
      itens: [
        for (final item in sol.itens)
          SolicitacaoItem(
            idLocal: item.idLocal,
            solicitacaoId: item.solicitacaoId,
            idServidor: item.idServidor,
            numeroItem: item.numeroItem,
            produtoId: item.produtoId,
            quantidade: item.quantidade,
            observacao: item.observacao,
            status: 'cancelado',
            produto: item.produto,
          ),
      ],
    );

    if (!AquisioRepository.instance.modoTesteOffline &&
        (sol.idServidor ?? sol.numero) != null) {
      try {
        atualizada = await AquisioRepository.instance.cancelarSolicitacao(
          sol,
          motivo: motivo,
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
    widget.aoAtualizarSolicitacao?.call(atualizada);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Solicitação SOL #${atualizada.numero ?? atualizada.idServidor} recusada.',
        ),
        backgroundColor: CoresAquisio.erro,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _alternarAutorizacaoOrdem(
    OrdemCompra ordem,
    String novoStatus,
  ) async {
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
              ? 'Ordem de Compra OC #${atualizada.numero} autorizada!'
              : 'Autorização da OC #${atualizada.numero} retirada.',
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
    final ambasAlcadas =
        widget.sessao.podeAutorizarSolicitacoes &&
        widget.sessao.podeAutorizarOrdensCompra;
    final exibirSolicitacoes =
        widget.sessao.podeAutorizarSolicitacoes &&
        (_filtroModulo != FiltroModuloAutorizacao.ordensCompra);
    final exibirOrdens =
        widget.sessao.podeAutorizarOrdensCompra &&
        (_filtroModulo != FiltroModuloAutorizacao.solicitacoes);

    final solicitacoes = _solicitacoesFiltradas;
    final ordens = _ordensFiltradas;

    final corpo = RefreshIndicator(
      color: CoresAquisio.primaria,
      onRefresh: () async => await widget.aoRecarregar?.call(),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          _cartaoCabecalho(),
          const SizedBox(height: 12),
          _campoPesquisa(),
          if (ambasAlcadas) ...[
            const SizedBox(height: 10),
            _filtrosAlcadas(solicitacoes.length, ordens.length),
          ],
          if (exibirSolicitacoes) ...[
            const SizedBox(height: 16),
            _tituloSecao(
              icone: 'iconeAutorizarSol.svg',
              titulo: 'Solicitações Aguardando Autorização',
              quantidade: solicitacoes.length,
            ),
            const SizedBox(height: 8),
            if (solicitacoes.isEmpty)
              _estadoVazio(
                'Nenhuma solicitação aberta pendente de autorização.',
              )
            else
              for (final sol in solicitacoes) _cartaoSolicitacao(sol),
          ],
          if (exibirOrdens) ...[
            const SizedBox(height: 16),
            _tituloSecao(
              icone: 'iconeOrdensCompra.svg',
              titulo: 'Ordens de Compra',
              quantidade: ordens.length,
            ),
            const SizedBox(height: 8),
            if (ordens.isEmpty)
              _estadoVazio('Nenhuma ordem de compra disponível no momento.')
            else
              for (final oc in ordens) _cartaoOrdemCompra(oc),
          ],
        ],
      ),
    );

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
                SizedBox(height: 2),
                Text(
                  'Avaliação de solicitações abertas da equipe e liberação de ordens de compra antes do envio ao fornecedor.',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: CoresAquisio.textoSuave,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _campoPesquisa() {
    final possuiTexto = _buscaCtrl.text.trim().isNotEmpty;
    return TextField(
      key: const Key('campo_busca_autorizacoes'),
      controller: _buscaCtrl,
      onChanged: (_) => setState(() {}),
      decoration: InputDecoration(
        hintText: 'Filtrar por número, justificativa ou fornecedor...',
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

  Widget _filtrosAlcadas(int totalSol, int totalOc) {
    Widget chip(String rotulo, FiltroModuloAutorizacao valor) {
      final selecionado = _filtroModulo == valor;
      return ChoiceChip(
        label: Text(rotulo),
        selected: selecionado,
        onSelected: (_) => setState(() => _filtroModulo = valor),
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
          chip('Todas (${totalSol + totalOc})', FiltroModuloAutorizacao.tudo),
          const SizedBox(width: 8),
          chip('Solicitações ($totalSol)', FiltroModuloAutorizacao.solicitacoes),
          const SizedBox(width: 8),
          chip('Ordens de Compra ($totalOc)', FiltroModuloAutorizacao.ordensCompra),
        ],
      ),
    );
  }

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
            borderRadius: BorderRadius.circular(999),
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

  Widget _cartaoSolicitacao(Solicitacao sol) {
    final codigo = sol.numero ?? sol.idServidor;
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
            children: [
              Text(
                'SOL #$codigo',
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: CoresAquisio.primaria,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '• ${_formatarDataCurta(sol.dataAbertura)}',
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    color: CoresAquisio.textoSuave,
                  ),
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
                  onPressed: () => _abrirDetalhesSolicitacao(sol),
                  child: const Text('Detalhes'),
                ),
                TextButton(
                  key: Key('botao_recusar_sol_$codigo'),
                  onPressed: () => _recusarSolicitacao(sol),
                  style: TextButton.styleFrom(
                    foregroundColor: CoresAquisio.erro,
                  ),
                  child: const Text('Recusar'),
                ),
                FilledButton(
                  key: Key('botao_autorizar_sol_$codigo'),
                  onPressed: () => _autorizarSolicitacao(sol),
                  style: FilledButton.styleFrom(
                    backgroundColor: CoresAquisio.sucesso,
                  ),
                  child: const Text('Autorizar'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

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
            children: [
              Text(
                'OC #${oc.numero}',
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: CoresAquisio.primaria,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '• ${_formatarDataCurta(oc.dataEmissao)}',
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    color: CoresAquisio.textoSuave,
                  ),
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
