import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../data/auth_api_client.dart';
import '../../model/sessao.dart';
import '../../model/solicitacao.dart';
import '../../model/solicitacao_item.dart';
import '../../repository/aquisio_repository.dart';
import '../tema/cores.dart';
import '../widgets/fundo_quadriculado.dart';
import 'tela_formulario_solicitacao.dart';

/// Tela de detalhes e acompanhamento da solicitação de compra.
///
/// Segue a estrutura de `VisualizacaoModal.tsx` e `SolicitacaoItensTabelaModal.tsx`
/// da versão web:
/// - Exibe cabeçalho oficial (número, departamento, solicitante, justificativa);
/// - Detalha a lista de itens com código, nome, unidade, quantidade e observações;
/// - Exibe informações de autorização (quando aprovada) ou motivo (quando cancelada);
/// - Permite editar solicitação aberta, cancelar itens ou repetir solicitação.
class TelaDetalheSolicitacao extends StatefulWidget {
  const TelaDetalheSolicitacao({
    super.key,
    required this.sessao,
    required this.solicitacao,
    this.semConexao = false,
    this.modoAutorizacao = false,
    this.proximoIdLocal,
    this.proximoNumeroServidor,
    this.aoAtualizarSolicitacao,
  });

  /// Sessão do usuário logado.
  final Sessao sessao;

  /// Solicitação selecionada para visualização.
  final Solicitacao solicitacao;

  /// Indica se o aparelho opera sem internet no momento.
  final bool semConexao;

  /// Quando verdadeiro, exibe apenas consulta e decisões de autorização
  /// (sem permitir editar, repetir ou cancelar itens/solicitação como solicitante).
  final bool modoAutorizacao;

  /// Próximo identificador local livre ao repetir uma solicitação.
  final int? proximoIdLocal;

  /// Próximo número sugerido caso a repetição ocorra no modo offline de teste.
  final int? proximoNumeroServidor;

  /// Callback acionado quando a solicitação for editada, cancelada ou tiver item alterado.
  final ValueChanged<Solicitacao>? aoAtualizarSolicitacao;

  @override
  State<TelaDetalheSolicitacao> createState() => _TelaDetalheSolicitacaoState();
}

class _TelaDetalheSolicitacaoState extends State<TelaDetalheSolicitacao> {
  late Solicitacao _solicitacao;

