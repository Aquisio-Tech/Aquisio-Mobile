import 'package:flutter/material.dart';

import '../../model/notificacao.dart';
import '../../model/sessao.dart';
import '../../model/solicitacao.dart';
import '../estabelecimento/tela_selecao_estabelecimento.dart';
import '../login/tela_login.dart';
import '../recuperacao_senha/tela_alterar_senha.dart';
import '../tema/cores.dart';
import '../widgets/marca_aquisio.dart';

/// Versão inicial da tela principal do funcionário e gestor no AQUISIO Mobile.
///
/// Reúne o resumo das solicitações do departamento por status, as pendências
/// de autorização conforme o perfil, o contador de notificações não lidas,
/// a faixa de status da conexão e os atalhos para as listas principais.
class TelaInicio extends StatefulWidget {
  const TelaInicio({
    super.key,
    required this.sessao,
    this.estabelecimentos = OpcaoEstabelecimento.padrao,
    this.semConexaoInicial = false,
  });

  final Sessao sessao;
  final List<OpcaoEstabelecimento> estabelecimentos;
  final bool semConexaoInicial;

  @override
  State<TelaInicio> createState() => _TelaInicioState();
}

class _TelaInicioState extends State<TelaInicio> {
  late Sessao _sessao;
  late bool _semConexao;
  late List<Solicitacao> _solicitacoesSetor;
  late List<Notificacao> _notificacoes;

  int _indiceAba = 0;
  String? _filtroStatusSolicitacao;
  bool _sincronizando = false;

  @override
  void initState() {
    super.initState();
    _sessao = widget.sessao;
    _semConexao = widget.semConexaoInicial;
    _solicitacoesSetor = _criarSolicitacoesIniciais(_sessao);
    _notificacoes = _criarNotificacoesIniciais();
  }

  List<Solicitacao> _criarSolicitacoesIniciais(Sessao sessao) {
    final agora = DateTime.now();
    final deptoId = sessao.departamentoId ?? 10;

    return [
      Solicitacao(
        idLocal: 1,
        idServidor: 142,
        numero: 142,
        departamentoId: deptoId,
        solicitanteNome: sessao.nome,
        justificativa: 'Reposição de insumos operacionais da quinzena',
        status: 'aberto',
        situacaoEnvio: 'sincronizado',
        dataAbertura: agora.subtract(const Duration(hours: 3)),
      ),
      Solicitacao(
        idLocal: 2,
        idServidor: 139,
        numero: 139,
        departamentoId: deptoId,
        solicitanteNome: sessao.nome,
        justificativa: 'Substituição de periféricos e cabos de rede',
        status: 'autorizado',
        autorizadoPor: 'Coordenação Setorial',
        dataAutorizacao: agora.subtract(const Duration(days: 1)),
        situacaoEnvio: 'sincronizado',
        dataAbertura: agora.subtract(const Duration(days: 2)),
      ),
      Solicitacao(
        idLocal: 3,
        idServidor: 135,
        numero: 135,
        departamentoId: deptoId,
        solicitanteNome: 'Equipe ${sessao.departamentoNome ?? 'Operações'}',
        justificativa: 'Materiais de expediente e etiquetas térmicas',
        status: 'aberto',
        situacaoEnvio: 'sincronizado',
        dataAbertura: agora.subtract(const Duration(days: 3)),
      ),
      Solicitacao(
        idLocal: 4,
        idServidor: 128,
        numero: 128,
        departamentoId: deptoId,
        solicitanteNome: sessao.nome,
        justificativa: 'Equipamentos de proteção individual (EPI)',
        status: 'concluido',
        situacaoEnvio: 'sincronizado',
        dataAbertura: agora.subtract(const Duration(days: 7)),
      ),
      Solicitacao(
        idLocal: 5,
        departamentoId: deptoId,
        solicitanteNome: sessao.nome,
        justificativa: 'Cartuchos e toners reserva para impressoras',
        status: 'aberto',
        situacaoEnvio: 'aguardando_envio',
        dataAbertura: agora.subtract(const Duration(minutes: 25)),
      ),
    ];
  }

