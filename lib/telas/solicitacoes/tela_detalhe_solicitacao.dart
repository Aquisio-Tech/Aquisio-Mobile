import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../data/auth_api_client.dart';
import '../../model/sessao.dart';
import '../../model/solicitacao.dart';
import '../../model/solicitacao_item.dart';
import '../../repository/aquisio_repository.dart';
import '../autorizacoes/componentes_autorizacao.dart';
import '../tema/cores.dart';
import '../widgets/bloco_colapsavel.dart';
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

/// Estado da tela de detalhe da solicitação exibindo capa, itens e ações contextuais.
class _TelaDetalheSolicitacaoState extends State<TelaDetalheSolicitacao> {
  /// Cópia atual da solicitação exibida (atualizada após edição, cancelamento ou aprovação).
  late Solicitacao _solicitacao;

  /// Inicializa o estado com a solicitação recebida para exibição e eventuais edições.
  @override
  void initState() {
    super.initState();
    _solicitacao = widget.solicitacao;
  }

  /// Renderiza um ícone SVG da pasta de assets com tamanho e cor configuráveis.
  Widget _iconeSvg(String nomeArquivo, {double tamanho = 16, Color? cor}) {
    return SvgPicture.asset(
      'assets/icones/$nomeArquivo',
      width: tamanho,
      height: tamanho,
      fit: BoxFit.contain,
      colorFilter: cor != null ? ColorFilter.mode(cor, BlendMode.srcIn) : null,
    );
  }

  /// Formata data e hora no padrão `dd/mm/aaaa às HH:MM`.
  String _formatarData(DateTime data) {
    final d = data.day.toString().padLeft(2, '0');
    final m = data.month.toString().padLeft(2, '0');
    final a = data.year.toString();
    final h = data.hour.toString().padLeft(2, '0');
    final min = data.minute.toString().padLeft(2, '0');
    return '$d/$m/$a às $h:$min';
  }

  /// Formata a quantidade removendo `.0` em inteiros e usando vírgula decimal.
  String _formatarQuantidade(double valor) {
    if (valor == valor.roundToDouble()) {
      return valor.toInt().toString();
    }
    return valor.toString().replaceAll('.', ',');
  }

  /// Abre o formulário em modo edição e propaga a solicitação atualizada.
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

  /// Abre o formulário preenchido com os itens ativos para repetir a solicitação.
  Future<void> _repetirSolicitacao() async {
    final fallbackId = DateTime.now().millisecondsSinceEpoch % 1000000;
    final nova = await Navigator.of(context).push<Solicitacao>(
      MaterialPageRoute<Solicitacao>(
        builder: (_) => TelaFormularioSolicitacao(
          sessao: widget.sessao,
          solicitacaoBaseRepeticao: _solicitacao,
          semConexao: widget.semConexao,
          proximoIdLocal: widget.proximoIdLocal ?? fallbackId,
          proximoNumeroServidor: widget.proximoNumeroServidor,
        ),
      ),
    );

    if (nova == null || !mounted) return;

    widget.aoAtualizarSolicitacao?.call(nova);
    Navigator.of(context).pop(nova);
  }

