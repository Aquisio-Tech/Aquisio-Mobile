import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../data/auth_api_client.dart';
import '../../model/ordem_compra.dart';
import '../../model/ordem_compra_item.dart';
import '../../model/sessao.dart';
import '../../repository/aquisio_repository.dart';
import '../tema/cores.dart';
import '../widgets/fundo_quadriculado.dart';
import 'componentes_autorizacao.dart';

/// Tela de detalhes, conferência e autorização de Ordem de Compra (OC).
///
/// Segue a estrutura de `OrdensCompra/Autorizacoes/components/AutorizacaoModal.tsx`
/// da versão web:
/// - Exibe dados gerais da OC (fornecedor, comprador, emissão, autorização e total);
/// - Lista os itens da ordem com quantidade, preço unitário, pagamento, prazo e subtotal;
/// - Permite ao gerente de compras autorizar ou retirar a autorização com validação online.
class TelaDetalheOrdemCompra extends StatefulWidget {
  const TelaDetalheOrdemCompra({
    super.key,
    required this.sessao,
    required this.ordemCompra,
    this.semConexao = false,
    this.aoAtualizarOrdem,
  });

  /// Sessão do usuário autenticado (usada para checar permissão `ordens.authorize`).
  final Sessao sessao;

  /// Ordem de compra selecionada para análise.
  final OrdemCompra ordemCompra;

  /// Indica se o aparelho está sem conexão no momento.
  final bool semConexao;

  /// Notifica a tela anterior após autorizar ou retirar autorização.
  final ValueChanged<OrdemCompra>? aoAtualizarOrdem;

  @override
  State<TelaDetalheOrdemCompra> createState() => _TelaDetalheOrdemCompraState();
}

class _TelaDetalheOrdemCompraState extends State<TelaDetalheOrdemCompra> {
  late OrdemCompra _ordem;
  bool _processando = false;

  @override
  void initState() {
    super.initState();
    _ordem = widget.ordemCompra;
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
    final h = data.hour.toString().padLeft(2, '0');
    final min = data.minute.toString().padLeft(2, '0');
    return '$d/$m/$a às $h:$min';
  }

  String _formatarQuantidade(double valor) {
    if (valor == valor.roundToDouble()) {
      return valor.toInt().toString();
    }
    return valor.toString().replaceAll('.', ',');
  }