  List<Notificacao> _criarNotificacoesIniciais() {
    final agora = DateTime.now();
    return [
      Notificacao(
        id: 1,
        assunto: 'Solicitação #139 autorizada',
        mensagem: 'Os itens da solicitação #139 foram liberados para o setor de compras.',
        categoria: 'solicitacao',
        lida: false,
        data: agora.subtract(const Duration(hours: 1)),
        referenciaTipo: 'solicitacao',
        referenciaId: 139,
      ),
      Notificacao(
        id: 2,
        assunto: 'Cotação iniciada para #139',
        mensagem: 'O comprador iniciou a coleta de propostas com fornecedores homologados.',
        categoria: 'cotacao',
        lida: false,
        data: agora.subtract(const Duration(hours: 4)),
        referenciaTipo: 'solicitacao',
        referenciaId: 139,
      ),
      Notificacao(
        id: 3,
        assunto: 'Solicitação #128 concluída',
        mensagem: 'Todos os itens solicitados foram entregues ao almoxarifado.',
        categoria: 'solicitacao',
        lida: true,
        data: agora.subtract(const Duration(days: 2)),
        referenciaTipo: 'solicitacao',
        referenciaId: 128,
      ),
    ];
  }

  bool get _exibeAbaAutorizacoes =>
      _sessao.podeAutorizarSolicitacoes || _sessao.podeAutorizarOrdensCompra;

  int get _indiceAbaPerfil => _exibeAbaAutorizacoes ? 4 : 3;

  int get _naoLidas => _notificacoes.where((n) => !n.lida).length;

  int _contarPorStatus(String status) =>
      _solicitacoesSetor.where((s) => s.status == status).length;

  int get _aguardandoEnvio =>
      _solicitacoesSetor.where((s) => s.pendenteSincronizacao).length;

  String get _primeiroNome {
    final partes = _sessao.nome.trim().split(RegExp(r'\s+'));
    return partes.isNotEmpty && partes.first.isNotEmpty
        ? partes.first
        : 'Colaborador';
  }

  String get _rotuloPerfil {
    if (_sessao.podeAutorizarOrdensCompra && _sessao.perfil == 'gerente') {
      return 'Gerente de Compras';
    }
    return switch (_sessao.perfil) {
      'gerente' => 'Gerente de Departamento',
      'comprador' => 'Comprador',
      'administrador' || 'superadmin' => 'Administrador',
      'contabilidade' => 'Contabilidade',
      'cadastrador' => 'Cadastrador',
      _ => 'Funcionário Solicitante',
    };
  }

