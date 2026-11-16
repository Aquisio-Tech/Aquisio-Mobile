import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../model/sessao.dart';
import '../../model/solicitacao.dart';
import '../tema/cores.dart';
import '../widgets/fundo_quadriculado.dart';
import 'tela_detalhe_solicitacao.dart';
import 'tela_formulario_solicitacao.dart';

/// Tela de listagem, consulta e filtragem de solicitações de compra do departamento.
///
/// Segue a estrutura e funcionalidades da tela `Solicitacoes/Listagem/index.tsx`
/// da versão web:
/// - Filtro por status (`aberto`, `autorizado`, `concluido`, `cancelado`, `aguardando_envio`);
/// - Pesquisa textual rápida por número (`SOL #...`), justificativa ou solicitante;
/// - Limpeza de filtros com `iconeApagar.svg`;
/// - Abertura de detalhes e acompanhamento em `TelaDetalheSolicitacao`;
/// - Atalho para novo cadastro em `TelaFormularioSolicitacao`.
class TelaSolicitacoes extends StatefulWidget {
  const TelaSolicitacoes({
    super.key,
    required this.sessao,
    required this.solicitacoes,
    this.statusInicial,
    this.incorporada = false,
    this.semConexao = false,
    this.aoAtualizarLista,
  });

  /// Dados da sessão e departamento autenticado.
  final Sessao sessao;

  /// Lista de solicitações gerenciadas localmente.
  final List<Solicitacao> solicitacoes;

  /// Filtro de status pré-selecionado (ex.: vindo de atalhos da tela inicial).
  final String? statusInicial;

  /// Quando `true`, omite a AppBar padrão (para uso na aba do menu de navegação).
  final bool incorporada;

  /// Indica se o dispositivo opera em modo offline.
  final bool semConexao;

  /// Notifica a tela pai quando uma solicitação é criada, editada ou cancelada.
  final ValueChanged<List<Solicitacao>>? aoAtualizarLista;

  @override
  State<TelaSolicitacoes> createState() => _TelaSolicitacoesState();
}

class _TelaSolicitacoesState extends State<TelaSolicitacoes> {
  final _buscaCtrl = TextEditingController();
  String? _statusFiltro;
  late List<Solicitacao> _lista;

  @override
  void initState() {
    super.initState();
    _lista = List<Solicitacao>.from(widget.solicitacoes);
    _statusFiltro = widget.statusInicial;
  }