  @override
  void initState() {
    super.initState();
    _solicitacao = widget.solicitacao;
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

  Future<void> _editarSolicitacao() async {
    final editada = await Navigator.of(context).push<Solicitacao>(
      MaterialPageRoute<Solicitacao>(
        builder: (_) => TelaFormularioSolicitacao(
          sessao: widget.sessao,
          solicitacaoExistente: _solicitacao,
          semConexao: widget.semConexao,
        ),
      ),
    );

    if (editada == null || !mounted) return;

    setState(() => _solicitacao = editada);
    widget.aoAtualizarSolicitacao?.call(editada);

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Solicitação atualizada com sucesso.'),
        backgroundColor: CoresAquisio.sucesso,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _repetirSolicitacao() async {
    final fallbackId = DateTime.now().millisecondsSinceEpoch % 1000000;
    final nova = await Navigator.of(context).push<Solicitacao>(
      MaterialPageRoute<Solicitacao>(
        builder: (_) => TelaFormularioSolicitacao(
          sessao: widget.sessao,
          solicitacaoBaseRepeticao: _solicitacao,
          semConexao: widget.semConexao,
          proximoIdLocal: widget.proximoIdLocal ?? fallbackId,
          proximoNumeroServidor:
              widget.proximoNumeroServidor ?? (1000 + fallbackId),
        ),
      ),
    );

    if (nova == null || !mounted) return;

    widget.aoAtualizarSolicitacao?.call(nova);
    Navigator.of(context).pop(nova);
  }

  Future<void> _cancelarItem(int indiceItem) async {
    final item = _solicitacao.itens[indiceItem];
    final nomeProduto = item.produto?.nome ?? 'Item #${item.numeroItem}';

    final confirmar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: CoresAquisio.superficie,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: const Text(
          'Cancelar Item da Solicitação',
          style: TextStyle(
            fontFamily: 'Montserrat',
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: CoresAquisio.texto,
          ),
        ),
        content: Text(
          'Deseja realmente cancelar o item "$nomeProduto"? O item permanecerá registrado no histórico da solicitação como cancelado.',
          style: const TextStyle(
            fontSize: 13.5,
            height: 1.45,
            color: CoresAquisio.textoSecundario,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Voltar'),
          ),
          FilledButton(
            key: const Key('botao_confirmar_cancelamento_item'),
            onPressed: () => Navigator.of(ctx).pop(true),
            style: FilledButton.styleFrom(backgroundColor: CoresAquisio.erro),
            child: const Text('Cancelar Item'),
          ),
        ],
      ),
    );

    if (confirmar != true || !mounted) return;

    final novosItens = List<SolicitacaoItem>.from(_solicitacao.itens);
    novosItens[indiceItem] = SolicitacaoItem(
      idLocal: item.idLocal,
      solicitacaoId: item.solicitacaoId,
      idServidor: item.idServidor,
      numeroItem: item.numeroItem,
      produtoId: item.produtoId,
      quantidade: item.quantidade,
      observacao: item.observacao,
      status: 'cancelado',
      produto: item.produto,
    );

    final atualizada = Solicitacao(
      idLocal: _solicitacao.idLocal,
      idServidor: _solicitacao.idServidor,
      numero: _solicitacao.numero,
      departamentoId: _solicitacao.departamentoId,
      solicitanteNome: _solicitacao.solicitanteNome,
      justificativa: _solicitacao.justificativa,
      status: _solicitacao.status,
      dataAbertura: _solicitacao.dataAbertura,
      dataAutorizacao: _solicitacao.dataAutorizacao,
      autorizadoPor: _solicitacao.autorizadoPor,
      motivoCancelamento: _solicitacao.motivoCancelamento,
      situacaoEnvio: _solicitacao.situacaoEnvio,
      itens: novosItens,
    );

    if (!widget.semConexao &&
        !AquisioRepository.instance.modoTesteOffline &&
        (_solicitacao.idServidor ?? _solicitacao.numero) != null) {
      final idServidor = (_solicitacao.idServidor ?? _solicitacao.numero)!;
      final itensAtivos = novosItens
          .where((i) => i.status != 'cancelado')
          .map((i) => i.toApiMap())
          .toList();
      if (itensAtivos.isNotEmpty) {
        try {
          await AquisioRepository.instance.atualizarSolicitacao(
            idServidor,
            {
              'justificativa': _solicitacao.justificativa,
              'itens': itensAtivos,
            },
            rascunho: atualizada,
          );
        } on AuthApiException catch (e) {
          if (!e.semConexao && mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(e.message),
                backgroundColor: CoresAquisio.erro,
                behavior: SnackBarBehavior.floating,
              ),
            );
            return;
          }
        } catch (_) {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Não foi possível cancelar o item no servidor.'),
              backgroundColor: CoresAquisio.erro,
              behavior: SnackBarBehavior.floating,
            ),
          );
          return;
        }
      }
    }

    if (!mounted) return;
    setState(() => _solicitacao = atualizada);
    widget.aoAtualizarSolicitacao?.call(atualizada);

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Item cancelado na solicitação.'),
        backgroundColor: CoresAquisio.aviso,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _cancelarSolicitacao() async {
    final motivoCtrl = TextEditingController();
    String? erroMotivo;

    final cancelou = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, atualizar) {
            return AlertDialog(
              backgroundColor: CoresAquisio.superficie,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              title: const Text(
                'Cancelar Solicitação de Compra',
                style: TextStyle(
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
                    'Informe o motivo do cancelamento para registro no histórico corporativo:',
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.4,
                      color: CoresAquisio.textoSecundario,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    key: const Key('campo_motivo_cancelamento_solicitacao'),
                    controller: motivoCtrl,
                    maxLines: 2,
                    decoration: InputDecoration(
                      hintText: 'Ex: Aquisição atendida por outro departamento...',
                      hintStyle: const TextStyle(
                        fontSize: 13,
                        color: CoresAquisio.dica,
                      ),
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
                  key: const Key('botao_confirmar_cancelamento_solicitacao'),
                  onPressed: () {
                    final texto = motivoCtrl.text.trim();
                    if (texto.isEmpty) {
                      atualizar(() => erroMotivo = 'Informe o motivo.');
                      return;
                    }
                    Navigator.of(ctx).pop(true);
                  },
                  style: FilledButton.styleFrom(
                    backgroundColor: CoresAquisio.erro,
                  ),
                  child: const Text('Confirmar Cancelamento'),
                ),
              ],
            );
          },
        );
      },
    );

    if (cancelou != true || !mounted) return;

    final motivo = motivoCtrl.text.trim();
    var atualizada = Solicitacao(
      idLocal: _solicitacao.idLocal,
      idServidor: _solicitacao.idServidor,
      numero: _solicitacao.numero,
      departamentoId: _solicitacao.departamentoId,
      solicitanteNome: _solicitacao.solicitanteNome,
      justificativa: _solicitacao.justificativa,
      status: 'cancelado',
      dataAbertura: _solicitacao.dataAbertura,
      dataAutorizacao: _solicitacao.dataAutorizacao,
      autorizadoPor: _solicitacao.autorizadoPor,
      motivoCancelamento: motivo,
      situacaoEnvio: _solicitacao.situacaoEnvio,
      itens: [
        for (final item in _solicitacao.itens)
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

    if (!widget.semConexao &&
        !AquisioRepository.instance.modoTesteOffline &&
        (_solicitacao.idServidor ?? _solicitacao.numero) != null) {
      try {
        atualizada = await AquisioRepository.instance.cancelarSolicitacao(
          _solicitacao,
          motivo: motivo,
        );
      } on AuthApiException catch (e) {
        if (!e.semConexao && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(e.message),
              backgroundColor: CoresAquisio.erro,
              behavior: SnackBarBehavior.floating,
            ),
          );
          return;
        }
      } catch (_) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Não foi possível cancelar a solicitação no servidor.'),
            backgroundColor: CoresAquisio.erro,
            behavior: SnackBarBehavior.floating,
          ),
        );
        return;
      }
    }

    if (!mounted) return;
    setState(() => _solicitacao = atualizada);
    widget.aoAtualizarSolicitacao?.call(atualizada);

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Solicitação cancelada.'),
        backgroundColor: CoresAquisio.erro,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  bool _itemEmAndamentoCompras(SolicitacaoItem item) {
    return item.status == 'em_cotacao' ||
        item.status == 'em_ordem' ||
        item.status == 'concluido';
  }

  bool _podeRetirarAutorizacao(Solicitacao sol) {
    if (!widget.sessao.podeAutorizarSolicitacoes) return false;
    if (sol.status != 'autorizado') return false;
    return !sol.itens.any(_itemEmAndamentoCompras);
  }

  Future<void> _autorizarSolicitacao() async {
    if (widget.semConexao) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('A autorização requer conexão ativa com o servidor.'),
          backgroundColor: CoresAquisio.aviso,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    Solicitacao atualizada = Solicitacao(
      idLocal: _solicitacao.idLocal,
      idServidor: _solicitacao.idServidor,
      numero: _solicitacao.numero,
      departamentoId: _solicitacao.departamentoId,
      solicitanteNome: _solicitacao.solicitanteNome,
      justificativa: _solicitacao.justificativa,
      status: 'autorizado',
      dataAbertura: _solicitacao.dataAbertura,
      dataAutorizacao: DateTime.now(),
      autorizadoPor: widget.sessao.nome,
      motivoCancelamento: _solicitacao.motivoCancelamento,
      situacaoEnvio: 'sincronizado',
      itens: [
        for (final item in _solicitacao.itens)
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

    if (!widget.semConexao &&
        !AquisioRepository.instance.modoTesteOffline &&
        (_solicitacao.idServidor ?? _solicitacao.numero) != null) {
      try {
        atualizada = await AquisioRepository.instance.autorizarSolicitacao(
          _solicitacao,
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
    setState(() => _solicitacao = atualizada);
    widget.aoAtualizarSolicitacao?.call(atualizada);

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Solicitação autorizada com sucesso.'),
        backgroundColor: CoresAquisio.sucesso,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _retirarAutorizacaoSolicitacao() async {
    if (widget.semConexao) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'A retirada de autorização requer conexão ativa com o servidor.',
          ),
          backgroundColor: CoresAquisio.aviso,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    Solicitacao atualizada = Solicitacao(
      idLocal: _solicitacao.idLocal,
      idServidor: _solicitacao.idServidor,
      numero: _solicitacao.numero,
      departamentoId: _solicitacao.departamentoId,
      solicitanteNome: _solicitacao.solicitanteNome,
      justificativa: _solicitacao.justificativa,
      status: 'aberto',
      dataAbertura: _solicitacao.dataAbertura,
      situacaoEnvio: 'sincronizado',
      itens: [
        for (final item in _solicitacao.itens)
          item.status == 'autorizado'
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

    if (!AquisioRepository.instance.modoTesteOffline &&
        (_solicitacao.idServidor ?? _solicitacao.numero) != null) {
      final idServidor = (_solicitacao.idServidor ?? _solicitacao.numero)!;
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

    if (!mounted) return;
    setState(() => _solicitacao = atualizada);
    widget.aoAtualizarSolicitacao?.call(atualizada);

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Autorização da solicitação retirada.'),
        backgroundColor: CoresAquisio.aviso,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final sol = _solicitacao;
    final codigo = sol.numero != null ? 'SOL #${sol.numero}' : 'Rascunho local';
    final aguardaEnvio = sol.pendenteSincronizacao;

    return Scaffold(
      backgroundColor: CoresAquisio.fundo,
      appBar: AppBar(
        backgroundColor: CoresAquisio.superficie,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          onPressed: () => Navigator.of(context).pop(_solicitacao),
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
            Text(
              codigo,
              style: const TextStyle(
                fontFamily: 'Montserrat',
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: CoresAquisio.texto,
              ),
            ),
            const SizedBox(width: 10),
            _pilulaStatus(aguardaEnvio ? 'aguardando_envio' : sol.status),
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
              if (aguardaEnvio) ...[
                _painelAvisoOffline(),
                const SizedBox(height: 14),
              ],
              _cartaoDadosGerais(sol),
              const SizedBox(height: 14),
              _cartaoItensSolicitados(sol),
              const SizedBox(height: 20),
              _barraAcoesInferior(sol),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }

  Widget _painelAvisoOffline() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: CoresAquisio.avisoFundo,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: CoresAquisio.avisoBorda),
      ),
      child: Row(
        children: [
          _iconeSvg('iconeAlerta.svg', tamanho: 18, cor: CoresAquisio.aviso),
          const SizedBox(width: 10),
          const Expanded(
            child: Text(
              'Esta solicitação foi gravada localmente e será transmitida assim que a conexão for restabelecida.',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
                color: CoresAquisio.aviso,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _cartaoDadosGerais(Solicitacao sol) {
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
            'Dados da Solicitação',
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
          _linhaInformacao('Solicitante', sol.solicitanteNome),
          const SizedBox(height: 8),
          _linhaInformacao(
            'Departamento',
            widget.sessao.departamentoNome ?? 'Operações',
          ),
          const SizedBox(height: 8),
          _linhaInformacao('Data de Abertura', _formatarData(sol.dataAbertura)),
          if (sol.dataAutorizacao != null && sol.autorizadoPor != null) ...[
            const SizedBox(height: 8),
            _linhaInformacao(
              'Autorizada por',
              '${sol.autorizadoPor} em ${_formatarData(sol.dataAutorizacao!)}',
            ),
          ],
          if (sol.motivoCancelamento != null &&
              sol.motivoCancelamento!.isNotEmpty) ...[
            const SizedBox(height: 8),
            _linhaInformacao('Motivo do cancelamento', sol.motivoCancelamento!),
          ],
          const SizedBox(height: 12),
          const Text(
            'Justificativa',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: CoresAquisio.textoSuave,
            ),
          ),
          const SizedBox(height: 4),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: CoresAquisio.superficieCampo,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: CoresAquisio.borda),
            ),
            child: Text(
              sol.justificativa,
              style: const TextStyle(
                fontSize: 13,
                height: 1.45,
                color: CoresAquisio.texto,
              ),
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
          width: 120,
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

  Widget _cartaoItensSolicitados(Solicitacao sol) {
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
                    'Itens Solicitados',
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
                    '${sol.itens.length} item(ns)',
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
          for (var i = 0; i < sol.itens.length; i++) ...[
            if (i > 0) const Divider(height: 1, color: CoresAquisio.borda),
            _linhaItemDetalhe(sol.itens[i], indice: i, podeEditar: sol.podeEditar),
          ],
        ],
      ),
    );
  }

  Widget _linhaItemDetalhe(
    SolicitacaoItem item, {
    required int indice,
    required bool podeEditar,
  }) {
    final produto = item.produto;
    final nome = produto != null
        ? '${produto.codigo} — ${produto.nome}'
        : 'Produto #${item.produtoId}';
    final sigla = produto?.unidadeSigla ?? 'UN';
    final ehCancelado = item.status == 'cancelado';

    return Padding(
      padding: const EdgeInsets.all(14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: ehCancelado
                  ? CoresAquisio.erroFundo
                  : CoresAquisio.superficieCampo,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: ehCancelado ? CoresAquisio.erroBorda : CoresAquisio.borda,
              ),
            ),
            child: Text(
              '#${item.numeroItem}',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: ehCancelado ? CoresAquisio.erroTexto : CoresAquisio.primaria,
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
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: ehCancelado
                        ? CoresAquisio.textoSuave
                        : CoresAquisio.texto,
                    decoration: ehCancelado ? TextDecoration.lineThrough : null,
                  ),
                ),
                const SizedBox(height: 4),
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    Text(
                      'Quantidade: ${_formatarQuantidade(item.quantidade)} $sigla',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: CoresAquisio.primaria,
                      ),
                    ),
                    _pilulaStatus(item.status),
                  ],
                ),
                if (item.observacao != null &&
                    item.observacao!.trim().isNotEmpty) ...[
                  const SizedBox(height: 4),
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
          if (!widget.modoAutorizacao &&
              (podeEditar ||
                  (widget.sessao.podeAutorizarSolicitacoes &&
                      _solicitacao.status == 'autorizado' &&
                      !_itemEmAndamentoCompras(item))) &&
              !ehCancelado &&
              _solicitacao.itens.where((i) => i.status != 'cancelado').length >
                  1)
            IconButton(
              tooltip: 'Cancelar este item',
              onPressed: () => _cancelarItem(indice),
              icon: _iconeSvg(
                'iconeExcluir.svg',
                tamanho: 16,
                cor: CoresAquisio.erro,
              ),
            ),
        ],
      ),
    );
  }

  Widget _barraAcoesInferior(Solicitacao sol) {
    if (widget.modoAutorizacao) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (sol.podeEditar && widget.sessao.podeAutorizarSolicitacoes)
            FilledButton.icon(
              key: const Key('botao_detalhe_autorizar_solicitacao'),
              onPressed: _autorizarSolicitacao,
              icon: _iconeSvg(
                'iconeAutorizarSol.svg',
                tamanho: 16,
                cor: Colors.white,
              ),
              label: const Text(
                'Autorizar Solicitação',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              style: FilledButton.styleFrom(
                backgroundColor: CoresAquisio.sucesso,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 13),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
          if (_podeRetirarAutorizacao(sol))
            OutlinedButton.icon(
              key: const Key('botao_detalhe_retirar_autorizacao'),
              onPressed: _retirarAutorizacaoSolicitacao,
              icon: _iconeSvg(
                'iconeAtualizar.svg',
                tamanho: 16,
                cor: CoresAquisio.aviso,
              ),
              label: const Text(
                'Retirar Autorização',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              style: OutlinedButton.styleFrom(
                foregroundColor: CoresAquisio.aviso,
                side: const BorderSide(color: CoresAquisio.avisoBorda),
                backgroundColor: CoresAquisio.avisoFundo,
                padding: const EdgeInsets.symmetric(vertical: 13),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (sol.podeEditar) ...[
          FilledButton.icon(
            key: const Key('botao_detalhe_editar_solicitacao'),
            onPressed: _editarSolicitacao,
            icon: _iconeSvg('iconeEditar.svg', tamanho: 16, cor: Colors.white),
            label: const Text(
              'Editar Solicitação',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            style: FilledButton.styleFrom(
              backgroundColor: CoresAquisio.primaria,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 13),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
          const SizedBox(height: 10),
        ],
        OutlinedButton.icon(
          key: const Key('botao_detalhe_repetir_solicitacao'),
          onPressed: _repetirSolicitacao,
          icon: _iconeSvg(
            'iconeAtualizar.svg',
            tamanho: 16,
            cor: CoresAquisio.primaria,
          ),
          label: const Text(
            'Repetir Solicitação',
            style: TextStyle(fontWeight: FontWeight.w600),
          ),
          style: OutlinedButton.styleFrom(
            foregroundColor: CoresAquisio.primaria,
            side: const BorderSide(color: CoresAquisio.infoBorda),
            backgroundColor: CoresAquisio.superficie,
            padding: const EdgeInsets.symmetric(vertical: 13),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
        ),
        if (sol.podeEditar) ...[
          const SizedBox(height: 10),
          TextButton.icon(
            key: const Key('botao_detalhe_cancelar_solicitacao'),
            onPressed: _cancelarSolicitacao,
            icon: _iconeSvg(
              'iconeExcluir.svg',
              tamanho: 16,
              cor: CoresAquisio.erro,
            ),
            label: const Text(
              'Cancelar Solicitação',
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: CoresAquisio.erro,
              ),
            ),
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 10),
            ),
          ),
        ],
      ],
    );
  }
}