  /// Cancela um item individual removendo-o localmente e enviando os itens restantes à API (ou fila offline).
  Future<void> _cancelarItem(int indiceItem) async {
    // 1. Impede cancelar a última linha ativa (a API exige pelo menos 1 item no PUT).
    final ativosCount = _solicitacao.itens
        .where((i) => i.status != 'cancelado')
        .length;
    if (ativosCount <= 1) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Esta é a única linha da solicitação. Para removê-la, use "Cancelar solicitação".',
          ),
          backgroundColor: CoresAquisio.aviso,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    // 2. Bloqueia remoção remota caso a solicitação criada offline ainda não tenha idServidor.
    if (_solicitacao.idServidor == null &&
        !AquisioRepository.instance.modoTesteOffline) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Esta solicitação ainda aguarda envio. Cancele itens depois da sincronização.',
          ),
          backgroundColor: CoresAquisio.aviso,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    // 3. Pede confirmação explícita ao usuário antes de remover o item da solicitação.
    final item = _solicitacao.itens[indiceItem];
    final nomeProduto = item.produto?.nome ?? 'Item sem produto no catálogo';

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
          'Deseja realmente cancelar o item "$nomeProduto"? Ele será removido desta solicitação.',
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

    // O servidor não guarda status por item: o item cancelado sai da solicitação
    // e o registro fica guardado no banco do sistema (soft delete).
    final novosItens = List<SolicitacaoItem>.from(_solicitacao.itens)
      ..removeAt(indiceItem);

    // 4. Monta cópia atualizada preservando metadados (exercicio e solicitanteId) para o SQLite.
    final atualizada = Solicitacao(
      idLocal: _solicitacao.idLocal,
      idServidor: _solicitacao.idServidor,
      numero: _solicitacao.numero,
      exercicio: _solicitacao.exercicio,
      departamentoId: _solicitacao.departamentoId,
      solicitanteId: _solicitacao.solicitanteId,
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

    // 5. Envia ao servidor; sem internet, o repository grava o rascunho na fila FIFO e retorna.
    var resultado = atualizada;

    if (!AquisioRepository.instance.modoTesteOffline &&
        _solicitacao.idServidor != null) {
      final idServidor = _solicitacao.idServidor!;
      // Envia apenas os itens restantes; o servidor remove o item omitido (soft-delete).
      final itensAtivos = novosItens
          .where((i) => i.status != 'cancelado')
          .map((i) => i.toApiMap())
          .toList();
      if (itensAtivos.isNotEmpty) {
        try {
          resultado = await AquisioRepository.instance.atualizarSolicitacao(
            idServidor,
            {
              'justificativa': _solicitacao.justificativa,
              'itens': itensAtivos,
            },
            rascunho: atualizada,
          );
        } on AuthApiException catch (e) {
          // Erros de regra/validação do servidor interrompem; erro de rede já caiu na fila.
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

    // 6. Atualiza o estado local da tela, propaga para a lista pai e exibe confirmação.
    if (!mounted) return;
    setState(() => _solicitacao = resultado);
    widget.aoAtualizarSolicitacao?.call(resultado);

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Item cancelado na solicitação.'),
        backgroundColor: CoresAquisio.aviso,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  /// Cancela a solicitação inteira mediante motivo obrigatório (online ou na fila offline).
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
        _solicitacao.idServidor != null) {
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

  /// Indica se o item já avançou para cotação, ordem de compra ou conclusão.
  bool _itemEmAndamentoCompras(SolicitacaoItem item) {
    return item.status == 'em_cotacao' ||
        item.status == 'em_ordem' ||
        item.status == 'concluido';
  }

  /// Verifica se a solicitação autorizada ainda permite retirada de autorização.
  bool _podeRetirarAutorizacao(Solicitacao sol) {
    if (!widget.sessao.podeAutorizarSolicitacoes) return false;
    if (sol.status != 'autorizado') return false;
    return !sol.itens.any(_itemEmAndamentoCompras);
  }

  /// Autoriza a solicitação na API (exigindo conexão) e atualiza a tela.
  Future<void> _autorizarSolicitacao() async {
    // Autorizações exigem comunicação imediata com a API (nunca vão para fila offline).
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
        _solicitacao.idServidor != null) {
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

  /// Retira a autorização da solicitação na API (exigindo conexão) após confirmação.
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
        _solicitacao.idServidor != null) {
      final idServidor = _solicitacao.idServidor!;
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

  /// Monta a visualização completa da solicitação com dados gerais, itens e ações.
  @override
  Widget build(BuildContext context) {
    final sol = _solicitacao;
    final codigo = sol.codigoFormatado ?? 'Rascunho local';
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
            Flexible(
              child: Text(
                codigo,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontFamily: 'Montserrat',
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: CoresAquisio.texto,
                ),
              ),
            ),
            const SizedBox(width: 10),
            PilulaStatusCompra(
              status: aguardaEnvio ? 'aguardando_envio' : sol.status,
            ),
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

  /// Banner informativo exibido quando o aparelho está sem conexão com a API.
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

  /// Card com código, status, solicitante, datas, justificativa e motivo de cancelamento.
  Widget _cartaoDadosGerais(Solicitacao sol) {
    return BlocoColapsavel(
      headerKey: const Key('cabecalho_dados_solicitacao'),
      titulo: 'Dados da Solicitação',
      paddingConteudo: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _linhaInformacao('Solicitante', sol.solicitanteNome),
          const SizedBox(height: 8),
          _linhaInformacao(
            'Departamento',
            widget.sessao.departamentoNome ?? 'Não informado',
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

  /// Linha auxiliar de rótulo e valor exibida nos dados gerais.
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

  /// Card com a listagem dos itens da solicitação.
  Widget _cartaoItensSolicitados(Solicitacao sol) {
    return BlocoColapsavel(
      headerKey: const Key('cabecalho_itens_solicitacao'),
      titulo: 'Itens Solicitados',
      rotuloBadge: '${sol.itens.length} item(ns)',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < sol.itens.length; i++) ...[
            if (i > 0) const Divider(height: 1, color: CoresAquisio.borda),
            _linhaItemDetalhe(sol.itens[i], indice: i, podeEditar: sol.podeEditar),
          ],
        ],
      ),
    );
  }

  /// Linha de detalhe de um item com produto, quantidade, observação e ação de cancelar item.
  Widget _linhaItemDetalhe(
    SolicitacaoItem item, {
    required int indice,
    required bool podeEditar,
  }) {
    final produto = item.produto;
    final nome = produto != null
        ? '${produto.codigo} — ${produto.nome}'
        : 'Produto não encontrado no catálogo';
    final sigla = produto?.unidadeSigla ?? '';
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
              '${item.numeroItem}',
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

  /// Barra inferior com ações disponíveis conforme status, perfil e modo autorização.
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