  @override
  void didUpdateWidget(covariant TelaSolicitacoes oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.solicitacoes != widget.solicitacoes) {
      _lista = List<Solicitacao>.from(widget.solicitacoes);
    }
    if (oldWidget.statusInicial != widget.statusInicial) {
      _statusFiltro = widget.statusInicial;
    }
  }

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

  String _formatarData(DateTime data) {
    final d = data.day.toString().padLeft(2, '0');
    final m = data.month.toString().padLeft(2, '0');
    final a = data.year.toString();
    return '$d/$m/$a';
  }

  Widget _pilulaStatus(String status) {
    final (rotulo, fundo, borda, texto) = switch (status) {
      'autorizado' => (
        'Autorizada',
        CoresAquisio.sucessoFundo,
        CoresAquisio.sucessoBorda,
        CoresAquisio.sucesso,
      ),
      'concluido' => (
        'Concluída',
        CoresAquisio.superficieSuave,
        CoresAquisio.borda,
        CoresAquisio.textoSecundario,
      ),
      'cancelado' => (
        'Cancelada',
        CoresAquisio.erroFundo,
        CoresAquisio.erroBorda,
        CoresAquisio.erroTexto,
      ),
      'aguardando_envio' => (
        'Aguardando envio',
        CoresAquisio.avisoFundo,
        CoresAquisio.avisoBorda,
        CoresAquisio.aviso,
      ),
      _ => (
        'Aberta',
        CoresAquisio.primariaClara,
        CoresAquisio.infoBorda,
        CoresAquisio.primaria,
      ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: fundo,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: borda),
      ),
      child: Text(
        rotulo,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          color: texto,
        ),
      ),
    );
  }

  List<Solicitacao> get _solicitacoesFiltradas {
    final termo = _buscaCtrl.text.trim().toLowerCase();

    return _lista.where((sol) {
      if (_statusFiltro != null) {
        if (_statusFiltro == 'aguardando_envio') {
          if (!sol.pendenteSincronizacao) return false;
        } else if (sol.status != _statusFiltro) {
          return false;
        }
      }

      if (termo.isEmpty) return true;

      final numeroStr = sol.numero != null ? 'sol #${sol.numero}' : 'rascunho local';
      final numeroMatch = numeroStr.toLowerCase().contains(termo);
      final justificativaMatch = sol.justificativa.toLowerCase().contains(termo);
      final solicitanteMatch = sol.solicitanteNome.toLowerCase().contains(termo);

      return numeroMatch || justificativaMatch || solicitanteMatch;
    }).toList();
  }

  void _limparFiltros() {
    setState(() {
      _buscaCtrl.clear();
      _statusFiltro = null;
    });
  }

  (int, int) _calcularProximosIds() {
    final proximoIdLocal = _lista.isEmpty
        ? 1
        : (_lista
                  .map((s) => s.idLocal ?? 0)
                  .fold<int>(0, (a, b) => a > b ? a : b) +
              1);
    final maiorNumero = _lista
        .map((s) => s.numero ?? 100)
        .fold<int>(100, (a, b) => a > b ? a : b);
    return (proximoIdLocal, maiorNumero + 1);
  }

  Future<void> _abrirNovaSolicitacao() async {
    final (proximoIdLocal, proximoNumero) = _calcularProximosIds();

    final nova = await Navigator.of(context).push<Solicitacao>(
      MaterialPageRoute<Solicitacao>(
        builder: (_) => TelaFormularioSolicitacao(
          sessao: widget.sessao,
          semConexao: widget.semConexao,
          proximoIdLocal: proximoIdLocal,
          proximoNumeroServidor: proximoNumero,
        ),
      ),
    );

    if (nova == null || !mounted) return;

    setState(() {
      _lista.insert(0, nova);
      _statusFiltro = null;
    });
    widget.aoAtualizarLista?.call(_lista);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          nova.pendenteSincronizacao
              ? 'Solicitação salva localmente (aguardando envio).'
              : 'Solicitação SOL #${nova.numero} cadastrada com sucesso!',
        ),
        backgroundColor: nova.pendenteSincronizacao
            ? CoresAquisio.aviso
            : CoresAquisio.sucesso,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _abrirDetalhes(Solicitacao sol) async {
    final (proximoIdLocal, proximoNumero) = _calcularProximosIds();
    final resultado = await Navigator.of(context).push<Solicitacao>(
      MaterialPageRoute<Solicitacao>(
        builder: (_) => TelaDetalheSolicitacao(
          sessao: widget.sessao,
          solicitacao: sol,
          semConexao: widget.semConexao,
          proximoIdLocal: proximoIdLocal,
          proximoNumeroServidor: proximoNumero,
          aoAtualizarSolicitacao: (atualizada) {
            _atualizarItemNaLista(atualizada);
          },
        ),
      ),
    );

    if (resultado != null && mounted) {
      _atualizarItemNaLista(resultado);
    }
  }

  void _atualizarItemNaLista(Solicitacao atualizada) {
    setState(() {
      final index = _lista.indexWhere((item) {
        if (atualizada.idLocal != null && item.idLocal == atualizada.idLocal) {
          return true;
        }
        final idAtu = atualizada.idServidor ?? atualizada.numero;
        final idItem = item.idServidor ?? item.numero;
        if (idAtu != null && idItem == idAtu) {
          return true;
        }
        return false;
      });

      if (index >= 0) {
        _lista[index] = atualizada;
      } else {
        _lista.insert(0, atualizada);
      }
    });
    widget.aoAtualizarLista?.call(_lista);
  }

  @override
  Widget build(BuildContext context) {
    final conteudo = _construirConteudo();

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
              'iconeSolicitacoes.svg',
              tamanho: 18,
              cor: CoresAquisio.primaria,
            ),
            const SizedBox(width: 8),
            const Text(
              'Solicitações de Compra',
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
      body: FundoQuadriculado(child: conteudo),
    );
  }

  Widget _construirConteudo() {
    final filtradas = _solicitacoesFiltradas;
    final temFiltroAtivo = _buscaCtrl.text.isNotEmpty || _statusFiltro != null;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _painelCabecalhoETitulo(),
        const SizedBox(height: 14),
        _painelBuscaEFiltros(temFiltroAtivo),
        const SizedBox(height: 14),
        _listaDeSolicitacoes(filtradas),
      ],
    );
  }

  Widget _painelCabecalhoETitulo() {
    final nomeDepto = widget.sessao.departamentoNome ?? 'Operações';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: CoresAquisio.superficie,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: CoresAquisio.borda),
        boxShadow: const [
          BoxShadow(
            color: Color(0x080F172A),
            blurRadius: 10,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Solicitações do Departamento',
                  style: TextStyle(
                    fontFamily: 'Montserrat',
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: CoresAquisio.texto,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  'Gestão e acompanhamento de pedidos de compra • $nomeDepto',
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: CoresAquisio.textoSuave,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          FilledButton.icon(
            key: const Key('botao_adicionar_nova_solicitacao'),
            onPressed: _abrirNovaSolicitacao,
            icon: _iconeSvg(
              'iconeInserir.svg',
              tamanho: 14,
              cor: Colors.white,
            ),
            label: const Text(
              'Nova',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            style: FilledButton.styleFrom(
              backgroundColor: CoresAquisio.primaria,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _painelBuscaEFiltros(bool temFiltroAtivo) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: CoresAquisio.superficie,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: CoresAquisio.borda),
        boxShadow: const [
          BoxShadow(
            color: Color(0x080F172A),
            blurRadius: 10,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'FILTRAR SOLICITAÇÕES',
                style: TextStyle(
                  fontFamily: 'Montserrat',
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.4,
                  color: CoresAquisio.textoSuave,
                ),
              ),
              if (temFiltroAtivo)
                InkWell(
                  key: const Key('botao_limpar_filtros_solicitacoes'),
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
          TextField(
            key: const Key('campo_busca_solicitacao'),
            controller: _buscaCtrl,
            onChanged: (_) => setState(() {}),
            style: const TextStyle(fontSize: 13.5, color: CoresAquisio.texto),
            decoration: InputDecoration(
              hintText: 'Número, justificativa ou solicitante...',
              hintStyle: const TextStyle(fontSize: 13, color: CoresAquisio.dica),
              filled: true,
              fillColor: CoresAquisio.superficieCampo,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 12,
              ),
              prefixIcon: Padding(
                padding: const EdgeInsets.all(12),
                child: _iconeSvg(
                  'iconeLupa.svg',
                  tamanho: 16,
                  cor: CoresAquisio.textoSuave,
                ),
              ),
              suffixIcon: _buscaCtrl.text.isNotEmpty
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
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: CoresAquisio.bordaCampo),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(
                  color: CoresAquisio.primaria,
                  width: 1.8,
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _chipFiltroStatus(label: 'Todas', status: null),
                const SizedBox(width: 8),
                _chipFiltroStatus(label: 'Abertas', status: 'aberto'),
                const SizedBox(width: 8),
                _chipFiltroStatus(label: 'Autorizadas', status: 'autorizado'),
                const SizedBox(width: 8),
                _chipFiltroStatus(label: 'Concluídas', status: 'concluido'),
                const SizedBox(width: 8),
                _chipFiltroStatus(
                  label: 'Aguardando envio',
                  status: 'aguardando_envio',
                ),
                const SizedBox(width: 8),
                _chipFiltroStatus(label: 'Canceladas', status: 'cancelado'),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _chipFiltroStatus({required String label, required String? status}) {
    final selecionado = _statusFiltro == status;

    return ChoiceChip(
      label: Text(label),
      selected: selecionado,
      onSelected: (_) => setState(() => _statusFiltro = status),
      selectedColor: CoresAquisio.primariaClara,
      backgroundColor: CoresAquisio.superficieCampo,
      labelStyle: TextStyle(
        fontSize: 12,
        fontWeight: selecionado ? FontWeight.w700 : FontWeight.w500,
        color: selecionado ? CoresAquisio.primaria : CoresAquisio.textoSecundario,
      ),
      side: BorderSide(
        color: selecionado ? CoresAquisio.infoBorda : CoresAquisio.borda,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
    );
  }

  Widget _listaDeSolicitacoes(List<Solicitacao> lista) {
    if (lista.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(32),
        decoration: BoxDecoration(
          color: CoresAquisio.superficie,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: CoresAquisio.borda),
        ),
        child: Column(
          children: [
            _iconeSvg(
              'iconeSolicitacoes.svg',
              tamanho: 32,
              cor: CoresAquisio.textoSuave,
            ),
            const SizedBox(height: 12),
            const Text(
              'Nenhuma solicitação encontrada',
              style: TextStyle(
                fontFamily: 'Montserrat',
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: CoresAquisio.texto,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Tente ajustar os filtros ou pesquisar por outro termo.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                color: CoresAquisio.textoSuave,
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: CoresAquisio.superficie,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: CoresAquisio.borda),
        boxShadow: const [
          BoxShadow(
            color: Color(0x080F172A),
            blurRadius: 10,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        children: [
          for (var i = 0; i < lista.length; i++) ...[
            if (i > 0) const Divider(height: 1, color: CoresAquisio.borda),
            _cartaoItemSolicitacao(lista[i]),
          ],
        ],
      ),
    );
  }

  Widget _cartaoItemSolicitacao(Solicitacao sol) {
    final codigo = sol.numero != null ? 'SOL #${sol.numero}' : 'Rascunho local';
    final aguardaEnvio = sol.pendenteSincronizacao;
    final totalItens = sol.itens.length;

    return InkWell(
      key: Key('solicitacao_item_${sol.idLocal ?? sol.numero}'),
      onTap: () => _abrirDetalhes(sol),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  codigo,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: CoresAquisio.primaria,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '• ${_formatarData(sol.dataAbertura)}',
                  style: const TextStyle(
                    fontSize: 12,
                    color: CoresAquisio.textoSuave,
                  ),
                ),
                const Spacer(),
                _pilulaStatus(aguardaEnvio ? 'aguardando_envio' : sol.status),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              sol.justificativa,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: CoresAquisio.texto,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                _iconeSvg(
                  'iconeUsuario.svg',
                  tamanho: 13,
                  cor: CoresAquisio.textoSuave,
                ),
                const SizedBox(width: 5),
                Text(
                  sol.solicitanteNome,
                  style: const TextStyle(
                    fontSize: 12,
                    color: CoresAquisio.textoSecundario,
                  ),
                ),
                const Spacer(),
                Text(
                  '$totalItens item(ns)',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: CoresAquisio.textoSecundario,
                  ),
                ),
                const SizedBox(width: 4),
                const Icon(
                  Icons.chevron_right_rounded,
                  size: 16,
                  color: CoresAquisio.textoSuave,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

