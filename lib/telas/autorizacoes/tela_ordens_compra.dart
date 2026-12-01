import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../model/ordem_compra.dart';
import '../../model/sessao.dart';
import '../tema/cores.dart';
import '../widgets/fundo_quadriculado.dart';
import 'componentes_autorizacao.dart';
import 'tela_detalhe_ordem_compra.dart';

/// Listagem e acompanhamento de Ordens de Compra para Compradores e Gerência de Compras.
///
/// Permite consultar o status de cada Ordem de Compra (Aberta, Autorizada, Enviada,
/// Parcial, Concluída, Cancelada) e abrir o detalhamento completo com itens, prazos e valores.
class TelaOrdensCompra extends StatefulWidget {
  const TelaOrdensCompra({
    super.key,
    required this.sessao,
    required this.ordensCompra,
    this.semConexao = false,
    this.aoAtualizarOrdem,
    this.aoRecarregar,
  });

  final Sessao sessao;
  final List<OrdemCompra> ordensCompra;
  final bool semConexao;
  final ValueChanged<OrdemCompra>? aoAtualizarOrdem;
  final Future<void> Function()? aoRecarregar;

  @override
  State<TelaOrdensCompra> createState() => _TelaOrdensCompraState();
}

/// Estado da listagem de ordens de compra com busca e filtro por status.
class _TelaOrdensCompraState extends State<TelaOrdensCompra> {
  /// Controlador do campo de busca (número, fornecedor ou comprador).
  final _buscaCtrl = TextEditingController();

  /// Status atualmente selecionado no filtro (`null` = todas).
  String? _statusFiltro;

  /// Opções fixas exibidas nos chips de filtro de status.
  static const _filtrosStatus = <(String?, String)>[
    (null, 'Todas'),
    ('aberto', 'Abertas'),
    ('autorizado', 'Autorizadas'),
    ('enviado', 'Enviadas'),
    ('concluido', 'Concluídas'),
  ];

  /// Libera o controller de busca ao fechar a listagem de ordens.
  @override
  void dispose() {
    _buscaCtrl.dispose();
    super.dispose();
  }

  /// Renderiza um ícone SVG da pasta de assets com cor e tamanho configuráveis.
  Widget _iconeSvg(String arquivo, {double tamanho = 16, Color? cor}) {
    return SvgPicture.asset(
      'assets/icones/$arquivo',
      width: tamanho,
      height: tamanho,
      fit: BoxFit.contain,
      colorFilter: cor != null ? ColorFilter.mode(cor, BlendMode.srcIn) : null,
    );
  }

  /// Ordens de compra filtradas por status selecionado e termo de busca.
  List<OrdemCompra> get _ordensFiltradas {
    // Remove '#' para permitir busca direta pelo código formatado (ex.: #OC20260001).
    final termo = _buscaCtrl.text.trim().toLowerCase().replaceAll('#', '');
    final lista = widget.ordensCompra.where((oc) {
      if (_statusFiltro != null && oc.status != _statusFiltro) {
        return false;
      }
      if (termo.isNotEmpty) {
        final matchNumero =
            oc.codigoFormatado.toLowerCase().contains(termo) ||
            oc.numero.toString().contains(termo);
        final matchFornecedor =
            oc.fornecedorNome.toLowerCase().contains(termo);
        final matchComprador =
            oc.compradorNome.toLowerCase().contains(termo);
        if (!matchNumero && !matchFornecedor && !matchComprador) {
          return false;
        }
      }
      return true;
    }).toList();

    lista.sort((a, b) => b.numero.compareTo(a.numero));
    return lista;
  }

  /// Formata a data de emissão no padrão `dd/mm/aaaa`.
  String _formatarDataCurta(DateTime data) {
    final d = data.day.toString().padLeft(2, '0');
    final m = data.month.toString().padLeft(2, '0');
    return '$d/$m/${data.year}';
  }

  /// Abre os detalhes da ordem de compra e propaga atualizações ao retornar.
  Future<void> _abrirDetalhes(OrdemCompra oc) async {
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

  /// Monta a tela de listagem de ordens de compra com busca e filtros de status.
  @override
  Widget build(BuildContext context) {
    final filtradas = _ordensFiltradas;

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
              'iconeOrdensCompra.svg',
              tamanho: 18,
              cor: CoresAquisio.primaria,
            ),
            const SizedBox(width: 8),
            const Text(
              'Ordens de Compra',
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
      body: FundoQuadriculado(
        child: RefreshIndicator(
          color: CoresAquisio.primaria,
          onRefresh: () async => await widget.aoRecarregar?.call(),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(16),
            children: [
              TextField(
                key: const Key('campo_busca_ordens_compra'),
                controller: _buscaCtrl,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintText: 'Buscar por nº OC, fornecedor ou comprador...',
                  hintStyle: const TextStyle(
                    fontSize: 13.5,
                    color: CoresAquisio.dica,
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
                          onPressed: () {
                            _buscaCtrl.clear();
                            setState(() {});
                          },
                          icon: _iconeSvg(
                            'iconeApagar.svg',
                            tamanho: 15,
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
              ),
              const SizedBox(height: 10),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final (valor, rotulo) in _filtrosStatus) ...[
                      ChoiceChip(
                        label: Text(rotulo),
                        selected: _statusFiltro == valor,
                        onSelected: (_) => setState(() => _statusFiltro = valor),
                        selectedColor: CoresAquisio.primariaClara,
                        backgroundColor: CoresAquisio.superficie,
                        labelStyle: TextStyle(
                          fontSize: 12.5,
                          fontWeight: _statusFiltro == valor
                              ? FontWeight.w700
                              : FontWeight.w500,
                          color: _statusFiltro == valor
                              ? CoresAquisio.primaria
                              : CoresAquisio.textoSecundario,
                        ),
                        side: BorderSide(
                          color: _statusFiltro == valor
                              ? CoresAquisio.primaria
                              : CoresAquisio.borda,
                        ),
                        showCheckmark: false,
                      ),
                      const SizedBox(width: 8),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 14),
              if (filtradas.isEmpty)
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: CoresAquisio.superficie,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: CoresAquisio.borda),
                  ),
                  child: const Text(
                    'Nenhuma ordem de compra encontrada para este filtro.',
                    style: TextStyle(
                      fontSize: 13,
                      color: CoresAquisio.textoSuave,
                    ),
                  ),
                )
              else
                for (final oc in filtradas) _cartaoOrdem(oc),
            ],
          ),
        ),
      ),
    );
  }

  /// Card resumido de uma ordem de compra na listagem.
  Widget _cartaoOrdem(OrdemCompra oc) {
    return InkWell(
      key: Key('card_consulta_oc_${oc.numero}'),
      onTap: () => _abrirDetalhes(oc),
      borderRadius: BorderRadius.circular(14),
      child: Container(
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
                  oc.codigoFormatado,
                  style: const TextStyle(
                    fontSize: 14,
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
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: CoresAquisio.texto,
              ),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Comprador: ${oc.compradorNome} • ${oc.itens.length} item(ns)',
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      color: CoresAquisio.textoSuave,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  formatarMoedaPtBr(oc.valorTotal),
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: CoresAquisio.texto,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