  String _formatarHorario(DateTime? data) {
    final alvo = data ?? DateTime.now();
    final h = alvo.hour.toString().padLeft(2, '0');
    final m = alvo.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  Future<void> _sincronizarAgora() async {
    if (_semConexao) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Sem conexão no momento. As pendências serão enviadas assim que a internet voltar.',
          ),
          backgroundColor: CoresAquisio.aviso,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    setState(() => _sincronizando = true);
    await Future.delayed(const Duration(milliseconds: 650));
    if (!mounted) return;

    setState(() {
      _sincronizando = false;
      _sessao = Sessao(
        usuarioId: _sessao.usuarioId,
        nome: _sessao.nome,
        email: _sessao.email,
        perfil: _sessao.perfil,
        permissoes: _sessao.permissoes,
        empresaId: _sessao.empresaId,
        departamentoId: _sessao.departamentoId,
        departamentoNome: _sessao.departamentoNome,
        departamentoCodigo: _sessao.departamentoCodigo,
        estabelecimentoId: _sessao.estabelecimentoId,
        estabelecimentoNome: _sessao.estabelecimentoNome,
        ultimaSincronizacao: DateTime.now(),
      );
    });

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Dados sincronizados com o servidor.'),
        backgroundColor: CoresAquisio.sucesso,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _trocarEstabelecimento() async {
    final escolhido = await Navigator.of(context).push<OpcaoEstabelecimento>(
      MaterialPageRoute<OpcaoEstabelecimento>(
        builder: (_) => TelaSelecaoEstabelecimento(
          sessao: _sessao,
          estabelecimentos: widget.estabelecimentos,
          modoTroca: true,
        ),
      ),
    );

    if (escolhido == null || !mounted) return;

    setState(() {
      _sessao = Sessao(
        usuarioId: _sessao.usuarioId,
        nome: _sessao.nome,
        email: _sessao.email,
        perfil: _sessao.perfil,
        permissoes: _sessao.permissoes,
        empresaId: _sessao.empresaId,
        departamentoId: _sessao.departamentoId,
        departamentoNome: _sessao.departamentoNome,
        departamentoCodigo: _sessao.departamentoCodigo,
        estabelecimentoId: escolhido.id,
        estabelecimentoNome: escolhido.nomeFormatado,
        ultimaSincronizacao: DateTime.now(),
      );
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Estabelecimento alterado para ${escolhido.nome}.'),
        backgroundColor: CoresAquisio.primaria,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _irParaSolicitacoes({String? status}) {
    setState(() {
      _filtroStatusSolicitacao = status;
      _indiceAba = 2;
    });
  }

  void _abrirCentralNotificacoes() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: CoresAquisio.superficie,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, atualizarModal) {
            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Central de Notificações',
                            style: TextStyle(
                              fontFamily: 'Montserrat',
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                              color: CoresAquisio.texto,
                            ),
                          ),
                        ),
                        if (_naoLidas > 0)
                          TextButton(
                            onPressed: () {
                              setState(() {
                                _notificacoes = _notificacoes
                                    .map(
                                      (n) => Notificacao(
                                        id: n.id,
                                        assunto: n.assunto,
                                        mensagem: n.mensagem,
                                        categoria: n.categoria,
                                        lida: true,
                                        data: n.data,
                                        dataLeitura: DateTime.now(),
                                        referenciaTipo: n.referenciaTipo,
                                        referenciaId: n.referenciaId,
                                      ),
                                    )
                                    .toList();
                              });
                              atualizarModal(() {});
                            },
                            child: const Text('Marcar todas como lidas'),
                          ),
                      ],
                    ),
                    const Divider(color: CoresAquisio.borda),
                    const SizedBox(height: 6),
                    for (final item in _notificacoes) ...[
                      Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: item.lida
                              ? CoresAquisio.superficieCampo
                              : CoresAquisio.primariaClara,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: item.lida
                                ? CoresAquisio.borda
                                : CoresAquisio.infoBorda,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    item.assunto,
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: item.lida
                                          ? FontWeight.w600
                                          : FontWeight.w700,
                                      color: CoresAquisio.texto,
                                    ),
                                  ),
                                ),
                                if (!item.lida)
                                  Container(
                                    width: 8,
                                    height: 8,
                                    decoration: const BoxDecoration(
                                      color: CoresAquisio.primaria,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              item.mensagem,
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: CoresAquisio.textoSecundario,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _confirmarSaida() async {
    final pendentes = _aguardandoEnvio;

    final confirmar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: CoresAquisio.superficie,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text(
          'Sair do AQUISIO',
          style: TextStyle(
            fontFamily: 'Montserrat',
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
        ),
        content: Text(
          pendentes > 0
              ? 'Há $pendentes solicitação(ões) aguardando envio para o servidor. Ao sair, os dados locais deste aparelho serão apagados. Deseja realmente sair?'
              : 'Ao encerrar a sessão, os dados locais guardados no aparelho serão limpos. Deseja sair da sua conta?',
          style: const TextStyle(
            fontSize: 14,
            height: 1.45,
            color: CoresAquisio.textoSecundario,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: FilledButton.styleFrom(backgroundColor: CoresAquisio.erro),
            child: const Text('Sair'),
          ),
        ],
      ),
    );

    if (confirmar != true || !mounted) return;

    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute<void>(builder: (_) => const TelaLogin()),
      (_) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: CoresAquisio.fundo,
      appBar: _construirCabecalho(),
      body: Column(
        children: [
          _faixaConexaoESincronizacao(),
          Expanded(child: _construirCorpoAba()),
        ],
      ),
      bottomNavigationBar: _construirBarraNavegacao(),
    );
  }

  PreferredSizeWidget _construirCabecalho() {
    final nomeUnidade =
        _sessao.estabelecimentoNome ?? '001 — Matriz Administrativa';

    return AppBar(
      backgroundColor: CoresAquisio.superficie,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      automaticallyImplyLeading: false,
      titleSpacing: 16,
      title: Row(
        children: [
          const MarcaAquisio(alturaLogo: 26, tamanhoNome: 18),
          const SizedBox(width: 10),
          Expanded(
            child: Align(
              alignment: Alignment.centerRight,
              child: InkWell(
                onTap: _trocarEstabelecimento,
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: CoresAquisio.superficieCampo,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: CoresAquisio.borda),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.business_rounded,
                        size: 15,
                        color: CoresAquisio.primaria,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          nomeUnidade,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: CoresAquisio.textoSecundario,
                          ),
                        ),
                      ),
                      const SizedBox(width: 2),
                      const Icon(
                        Icons.keyboard_arrow_down_rounded,
                        size: 16,
                        color: CoresAquisio.textoSuave,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      actions: [
        Padding(
          padding: const EdgeInsets.only(right: 8),
          child: IconButton(
            onPressed: _abrirCentralNotificacoes,
            tooltip: 'Notificações',
            icon: Badge(
              isLabelVisible: _naoLidas > 0,
              label: Text('$_naoLidas'),
              backgroundColor: CoresAquisio.erro,
              child: const Icon(
                Icons.notifications_none_rounded,
                color: CoresAquisio.textoSecundario,
              ),
            ),
          ),
        ),
      ],
      bottom: const PreferredSize(
        preferredSize: Size.fromHeight(1),
        child: Divider(height: 1, color: CoresAquisio.borda),
      ),
    );
  }

  Widget _faixaConexaoESincronizacao() {
    final horario = _formatarHorario(_sessao.ultimaSincronizacao);

    if (_semConexao) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: const BoxDecoration(
          color: CoresAquisio.avisoFundo,
          border: Border(bottom: BorderSide(color: CoresAquisio.avisoBorda)),
        ),
        child: Row(
          children: [
            const Icon(
              Icons.wifi_off_rounded,
              size: 16,
              color: CoresAquisio.aviso,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Sem conexão • Última atualização às $horario',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: CoresAquisio.aviso,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      decoration: const BoxDecoration(
        color: CoresAquisio.superficieSuave,
        border: Border(bottom: BorderSide(color: CoresAquisio.borda)),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.cloud_done_outlined,
            size: 15,
            color: CoresAquisio.sucesso,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              'Conectado • Última atualização às $horario',
              style: const TextStyle(
                fontSize: 12,
                color: CoresAquisio.textoSuave,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          InkWell(
            onTap: _sincronizando ? null : _sincronizarAgora,
            borderRadius: BorderRadius.circular(6),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.sync_rounded,
                    size: 14,
                    color: _sincronizando
                        ? CoresAquisio.dica
                        : CoresAquisio.primaria,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    _sincronizando ? 'Sincronizando...' : 'Atualizar',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: _sincronizando
                          ? CoresAquisio.dica
                          : CoresAquisio.primaria,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _construirCorpoAba() {
    if (_indiceAba == 0) return _abaInicio();
    if (_indiceAba == 1) return _abaProdutosInicial();
    if (_indiceAba == 2) return _abaSolicitacoesInicial();
    if (_exibeAbaAutorizacoes && _indiceAba == 3) {
      return _abaAutorizacoesInicial();
    }
    return _abaPerfil();
  }

  Widget _abaInicio() {
    return RefreshIndicator(
      color: CoresAquisio.primaria,
      onRefresh: _sincronizarAgora,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          _cartaoBoasVindas(),
          const SizedBox(height: 20),
          _cabecalhoSecao(
            titulo: 'Solicitações do Departamento',
            acaoRotulo: 'Ver todas',
            aoTocarAcao: () => _irParaSolicitacoes(),
          ),
          const SizedBox(height: 10),
          _gradeStatusSolicitacoes(),
          if (_exibeAbaAutorizacoes) ...[
            const SizedBox(height: 20),
            _cabecalhoSecao(
              titulo: 'Pendências de Autorização',
              acaoRotulo: 'Abrir fila',
              aoTocarAcao: () => setState(() => _indiceAba = 3),
            ),
            const SizedBox(height: 10),
            _secaoAutorizacoesPendentes(),
          ],
          const SizedBox(height: 20),
          _cabecalhoSecao(
            titulo: 'Avisos e Notificações',
            acaoRotulo: 'Abrir central',
            aoTocarAcao: _abrirCentralNotificacoes,
          ),
          const SizedBox(height: 10),
          _cartaoResumoNotificacoes(),
          const SizedBox(height: 20),
          _cabecalhoSecao(
            titulo: 'Movimentações Recentes',
            acaoRotulo: 'Acompanhar',
            aoTocarAcao: () => _irParaSolicitacoes(),
          ),
          const SizedBox(height: 10),
          _cartaoSolicitacoesRecentes(),
          const SizedBox(height: 12),
        ],
      ),
    );
  }

  Widget _cartaoBoasVindas() {
    final nomeDepto = _sessao.departamentoNome ?? 'Operações e Suprimentos';

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: CoresAquisio.superficie,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: CoresAquisio.borda),
        boxShadow: const [
          BoxShadow(
            color: Color(0x080F172A),
            blurRadius: 14,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                'Olá, $_primeiroNome',
                style: const TextStyle(
                  fontFamily: 'Montserrat',
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: CoresAquisio.texto,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: CoresAquisio.primariaClara,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: CoresAquisio.infoBorda),
                ),
                child: Text(
                  _rotuloPerfil,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: CoresAquisio.primaria,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              const Icon(
                Icons.groups_2_outlined,
                size: 16,
                color: CoresAquisio.textoSuave,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Setor: $nomeDepto',
                  style: const TextStyle(
                    fontSize: 13,
                    color: CoresAquisio.textoSecundario,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              FilledButton.icon(
                onPressed: () => _irParaSolicitacoes(),
                icon: const Icon(Icons.add_rounded, size: 19),
                label: const Text(
                  'Nova solicitação',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                style: FilledButton.styleFrom(
                  backgroundColor: CoresAquisio.primaria,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
              OutlinedButton.icon(
                onPressed: () => setState(() => _indiceAba = 1),
                icon: const Icon(Icons.search_rounded, size: 18),
                label: const Text(
                  'Buscar produtos',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: CoresAquisio.textoSecundario,
                  side: const BorderSide(color: CoresAquisio.bordaCampo),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _gradeStatusSolicitacoes() {
    final abertas = _contarPorStatus('aberto');
    final autorizadas = _contarPorStatus('autorizado');
    final concluidas = _contarPorStatus('concluido');
    final pendentesEnvio = _aguardandoEnvio;

    return LayoutBuilder(
      builder: (context, constraints) {
        final larguraCard = (constraints.maxWidth - 12) / 2;
        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            SizedBox(
              width: larguraCard,
              child: _cartaoIndicadorStatus(
                rotulo: 'Em aberto',
                valor: '$abertas',
                detalhe: 'Aguardando gerência',
                corDestaque: CoresAquisio.primaria,
                corFundoIcone: CoresAquisio.primariaClara,
                icone: Icons.pending_actions_rounded,
                aoTocar: () => _irParaSolicitacoes(status: 'aberto'),
              ),
            ),
            SizedBox(
              width: larguraCard,
              child: _cartaoIndicadorStatus(
                rotulo: 'Autorizadas',
                valor: '$autorizadas',
                detalhe: 'Em cotação / compras',
                corDestaque: CoresAquisio.sucesso,
                corFundoIcone: CoresAquisio.sucessoFundo,
                icone: Icons.verified_outlined,
                aoTocar: () => _irParaSolicitacoes(status: 'autorizado'),
              ),
            ),
            SizedBox(
              width: larguraCard,
              child: _cartaoIndicadorStatus(
                rotulo: 'Concluídas',
                valor: '$concluidas',
                detalhe: 'Atendidas no setor',
                corDestaque: CoresAquisio.textoSecundario,
                corFundoIcone: CoresAquisio.superficieSuave,
                icone: Icons.inventory_2_outlined,
                aoTocar: () => _irParaSolicitacoes(status: 'concluido'),
              ),
            ),
            SizedBox(
              width: larguraCard,
              child: _cartaoIndicadorStatus(
                rotulo: 'Aguardando envio',
                valor: '$pendentesEnvio',
                detalhe: 'Fila sem conexão',
                corDestaque: CoresAquisio.aviso,
                corFundoIcone: CoresAquisio.avisoFundo,
                icone: Icons.cloud_upload_outlined,
                aoTocar: () => _irParaSolicitacoes(status: 'aguardando_envio'),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _cartaoIndicadorStatus({
    required String rotulo,
    required String valor,
    required String detalhe,
    required Color corDestaque,
    required Color corFundoIcone,
    required IconData icone,
    required VoidCallback aoTocar,
  }) {
    return InkWell(
      onTap: aoTocar,
      borderRadius: BorderRadius.circular(14),
      child: Container(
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
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    color: corFundoIcone,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(icone, size: 18, color: corDestaque),
                ),
                const Icon(
                  Icons.chevron_right_rounded,
                  size: 18,
                  color: CoresAquisio.dica,
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              valor,
              style: const TextStyle(
                fontFamily: 'Montserrat',
                fontSize: 24,
                fontWeight: FontWeight.w700,
                color: CoresAquisio.texto,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              rotulo,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: CoresAquisio.textoSecundario,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              detalhe,
              style: const TextStyle(
                fontSize: 11.5,
                color: CoresAquisio.textoSuave,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _secaoAutorizacoesPendentes() {
    return Column(
      children: [
        if (_sessao.podeAutorizarSolicitacoes)
          _cartaoAtalhoPendencia(
            titulo: 'Autorização de Solicitações',
            subtitulo:
                '${_contarPorStatus('aberto')} solicitações abertas do departamento aguardam avaliação.',
            quantidade: _contarPorStatus('aberto'),
            icone: Icons.fact_check_outlined,
            aoTocar: () => setState(() => _indiceAba = 3),
          ),
        if (_sessao.podeAutorizarSolicitacoes &&
            _sessao.podeAutorizarOrdensCompra)
          const SizedBox(height: 10),
        if (_sessao.podeAutorizarOrdensCompra)
          _cartaoAtalhoPendencia(
            titulo: 'Autorização de Ordens de Compra',
            subtitulo: '2 ordens montadas pelos compradores aguardam liberação para envio ao fornecedor.',
            quantidade: 2,
            icone: Icons.receipt_long_outlined,
            aoTocar: () => setState(() => _indiceAba = 3),
          ),
      ],
    );
  }

  Widget _cartaoAtalhoPendencia({
    required String titulo,
    required String subtitulo,
    required int quantidade,
    required IconData icone,
    required VoidCallback aoTocar,
  }) {
    return InkWell(
      onTap: aoTocar,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: CoresAquisio.superficie,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: CoresAquisio.borda),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: CoresAquisio.avisoFundo,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: CoresAquisio.avisoBorda),
              ),
              child: Icon(icone, size: 20, color: CoresAquisio.aviso),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    titulo,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: CoresAquisio.texto,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitulo,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: CoresAquisio.textoSuave,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
              decoration: BoxDecoration(
                color: CoresAquisio.avisoFundo,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: CoresAquisio.avisoBorda),
              ),
              child: Text(
                '$quantidade',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: CoresAquisio.aviso,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _cartaoResumoNotificacoes() {
    final recente = _notificacoes.firstOrNull;

    return InkWell(
      onTap: _abrirCentralNotificacoes,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: CoresAquisio.superficie,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: CoresAquisio.borda),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: _naoLidas > 0
                    ? CoresAquisio.primariaClara
                    : CoresAquisio.superficieSuave,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                Icons.notifications_active_outlined,
                size: 20,
                color: _naoLidas > 0
                    ? CoresAquisio.primaria
                    : CoresAquisio.textoSuave,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _naoLidas > 0
                        ? '$_naoLidas notificação(ões) não lida(s)'
                        : 'Todas as notificações foram lidas',
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: CoresAquisio.texto,
                    ),
                  ),
                  if (recente != null) ...[
                    const SizedBox(height: 3),
                    Text(
                      recente.assunto,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: CoresAquisio.textoSuave,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const Icon(
              Icons.chevron_right_rounded,
              color: CoresAquisio.textoSuave,
            ),
          ],
        ),
      ),
    );
  }

  Widget _cartaoSolicitacoesRecentes() {
    final recentes = _solicitacoesSetor.take(3).toList();

    return Container(
      decoration: BoxDecoration(
        color: CoresAquisio.superficie,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: CoresAquisio.borda),
      ),
      child: Column(
        children: [
          for (int i = 0; i < recentes.length; i++) ...[
            if (i > 0) const Divider(height: 1, color: CoresAquisio.borda),
            _linhaSolicitacao(recentes[i]),
          ],
        ],
      ),
    );
  }

  Widget _linhaSolicitacao(Solicitacao sol) {
    final codigo = sol.numero != null ? 'SOL #${sol.numero}' : 'Rascunho local';
    final aguardaEnvio = sol.pendenteSincronizacao;

    return InkWell(
      onTap: () => _irParaSolicitacoes(
        status: aguardaEnvio ? 'aguardando_envio' : sol.status,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    codigo,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: CoresAquisio.primaria,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    sol.justificativa,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      color: CoresAquisio.texto,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            _pilulaStatus(aguardaEnvio ? 'aguardando_envio' : sol.status),
          ],
        ),
      ),
    );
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

  Widget _cabecalhoSecao({
    required String titulo,
    required String acaoRotulo,
    required VoidCallback aoTocarAcao,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Text(
            titulo,
            style: const TextStyle(
              fontFamily: 'Montserrat',
              fontSize: 14.5,
              fontWeight: FontWeight.w700,
              color: CoresAquisio.texto,
            ),
          ),
        ),
        TextButton(
          onPressed: aoTocarAcao,
          style: TextButton.styleFrom(
            foregroundColor: CoresAquisio.primaria,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            minimumSize: Size.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          child: Text(
            acaoRotulo,
            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }

  Widget _abaProdutosInicial() {
    return _secaoEmConstrucao(
      icone: Icons.inventory_2_outlined,
      titulo: 'Catálogo de Produtos',
      descricao: 'Pesquisa por código, nome ou descrição com busca aninhada por categoria, disponível também sem internet.',
    );
  }

  Widget _abaSolicitacoesInicial() {
    final listaFiltrada = _filtroStatusSolicitacao == null
        ? _solicitacoesSetor
        : _solicitacoesSetor.where((s) {
            if (_filtroStatusSolicitacao == 'aguardando_envio') {
              return s.pendenteSincronizacao;
            }
            return s.status == _filtroStatusSolicitacao;
          }).toList();

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                'Solicitações do Setor',
                style: TextStyle(
                  fontFamily: 'Montserrat',
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: CoresAquisio.texto,
                ),
              ),
            ),
            if (_filtroStatusSolicitacao != null)
              TextButton(
                onPressed: () =>
                    setState(() => _filtroStatusSolicitacao = null),
                child: const Text('Limpar filtro'),
              ),
          ],
        ),
        const SizedBox(height: 12),
        Container(
          decoration: BoxDecoration(
            color: CoresAquisio.superficie,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: CoresAquisio.borda),
          ),
          child: listaFiltrada.isEmpty
              ? const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(
                    child: Text(
                      'Nenhuma solicitação encontrada para este status.',
                      style: TextStyle(color: CoresAquisio.textoSuave),
                    ),
                  ),
                )
              : Column(
                  children: [
                    for (int i = 0; i < listaFiltrada.length; i++) ...[
                      if (i > 0)
                        const Divider(height: 1, color: CoresAquisio.borda),
                      _linhaSolicitacao(listaFiltrada[i]),
                    ],
                  ],
                ),
        ),
      ],
    );
  }

  Widget _abaAutorizacoesInicial() {
    return _secaoEmConstrucao(
      icone: Icons.fact_check_outlined,
      titulo: 'Central de Autorizações',
      descricao: 'Avaliação de solicitações abertas da equipe e liberação de ordens de compra antes do envio ao fornecedor.',
    );
  }

  Widget _abaPerfil() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: CoresAquisio.superficie,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: CoresAquisio.borda),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _sessao.nome,
                style: const TextStyle(
                  fontFamily: 'Montserrat',
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: CoresAquisio.texto,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                _sessao.email,
                style: const TextStyle(
                  fontSize: 13.5,
                  color: CoresAquisio.textoSuave,
                ),
              ),
              const SizedBox(height: 14),
              const Divider(height: 1, color: CoresAquisio.borda),
              const SizedBox(height: 12),
              _linhaDadoPerfil('Perfil', _rotuloPerfil),
              const SizedBox(height: 8),
              _linhaDadoPerfil(
                'Departamento',
                _sessao.departamentoNome ?? 'Operações e Suprimentos',
              ),
              const SizedBox(height: 8),
              _linhaDadoPerfil(
                'Estabelecimento ativo',
                _sessao.estabelecimentoNome ?? '001 — Matriz Administrativa',
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Container(
          decoration: BoxDecoration(
            color: CoresAquisio.superficie,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: CoresAquisio.borda),
          ),
          child: Column(
            children: [
              ListTile(
                leading: const Icon(
                  Icons.business_rounded,
                  color: CoresAquisio.primaria,
                ),
                title: const Text(
                  'Trocar estabelecimento',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                ),
                subtitle: const Text(
                  'Alternar entre matriz e filiais vinculadas',
                  style: TextStyle(fontSize: 12.5),
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: _trocarEstabelecimento,
              ),
              const Divider(height: 1, color: CoresAquisio.borda),
              ListTile(
                leading: const Icon(
                  Icons.lock_reset_rounded,
                  color: CoresAquisio.primaria,
                ),
                title: const Text(
                  'Trocar senha',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                ),
                subtitle: const Text(
                  'Atualizar credencial de acesso corporativo',
                  style: TextStyle(fontSize: 12.5),
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const TelaAlterarSenha(),
                    ),
                  );
                },
              ),
              const Divider(height: 1, color: CoresAquisio.borda),
              ListTile(
                leading: const Icon(
                  Icons.sync_rounded,
                  color: CoresAquisio.primaria,
                ),
                title: const Text(
                  'Sincronizar manualmente',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  'Última sincronização às ${_formatarHorario(_sessao.ultimaSincronizacao)}',
                  style: const TextStyle(fontSize: 12.5),
                ),
                onTap: _sincronizarAgora,
              ),
              const Divider(height: 1, color: CoresAquisio.borda),
              SwitchListTile(
                secondary: Icon(
                  _semConexao ? Icons.wifi_off_rounded : Icons.wifi_rounded,
                  color: _semConexao
                      ? CoresAquisio.aviso
                      : CoresAquisio.sucesso,
                ),
                title: const Text(
                  'Modo sem conexão',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                ),
                subtitle: const Text(
                  'Exibe a faixa de operação sem internet no topo',
                  style: TextStyle(fontSize: 12.5),
                ),
                value: _semConexao,
                activeThumbColor: CoresAquisio.aviso,
                onChanged: (valor) => setState(() => _semConexao = valor),
              ),
              const Divider(height: 1, color: CoresAquisio.borda),
              ListTile(
                leading: const Icon(
                  Icons.logout_rounded,
                  color: CoresAquisio.erro,
                ),
                title: const Text(
                  'Sair do aplicativo',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: CoresAquisio.erro,
                  ),
                ),
                onTap: _confirmarSaida,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _linhaDadoPerfil(String rotulo, String valor) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 2,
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
          flex: 3,
          child: Text(
            valor,
            textAlign: TextAlign.right,
            style: const TextStyle(
              fontSize: 13,
              color: CoresAquisio.texto,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }

  Widget _secaoEmConstrucao({
    required IconData icone,
    required String titulo,
    required String descricao,
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: CoresAquisio.superficie,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: CoresAquisio.borda),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: CoresAquisio.primariaClara,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(icone, size: 28, color: CoresAquisio.primaria),
                ),
                const SizedBox(height: 16),
                Text(
                  titulo,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontFamily: 'Montserrat',
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: CoresAquisio.texto,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  descricao,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 13.5,
                    height: 1.45,
                    color: CoresAquisio.textoSuave,
                  ),
                ),
                const SizedBox(height: 18),
                OutlinedButton.icon(
                  onPressed: () => setState(() => _indiceAba = 0),
                  icon: const Icon(Icons.home_outlined, size: 18),
                  label: const Text('Voltar ao Início'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _construirBarraNavegacao() {
    final destinos = <NavigationDestination>[
      const NavigationDestination(
        icon: Icon(Icons.home_outlined),
        selectedIcon: Icon(Icons.home_rounded, color: CoresAquisio.primaria),
        label: 'Início',
      ),
      const NavigationDestination(
        icon: Icon(Icons.inventory_2_outlined),
        selectedIcon: Icon(
          Icons.inventory_2_rounded,
          color: CoresAquisio.primaria,
        ),
        label: 'Produtos',
      ),
      const NavigationDestination(
        icon: Icon(Icons.assignment_outlined),
        selectedIcon: Icon(
          Icons.assignment_rounded,
          color: CoresAquisio.primaria,
        ),
        label: 'Solicitações',
      ),
      if (_exibeAbaAutorizacoes)
        const NavigationDestination(
          icon: Icon(Icons.fact_check_outlined),
          selectedIcon: Icon(
            Icons.fact_check_rounded,
            color: CoresAquisio.primaria,
          ),
          label: 'Autorizações',
        ),
      const NavigationDestination(
        icon: Icon(Icons.person_outline_rounded),
        selectedIcon: Icon(Icons.person_rounded, color: CoresAquisio.primaria),
        label: 'Perfil',
      ),
    ];

    final indiceSeguro = _indiceAba > _indiceAbaPerfil ? 0 : _indiceAba;

    return Container(
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: CoresAquisio.borda)),
      ),
      child: NavigationBar(
        selectedIndex: indiceSeguro,
        onDestinationSelected: (novoIndice) =>
            setState(() => _indiceAba = novoIndice),
        backgroundColor: CoresAquisio.superficie,
        indicatorColor: CoresAquisio.primariaClara,
        surfaceTintColor: Colors.transparent,
        height: 66,
        destinations: destinos,
      ),
    );
  }
}