  Future<void> _alternarAutorizacao(String novoStatus) async {
    if (_processando) return;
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

    setState(() => _processando = true);

    OrdemCompra atualizada = OrdemCompra(
      id: _ordem.id,
      numero: _ordem.numero,
      fornecedorNome: _ordem.fornecedorNome,
      compradorNome: _ordem.compradorNome,
      dataEmissao: _ordem.dataEmissao,
      valorTotal: _ordem.valorTotal,
      status: novoStatus,
      dataAutorizacao: novoStatus == 'autorizado' ? DateTime.now() : null,
      itens: _ordem.itens,
    );

    if (!AquisioRepository.instance.modoTesteOffline) {
      try {
        atualizada = await AquisioRepository.instance
            .atualizarStatusOrdemCompra(
              _ordem,
              novoStatus: novoStatus,
              aprovadorId: widget.sessao.usuarioId,
            );
      } on AuthApiException catch (e) {
        if (!mounted) return;
        setState(() => _processando = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.message),
            backgroundColor: CoresAquisio.erro,
            behavior: SnackBarBehavior.floating,
          ),
        );
        return;
      } catch (_) {
        if (!mounted) return;
        setState(() => _processando = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Não foi possível atualizar a ordem de compra.'),
            backgroundColor: CoresAquisio.erro,
            behavior: SnackBarBehavior.floating,
          ),
        );
        return;
      }
    }

    if (!mounted) return;
    setState(() {
      _processando = false;
      _ordem = atualizada;
    });
    widget.aoAtualizarOrdem?.call(atualizada);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          novoStatus == 'autorizado'
              ? 'Ordem de Compra OC #${atualizada.numero} autorizada com sucesso.'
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
    final oc = _ordem;

    return Scaffold(
      backgroundColor: CoresAquisio.fundo,
      appBar: AppBar(
        backgroundColor: CoresAquisio.superficie,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          onPressed: () => Navigator.of(context).pop(_ordem),
          icon: const Icon(
            Icons.arrow_back_rounded,
            color: CoresAquisio.texto,
          ),
        ),
        titleSpacing: 0,
        title: Row(
          children: [
            _iconeSvg(
              'iconeAutorizarOC.svg',
              tamanho: 18,
              cor: CoresAquisio.primaria,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'OC #${oc.numero}',
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontFamily: 'Montserrat',
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: CoresAquisio.texto,
                ),
              ),
            ),
            const SizedBox(width: 8),
            PilulaStatusCompra(status: oc.status),
            const SizedBox(width: 12),
          ],
        ),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, color: CoresAquisio.borda),
        ),
      ),
      body: FundoQuadriculado(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _cartaoDadosOrdem(oc),
              const SizedBox(height: 14),
              _cartaoItensOrdem(oc),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
      bottomNavigationBar:
          widget.sessao.podeAutorizarOrdensCompra &&
              (oc.podeAutorizar || oc.podeRetirarAutorizacao)
          ? SafeArea(
              child: Container(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                decoration: const BoxDecoration(
                  color: CoresAquisio.superficie,
                  border: Border(top: BorderSide(color: CoresAquisio.borda)),
                ),
                child: _barraAcoes(oc),
              ),
            )
          : null,
    );
  }

  Widget _cartaoDadosOrdem(OrdemCompra oc) {
    return Container(
      padding: const EdgeInsets.all(18),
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
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Dados da Ordem de Compra',
            style: TextStyle(
              fontFamily: 'Montserrat',
              fontSize: 14.5,
              fontWeight: FontWeight.w700,
              color: CoresAquisio.texto,
            ),
          ),
          const SizedBox(height: 12),
          const Divider(height: 1, color: CoresAquisio.borda),
          const SizedBox(height: 12),
          _linhaInformacao('Fornecedor', oc.fornecedorNome),
          const SizedBox(height: 8),
          _linhaInformacao('Comprador', oc.compradorNome),
          const SizedBox(height: 8),
          _linhaInformacao('Data de Emissão', _formatarData(oc.dataEmissao)),
          if (oc.dataAutorizacao != null) ...[
            const SizedBox(height: 8),
            _linhaInformacao(
              'Autorizada em',
              _formatarData(oc.dataAutorizacao!),
            ),
          ],
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: CoresAquisio.primariaClara,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: CoresAquisio.infoBorda),
            ),
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    'Valor Total da OC',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: CoresAquisio.primaria,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  formatarMoedaPtBr(oc.valorTotal),
                  style: const TextStyle(
                    fontFamily: 'Montserrat',
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: CoresAquisio.primaria,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _linhaInformacao(String rotulo, String valor) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 122,
          child: Text(
            rotulo,
            style: const TextStyle(
              fontSize: 12.5,
              color: CoresAquisio.textoSuave,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            valor,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: CoresAquisio.texto,
            ),
          ),
        ),
      ],
    );
  }

  Widget _cartaoItensOrdem(OrdemCompra oc) {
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
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Expanded(
                  child: Text(
                    'Itens da Ordem de Compra',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: 'Montserrat',
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      color: CoresAquisio.texto,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: CoresAquisio.primariaClara,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: CoresAquisio.infoBorda),
                  ),
                  child: Text(
                    '${oc.itens.length} item(ns)',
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
          const Divider(height: 1, color: CoresAquisio.borda),
          if (oc.itens.isEmpty)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'Nenhum item detalhado disponível para esta ordem.',
                style: TextStyle(fontSize: 13, color: CoresAquisio.textoSuave),
              ),
            )
          else
            for (var i = 0; i < oc.itens.length; i++) ...[
              if (i > 0) const Divider(height: 1, color: CoresAquisio.borda),
              _linhaItemOrdem(oc.itens[i], indice: i),
            ],
        ],
      ),
    );
  }

  Widget _linhaItemOrdem(OrdemCompraItem item, {required int indice}) {
    final prod = item.produto;
    final nome = prod != null
        ? '${prod.codigo} — ${prod.nome}'
        : 'Produto #${item.produtoId}';
    final sigla = prod?.unidadeSigla ?? 'UN';

    return Padding(
      padding: const EdgeInsets.all(14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: CoresAquisio.superficieCampo,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: CoresAquisio.borda),
            ),
            child: Text(
              '#${indice + 1}',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: CoresAquisio.primaria,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  nome,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: CoresAquisio.texto,
                  ),
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 10,
                  runSpacing: 4,
                  children: [
                    Text(
                      'Qtd: ${_formatarQuantidade(item.quantidade)} $sigla',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: CoresAquisio.textoSecundario,
                      ),
                    ),
                    Text(
                      'Unit: ${formatarMoedaPtBr(item.precoUnitario)}',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: CoresAquisio.textoSecundario,
                      ),
                    ),
                    Text(
                      'Subtotal: ${formatarMoedaPtBr(item.subtotal)}',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: CoresAquisio.primaria,
                      ),
                    ),
                  ],
                ),
                if (item.condicaoPagamento != null ||
                    item.prazoEntrega != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    [
                      if (item.condicaoPagamento != null)
                        'Pagamento: ${item.condicaoPagamento}',
                      if (item.prazoEntrega != null)
                        'Prazo: ${item.prazoEntrega} dia(s)',
                    ].join(' • '),
                    style: const TextStyle(
                      fontSize: 12,
                      color: CoresAquisio.textoSuave,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _barraAcoes(OrdemCompra oc) {
    if (oc.podeAutorizar) {
      return FilledButton.icon(
        key: const Key('botao_detalhe_autorizar_oc'),
        onPressed: _processando
            ? null
            : () => _alternarAutorizacao('autorizado'),
        icon: _iconeSvg('iconeAutorizarOC.svg', tamanho: 16, cor: Colors.white),
        label: Text(
          _processando ? 'Processando...' : 'Autorizar Ordem de Compra',
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        style: FilledButton.styleFrom(
          backgroundColor: CoresAquisio.sucesso,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      );
    }

    return OutlinedButton.icon(
      key: const Key('botao_detalhe_retirar_autorizacao_oc'),
      onPressed: _processando ? null : () => _alternarAutorizacao('aberto'),
      icon: _iconeSvg(
        'iconeAtualizar.svg',
        tamanho: 16,
        cor: CoresAquisio.aviso,
      ),
      label: Text(
        _processando ? 'Processando...' : 'Retirar Autorização',
        style: const TextStyle(fontWeight: FontWeight.w700),
      ),
      style: OutlinedButton.styleFrom(
        foregroundColor: CoresAquisio.aviso,
        side: const BorderSide(color: CoresAquisio.avisoBorda),
        backgroundColor: CoresAquisio.avisoFundo,
        padding: const EdgeInsets.symmetric(vertical: 14),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
        ),
      ),
    );
  }
}
