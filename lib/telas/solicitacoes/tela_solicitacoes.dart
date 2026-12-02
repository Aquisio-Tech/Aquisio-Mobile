import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../model/sessao.dart';
import '../../model/solicitacao.dart';
import '../autorizacoes/componentes_autorizacao.dart';
import '../tema/cores.dart';
import '../widgets/fundo_quadriculado.dart';
import 'tela_detalhe_solicitacao.dart';
import 'tela_formulario_solicitacao.dart';

/// Tela de listagem, consulta e filtragem de solicitações de compra do departamento.
///
/// Segue a estrutura e funcionalidades da tela `Solicitacoes/Listagem/index.tsx`
/// da versão web:
/// - Filtro por status (`aberto`, `autorizado`, `concluido`, `cancelado`, `aguardando_envio`);
/// - Pesquisa textual rápida por número (`SOL...`), justificativa ou solicitante;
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

/// Estado da listagem de solicitações com filtro por status e busca textual.
class _TelaSolicitacoesState extends State<TelaSolicitacoes> {
  /// Controlador do campo de busca (código, justificativa ou solicitante).
  final _buscaCtrl = TextEditingController();

  /// Status ativo no filtro por chip (`null` = todos).
  String? _statusFiltro;

  /// Cópia local das solicitações exibidas na tela.
  late List<Solicitacao> _lista;

  /// Inicializa a lista e aplica eventual filtro de status recebido.
  @override
  void initState() {
    super.initState();
    _lista = List<Solicitacao>.from(widget.solicitacoes);
    _statusFiltro = widget.statusInicial;
  }

  /// Sincroniza a lista local e o filtro quando os parâmetros da tela pai mudam.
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

  /// Renderiza um ícone SVG dos assets com tamanho e cor opcionais.
  Widget _iconeSvg(String nomeArquivo, {double tamanho = 16, Color? cor}) {
    return SvgPicture.asset(
      'assets/icones/$nomeArquivo',
      width: tamanho,
      height: tamanho,
      fit: BoxFit.contain,
      colorFilter: cor != null ? ColorFilter.mode(cor, BlendMode.srcIn) : null,
    );
  }

  /// Formata a data de abertura no padrão `dd/mm/aaaa`.
  String _formatarData(DateTime data) {
    final d = data.day.toString().padLeft(2, '0');
    final m = data.month.toString().padLeft(2, '0');
    final a = data.year.toString();
    return '$d/$m/$a';
  }

  /// Lista filtrada pelo status selecionado e pelo termo de busca.
  List<Solicitacao> get _solicitacoesFiltradas {
    final termo = _buscaCtrl.text.trim().toLowerCase();

    return _lista.where((sol) {
      // 'aguardando_envio' filtra rascunhos locais que aguardam sincronização.
      if (_statusFiltro != null) {
        if (_statusFiltro == 'aguardando_envio') {
          if (!sol.pendenteSincronizacao) return false;
        } else if (sol.status != _statusFiltro) {
          return false;
        }
      }

      if (termo.isEmpty) return true;

      // Rascunhos criados sem conexão usam 'Rascunho local' como termo pesquisável.
      final numeroStr = sol.codigoFormatado ?? 'Rascunho local';
      final numeroMatch =
          numeroStr.toLowerCase().contains(termo) ||
          (sol.numero?.toString().contains(termo) ?? false);
      final justificativaMatch = sol.justificativa.toLowerCase().contains(termo);
      final solicitanteMatch = sol.solicitanteNome.toLowerCase().contains(termo);

      return numeroMatch || justificativaMatch || solicitanteMatch;
    }).toList();
  }

  /// Limpa a busca textual e o filtro de status.
  void _limparFiltros() {
    setState(() {
      _buscaCtrl.clear();
      _statusFiltro = null;
    });
  }

  /// Calcula o próximo `idLocal` e a sugestão de número para novos rascunhos ou repetições.
  (int, int?) _calcularProximosIds() {
    final proximoIdLocal = _lista.isEmpty
        ? 1
        : (_lista
                  .map((s) => s.idLocal ?? 0)
                  .fold<int>(0, (a, b) => a > b ? a : b) +
              1);
    final numeros = _lista.map((s) => s.numero).whereType<int>();
    final proximoNumero = numeros.isEmpty
        ? null
        : numeros.reduce((a, b) => a > b ? a : b) + 1;
    return (proximoIdLocal, proximoNumero);
  }

  /// Abre o formulário para criar uma nova solicitação e insere o retorno no topo.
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

    // Insere a nova solicitação no topo e limpa o filtro de status para garantir visibilidade.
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
              : 'Solicitação ${nova.codigoFormatado ?? ''} cadastrada com sucesso!',
        ),
        backgroundColor: nova.pendenteSincronizacao
            ? CoresAquisio.aviso
            : CoresAquisio.sucesso,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  /// Abre os detalhes da solicitação selecionada e atualiza a lista quando houver alteração.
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

  /// Substitui a solicitação atualizada na lista ou a insere no topo.
  void _atualizarItemNaLista(Solicitacao atualizada) {
    // Identifica o registro por idLocal ou idServidor, pois rascunhos ainda não têm número.
    setState(() {
      final index = _lista.indexWhere((item) {
        if (atualizada.idLocal != null && item.idLocal == atualizada.idLocal) {
          return true;
        }
        final idAtu = atualizada.idServidor;
        final idItem = item.idServidor;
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

    // Quando incorporada na barra de abas, dispensa barra superior própria.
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

  /// Organiza cabeçalho, busca/filtros e a lista de solicitações.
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

  /// Cabeçalho da tela com departamento e botão para nova solicitação.
  Widget _painelCabecalhoETitulo() {
    final nomeDepto = widget.sessao.departamentoNome ?? 'Não informado';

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
                  nomeDepto,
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

  /// Painel com campo de busca textual e filtros por status.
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
                  borderRadius: BorderRadius.circular(8),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      minWidth: 48,
                      minHeight: 44,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 10,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _iconeSvg(
                            'iconeApagar.svg',
                            tamanho: 14,
                            cor: CoresAquisio.primaria,
                          ),
                          const SizedBox(width: 6),
                          const Text(
                            'Limpar filtros',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: CoresAquisio.primaria,
                            ),
                          ),
                        ],
                      ),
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

  /// Filtro clicável para selecionar um status específico.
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

  /// Lista das solicitações filtradas ou mensagem de estado vazio.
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

  /// Cartão resumido de uma solicitação na listagem.
  Widget _cartaoItemSolicitacao(Solicitacao sol) {
    final codigo = sol.codigoFormatado ?? 'Rascunho local';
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
                PilulaStatusCompra(
                  status: aguardaEnvio ? 'aguardando_envio' : sol.status,
                ),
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

