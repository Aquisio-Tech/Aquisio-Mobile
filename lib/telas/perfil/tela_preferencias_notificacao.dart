import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../data/notificacao_sistema_service.dart';
import '../../model/ordem_compra.dart';
import '../../model/sessao.dart';
import '../../model/solicitacao.dart';
import '../tema/cores.dart';
import '../widgets/fundo_quadriculado.dart';
import '../widgets/seletor_opcoes.dart';

/// Tela dedicada às preferências de notificações no aparelho.
///
/// Adapta os blocos visíveis conforme as permissões da [Sessao] (ocultando
/// opções de Ordens de Compra e Resumo de Autorizações para perfis sem acesso)
/// e salva as escolhas via [NotificacaoSistemaService].
class TelaPreferenciasNotificacao extends StatefulWidget {
  const TelaPreferenciasNotificacao({
    super.key,
    required this.sessao,
    required this.solicitacoesDepartamento,
    required this.ordensCompra,
  });

  final Sessao sessao;
  final List<Solicitacao> solicitacoesDepartamento;
  final List<OrdemCompra> ordensCompra;

  @override
  State<TelaPreferenciasNotificacao> createState() =>
      _TelaPreferenciasNotificacaoState();
}

/// Estado da tela de preferências que controla qual seletor suspenso está aberto.
class _TelaPreferenciasNotificacaoState
    extends State<TelaPreferenciasNotificacao> {
  // Controla qual menu de opções está aberto ('status', 'resumo' ou null) para evitar sobreposição.
  String? _seletorAberto;

  /// Constrói as opções de notificação adaptadas ao perfil da sessão.
  @override
  Widget build(BuildContext context) {
    final servico = NotificacaoSistemaService.instance;
    final ativas = servico.notificacoesAtivas;
    // Permissões da sessão que definem quais textos e blocos de gerência ficam visíveis.
    final visualizaOrdens = widget.sessao.visualizaOrdensCompra;
    final podeSol = widget.sessao.podeAutorizarSolicitacoes;
    final podeOc = widget.sessao.podeAutorizarOrdensCompra;
    final ehGerente = podeSol || podeOc;

    // Adapta os textos para não citar Ordens de Compra quando o perfil não tem acesso a elas.
    final rotuloStatus = visualizaOrdens
        ? 'Atualizações de solicitações e ordens de compra'
        : 'Atualizações das solicitações';
    final descricaoStatus = visualizaOrdens
        ? 'Receba avisos quando suas solicitações ou ordens sob sua responsabilidade mudarem de status.'
        : 'Receba avisos quando suas solicitações forem autorizadas, concluídas ou canceladas.';

    final rotuloResumo = (podeSol && podeOc)
        ? 'Resumo de solicitações e ordens para autorizar'
        : 'Resumo de solicitações para autorizar';

    // Remove a opção `desativada` porque o desligamento total é feito pelo interruptor principal acima.
    final opcoesStatus = FrequenciaNotificacaoStatus.values
        .where((f) => f != FrequenciaNotificacaoStatus.desativada)
        .toList();

    // Ao reativar os alertas, assume `imediata` como padrão se antes estava `desativada`.
    final freqAtual =
        servico.frequenciaStatus == FrequenciaNotificacaoStatus.desativada
        ? FrequenciaNotificacaoStatus.imediata
        : servico.frequenciaStatus;

    return Scaffold(
      backgroundColor: CoresAquisio.fundo,
      appBar: AppBar(
        backgroundColor: CoresAquisio.superficie,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          onPressed: () => Navigator.of(context).pop(),
          tooltip: 'Voltar',
          icon: const Icon(
            Icons.arrow_back_rounded,
            color: CoresAquisio.texto,
          ),
        ),
        titleSpacing: 0,
        title: Row(
          children: [
            SvgPicture.asset(
              'assets/icones/iconeNotificacao.svg',
              width: 18,
              height: 18,
              fit: BoxFit.contain,
              colorFilter: const ColorFilter.mode(
                CoresAquisio.primaria,
                BlendMode.srcIn,
              ),
            ),
            const SizedBox(width: 8),
            const Expanded(
              child: Text(
                'Preferências de Notificações',
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: 'Montserrat',
                  fontSize: 16,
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
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // Cartão principal que liga ou desliga todos os alertas neste aparelho.
              Material(
                color: CoresAquisio.superficie,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: const BorderSide(color: CoresAquisio.borda),
                ),
                clipBehavior: Clip.antiAlias,
                child: Semantics(
                  toggled: ativas,
                  child: InkWell(
                    key: const Key('switch_notificacoes_ativas'),
                    onTap: () async {
                      // Salva a preferência global e fecha qualquer menu aberto ao desativar.
                      final novoValor = !ativas;
                      await servico.definirNotificacoesAtivas(novoValor);
                      if (mounted) {
                        setState(() {
                          if (!novoValor) _seletorAberto = null;
                        });
                      }
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 14,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Notificações no celular',
                                  style: TextStyle(
                                    fontFamily: 'Montserrat',
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w700,
                                    color: CoresAquisio.texto,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  ativas
                                      ? 'Alertas habilitados para a barra do aparelho.'
                                      : 'Alertas de status e resumos pausados neste aparelho.',
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    color: CoresAquisio.textoSuave,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 14),
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 180),
                            curve: Curves.easeOutCubic,
                            width: 48,
                            height: 28,
                            padding: const EdgeInsets.all(3),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(14),
                              color: ativas
                                  ? CoresAquisio.primaria
                                  : CoresAquisio.superficieCampo,
                              border: Border.all(
                                color: ativas
                                    ? CoresAquisio.primaria
                                    : CoresAquisio.borda,
                              ),
                            ),
                            child: AnimatedAlign(
                              duration: const Duration(milliseconds: 180),
                              curve: Curves.easeOutCubic,
                              alignment: ativas
                                  ? Alignment.centerRight
                                  : Alignment.centerLeft,
                              child: Container(
                                width: 20,
                                height: 20,
                                decoration: const BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: Colors.white,
                                  boxShadow: [
                                    BoxShadow(
                                      color: Color(0x220F172A),
                                      blurRadius: 3,
                                      offset: Offset(0, 1),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              // Os cartões de frequência só aparecem enquanto o interruptor principal está ligado.
              if (ativas) ...[
                // Oculta a opção de verificação local quando as notificações remotas do servidor já estão ativas.
                if (!servico.pushServidorAtivo) ...[
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: CoresAquisio.superficie,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: CoresAquisio.borda),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        rotuloStatus,
                        style: const TextStyle(
                          fontFamily: 'Montserrat',
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: CoresAquisio.texto,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        descricaoStatus,
                        style: const TextStyle(
                          fontSize: 12.5,
                          height: 1.4,
                          color: CoresAquisio.textoSuave,
                        ),
                      ),
                      const SizedBox(height: 12),
                      SeletorOpcoes<FrequenciaNotificacaoStatus>(
                        chaveCampo: const Key(
                          'seletor_frequencia_status_notificacao',
                        ),
                        valorSelecionado: freqAtual,
                        aberto: _seletorAberto == 'status',
                        aoAlternarAbertura: () {
                          setState(() {
                            _seletorAberto =
                                _seletorAberto == 'status' ? null : 'status';
                          });
                        },
                        opcoes: [
                          for (final freq in opcoesStatus)
                            OpcaoSeletor(valor: freq, rotulo: freq.rotulo),
                        ],
                        aoSelecionar: (nova) async {
                          // Salva a nova frequência e fecha o menu de opções.
                          await servico.definirFrequenciaStatus(nova);
                          if (mounted) setState(() => _seletorAberto = null);
                        },
                      ),
                    ],
                  ),
                ),
                ],
                // Bloco exclusivo para gerentes e aprovadores configurarem o resumo periódico de pendências.
                if (ehGerente) ...[
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: CoresAquisio.superficie,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: CoresAquisio.borda),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          rotuloResumo,
                          style: const TextStyle(
                            fontFamily: 'Montserrat',
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: CoresAquisio.texto,
                          ),
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          'Receba um consolidado periódico com a quantidade de documentos aguardando sua análise.',
                          style: TextStyle(
                            fontSize: 12.5,
                            height: 1.4,
                            color: CoresAquisio.textoSuave,
                          ),
                        ),
                        const SizedBox(height: 12),
                        SeletorOpcoes<FrequenciaResumoGerente>(
                          chaveCampo: const Key(
                            'seletor_frequencia_resumo_gerente',
                          ),
                          valorSelecionado: servico.frequenciaResumoGerente,
                          aberto: _seletorAberto == 'resumo',
                          aoAlternarAbertura: () {
                            setState(() {
                              _seletorAberto =
                                  _seletorAberto == 'resumo' ? null : 'resumo';
                            });
                          },
                          opcoes: [
                            for (final freq in FrequenciaResumoGerente.values)
                              OpcaoSeletor(valor: freq, rotulo: freq.rotulo),
                          ],
                          aoSelecionar: (nova) async {
                            // Salva a periodicidade escolhida pelo gerente e fecha o menu de opções.
                            await servico.definirFrequenciaResumoGerente(nova);
                            if (mounted) setState(() => _seletorAberto = null);
                          },
                        ),
                        const SizedBox(height: 12),
                        Align(
                          alignment: Alignment.centerRight,
                          child: OutlinedButton.icon(
                            key: const Key(
                              'botao_enviar_resumo_autorizacoes_agora',
                            ),
                            onPressed: () async {
                              // Força o envio imediato ignorando o intervalo agendado.
                              await servico.verificarResumoAutorizacoesGerente(
                                sessao: widget.sessao,
                                solicitacoes: widget.solicitacoesDepartamento,
                                ordensCompra: widget.ordensCompra,
                                forcarEnvioImediato: true,
                              );
                              if (!context.mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'Resumo de pendências enviado para a barra de notificações do aparelho.',
                                  ),
                                  backgroundColor: CoresAquisio.sucesso,
                                  behavior: SnackBarBehavior.floating,
                                ),
                              );
                            },
                            icon: SvgPicture.asset(
                              'assets/icones/iconeNotificacao.svg',
                              width: 15,
                              height: 15,
                              colorFilter: const ColorFilter.mode(
                                CoresAquisio.primaria,
                                BlendMode.srcIn,
                              ),
                            ),
                            label: const Text('Receber resumo agora'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }
}
