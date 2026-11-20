import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../data/auth_api_client.dart';
import '../../data/notificacao_sistema_service.dart';
import '../../data/token_storage.dart';
import '../../model/notificacao.dart';
import '../../model/ordem_compra.dart';
import '../../model/ordem_compra_item.dart';
import '../../model/sessao.dart';
import '../../model/solicitacao.dart';
import '../../model/solicitacao_item.dart';
import '../../repository/aquisio_repository.dart';
import '../../repository/auth_repository.dart';
import '../autorizacoes/tela_autorizacoes.dart';
import '../autorizacoes/tela_detalhe_ordem_compra.dart';
import '../estabelecimento/tela_selecao_estabelecimento.dart';
import '../login/tela_login.dart';
import '../produtos/tela_busca_produtos.dart';
import '../recuperacao_senha/tela_alterar_senha.dart';
import '../solicitacoes/tela_detalhe_solicitacao.dart';
import '../solicitacoes/tela_formulario_solicitacao.dart';
import '../solicitacoes/tela_solicitacoes.dart';
import '../tema/cores.dart';
import '../widgets/fundo_quadriculado.dart';
import '../widgets/marca_aquisio.dart';
import '../widgets/menu_navegacao.dart';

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
    this.semConexaoInicial,
  });

  final Sessao sessao;
  final List<OpcaoEstabelecimento> estabelecimentos;
  final bool? semConexaoInicial;

  @override
  State<TelaInicio> createState() => _TelaInicioState();
}

class _TelaInicioState extends State<TelaInicio> with WidgetsBindingObserver {
  late Sessao _sessao;
  late bool _semConexao;
  late List<Solicitacao> _solicitacoesDepartamento;
  late List<Notificacao> _notificacoes;
  late List<OrdemCompra> _ordensCompra;
  late List<OpcaoEstabelecimento> _estabelecimentos;

  int _indiceAba = 0;
  String? _filtroStatusSolicitacao;
  AbaModuloAutorizacao? _abaAutorizacoesSelecionada;
  bool _sincronizando = false;
  Timer? _monitorConexao;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _sessao = widget.sessao;
    _semConexao = widget.semConexaoInicial ?? false;
    _estabelecimentos = List<OpcaoEstabelecimento>.from(widget.estabelecimentos);

    if (AquisioRepository.instance.modoTesteOffline) {
      _solicitacoesDepartamento = _criarSolicitacoesIniciais(_sessao);
      _notificacoes = _criarNotificacoesIniciais();
      _ordensCompra = _criarOrdensCompraIniciais();
      NotificacaoSistemaService.instance.registrarEstadoBase(
        solicitacoes: _solicitacoesDepartamento,
        ordensCompra: _ordensCompra,
        notificacoes: _notificacoes,
      );
    } else {
      _solicitacoesDepartamento = [];
      _notificacoes = [];
      _ordensCompra = [];
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _sincronizarAgora(silencioso: true);
        }
      });
    }

    NotificacaoSistemaService.instance.inicializarParaSessao(_sessao).then((_) {
      if (mounted) setState(() {});
    });

    if (widget.semConexaoInicial == null &&
        !Platform.environment.containsKey('FLUTTER_TEST')) {
      _verificarConexaoAutomaticamente();
      _monitorConexao = Timer.periodic(
        const Duration(seconds: 20),
        (_) => _verificarConexaoAutomaticamente(),
      );
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _monitorConexao?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        widget.semConexaoInicial == null &&
        !Platform.environment.containsKey('FLUTTER_TEST')) {
      _verificarConexaoAutomaticamente();
    }
  }

  Future<bool> _possuiInternetAtiva() async {
    try {
      return await AquisioRepository.instance.verificarConexaoApi();
    } catch (_) {
      return false;
    }
  }

  Future<void> _verificarConexaoAutomaticamente() async {
    final conectado = await _possuiInternetAtiva();
    if (!mounted) return;

    final estavaSemConexao = _semConexao;
    if (estavaSemConexao != !conectado) {
      setState(() => _semConexao = !conectado);
    }

    if (estavaSemConexao && conectado) {
      await _sincronizarAgora(silencioso: true);
    }
  }

  Widget _iconeSvg(String nomeArquivo, {double tamanho = 18, Color? cor}) {
    return SvgPicture.asset(
      'assets/icones/$nomeArquivo',
      width: tamanho,
      height: tamanho,
      fit: BoxFit.contain,
      colorFilter: cor != null ? ColorFilter.mode(cor, BlendMode.srcIn) : null,
    );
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
        itens: [
          SolicitacaoItem(
            idLocal: 1,
            idServidor: 501,
            solicitacaoId: 1,
            numeroItem: 1,
            produtoId: 103,
            quantidade: 4,
            observacao: 'Urgente para o fechamento da quinzena',
            status: 'aberto',
            produto: CatalogoProdutosPadrao.buscarPorId(103),
          ),
          SolicitacaoItem(
            idLocal: 2,
            idServidor: 502,
            solicitacaoId: 1,
            numeroItem: 2,
            produtoId: 105,
            quantidade: 2,
            status: 'aberto',
            produto: CatalogoProdutosPadrao.buscarPorId(105),
          ),
        ],
      ),
      Solicitacao(
        idLocal: 2,
        idServidor: 139,
        numero: 139,
        departamentoId: deptoId,
        solicitanteNome: sessao.nome,
        justificativa: 'Substituição de periféricos e cabos de rede',
        status: 'autorizado',
        autorizadoPor: 'Coordenação Departamental',
        dataAutorizacao: agora.subtract(const Duration(days: 1)),
        situacaoEnvio: 'sincronizado',
        dataAbertura: agora.subtract(const Duration(days: 2)),
        itens: [
          SolicitacaoItem(
            idLocal: 3,
            idServidor: 488,
            solicitacaoId: 2,
            numeroItem: 1,
            produtoId: 101,
            quantidade: 10,
            status: 'aberto',
            produto: CatalogoProdutosPadrao.buscarPorId(101),
          ),
          SolicitacaoItem(
            idLocal: 4,
            idServidor: 489,
            solicitacaoId: 2,
            numeroItem: 2,
            produtoId: 102,
            quantidade: 3,
            status: 'aberto',
            produto: CatalogoProdutosPadrao.buscarPorId(102),
          ),
        ],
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
        itens: [
          SolicitacaoItem(
            idLocal: 5,
            idServidor: 470,
            solicitacaoId: 3,
            numeroItem: 1,
            produtoId: 104,
            quantidade: 6,
            status: 'aberto',
            produto: CatalogoProdutosPadrao.buscarPorId(104),
          ),
        ],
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
        itens: [
          SolicitacaoItem(
            idLocal: 6,
            idServidor: 430,
            solicitacaoId: 4,
            numeroItem: 1,
            produtoId: 106,
            quantidade: 12,
            status: 'aberto',
            produto: CatalogoProdutosPadrao.buscarPorId(106),
          ),
          SolicitacaoItem(
            idLocal: 7,
            idServidor: 431,
            solicitacaoId: 4,
            numeroItem: 2,
            produtoId: 108,
            quantidade: 1,
            status: 'aberto',
            produto: CatalogoProdutosPadrao.buscarPorId(108),
          ),
        ],
      ),
      Solicitacao(
        idLocal: 5,
        departamentoId: deptoId,
        solicitanteNome: sessao.nome,
        justificativa: 'Cartuchos e toners reserva para impressoras',
        status: 'aberto',
        situacaoEnvio: 'aguardando_envio',
        dataAbertura: agora.subtract(const Duration(minutes: 25)),
        itens: [
          SolicitacaoItem(
            idLocal: 8,
            solicitacaoId: 5,
            numeroItem: 1,
            produtoId: 105,
            quantidade: 2,
            status: 'aberto',
            produto: CatalogoProdutosPadrao.buscarPorId(105),
          ),
        ],
      ),
    ];
  }

  List<Notificacao> _criarNotificacoesIniciais() {
    final agora = DateTime.now();
    return [
      Notificacao(
        id: 1,
        assunto: 'Solicitação #139 autorizada',
        mensagem:
            'Os itens da solicitação #139 foram liberados para o departamento de compras.',
        categoria: 'solicitacao',
        lida: false,
        data: agora.subtract(const Duration(hours: 1)),
        referenciaTipo: 'solicitacao',
        referenciaId: 139,
      ),
      Notificacao(
        id: 2,
        assunto: 'Cotação iniciada para #139',
        mensagem:
            'O comprador iniciou a coleta de propostas com fornecedores homologados.',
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

  List<OrdemCompra> _criarOrdensCompraIniciais() {
    final agora = DateTime.now();
    return [
      OrdemCompra(
        id: 1,
        numero: 501,
        fornecedorNome: 'Tech Suprimentos Corporativos Ltda',
        compradorNome: 'Comprador Responsável',
        dataEmissao: agora.subtract(const Duration(days: 1)),
        valorTotal: 4280.00,
        status: 'aberto',
        itens: [
          OrdemCompraItem(
            id: 1001,
            ordemCompraId: 1,
            produtoId: 101,
            quantidade: 10,
            precoUnitario: 320.00,
            condicaoPagamento: '28 dias boleto',
            prazoEntrega: 5,
            subtotal: 3200.00,
            produto: CatalogoProdutosPadrao.buscarPorId(101),
          ),
          OrdemCompraItem(
            id: 1002,
            ordemCompraId: 1,
            produtoId: 102,
            quantidade: 3,
            precoUnitario: 360.00,
            condicaoPagamento: '28 dias boleto',
            prazoEntrega: 5,
            subtotal: 1080.00,
            produto: CatalogoProdutosPadrao.buscarPorId(102),
          ),
        ],
      ),
      OrdemCompra(
        id: 2,
        numero: 502,
        fornecedorNome: 'Papelaria e Logística Integrada S/A',
        compradorNome: 'Comprador Responsável',
        dataEmissao: agora.subtract(const Duration(hours: 6)),
        valorTotal: 1850.50,
        status: 'aberto',
        itens: [
          OrdemCompraItem(
            id: 1003,
            ordemCompraId: 2,
            produtoId: 104,
            quantidade: 5,
            precoUnitario: 370.10,
            condicaoPagamento: '30/60 dias',
            prazoEntrega: 7,
            subtotal: 1850.50,
            produto: CatalogoProdutosPadrao.buscarPorId(104),
          ),
        ],
      ),
    ];
  }

  bool get _exibeAbaAutorizacoes =>
      _sessao.podeAutorizarSolicitacoes || _sessao.podeAutorizarOrdensCompra;

  int get _naoLidas => _notificacoes.where((n) => !n.lida).length;

  int _contarPorStatus(String status) =>
      _solicitacoesDepartamento.where((s) => s.status == status).length;

  int get _aguardandoEnvio =>
      _solicitacoesDepartamento.where((s) => s.pendenteSincronizacao).length;

  int get _solicitacoesPendentesAutorizacaoCount => _solicitacoesDepartamento
      .where((s) => s.status == 'aberto' && !s.pendenteSincronizacao)
      .length;

  int get _ordensCompraPendentes =>
      _ordensCompra.where((o) => o.status == 'aberto').length;

  int get _totalPendenciasAutorizacao {
    int total = 0;
    if (_sessao.podeAutorizarSolicitacoes) {
      total += _solicitacoesPendentesAutorizacaoCount;
    }
    if (_sessao.podeAutorizarOrdensCompra) {
      total += _ordensCompraPendentes;
    }
    return total;
  }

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

  Future<void> _sincronizarAgora({bool silencioso = false}) async {
    if (_semConexao && AquisioRepository.instance.modoTesteOffline) {
      if (!silencioso) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Sem conexão no momento. As pendências serão enviadas assim que a internet voltar.',
            ),
            backgroundColor: CoresAquisio.aviso,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
      return;
    }

    setState(() => _sincronizando = true);

    if (AquisioRepository.instance.modoTesteOffline) {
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

      if (!silencioso) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Dados sincronizados com o servidor.'),
            backgroundColor: CoresAquisio.sucesso,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
      return;
    }

    try {
      final pendentesLocais = _solicitacoesDepartamento
          .where((s) => s.pendenteSincronizacao)
          .toList();
      final falhasLocais = <Solicitacao>[];

      for (final pendente in pendentesLocais) {
        try {
          final idServidor = pendente.idServidor ?? pendente.numero;
          if (idServidor == null) {
            await AquisioRepository.instance.criarSolicitacao(
              pendente,
              usuarioSolicitanteId: _sessao.usuarioId,
            );
          } else if (pendente.status == 'cancelado') {
            await AquisioRepository.instance.cancelarSolicitacao(
              pendente,
              motivo: pendente.motivoCancelamento ?? 'Cancelado em modo offline.',
            );
          } else {
            await AquisioRepository.instance.atualizarSolicitacao(
              idServidor,
              pendente.toApiMap(usuarioSolicitanteId: _sessao.usuarioId),
              rascunho: pendente,
            );
          }
        } catch (_) {
          falhasLocais.add(pendente);
        }
      }

      await AquisioRepository.instance.sincronizarCatalogo();
      final solicitacoesRemotas =
          await AquisioRepository.instance.listarSolicitacoes();
      final notificacoesRemotas =
          await AquisioRepository.instance.listarNotificacoes();

      List<OpcaoEstabelecimento> estabsRemotos = _estabelecimentos;
      try {
        final listaEstabs =
            await AquisioRepository.instance.listarEstabelecimentos();
        if (listaEstabs.isNotEmpty) {
          estabsRemotos = listaEstabs;
        }
      } catch (_) {}

      List<OrdemCompra> ordensRemotas = _ordensCompra;
      if (_sessao.podeAutorizarOrdensCompra ||
          _sessao.perfil == 'comprador' ||
          _sessao.perfil == 'gerente' ||
          _sessao.perfil == 'administrador' ||
          _sessao.perfil == 'superadmin') {
        try {
          ordensRemotas =
              await AquisioRepository.instance.listarOrdensCompra();
        } catch (_) {}
      }

      if (!mounted) return;

      final sessaoAtualizada = Sessao(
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
      await TokenStorage.instance.atualizarSessao(sessaoAtualizada);
      if (!mounted) return;

      final solicitacoesMescladas = List<Solicitacao>.from(solicitacoesRemotas);
      for (final falha in falhasLocais.reversed) {
        final idFalha = falha.idServidor ?? falha.numero;
        if (idFalha != null) {
          final idxRemota = solicitacoesMescladas.indexWhere(
            (s) => (s.idServidor ?? s.numero) == idFalha,
          );
          if (idxRemota >= 0) {
            solicitacoesMescladas[idxRemota] = falha;
            continue;
          }
        }
        solicitacoesMescladas.insert(0, falha);
      }

      setState(() {
        _sincronizando = false;
        _semConexao = false;
        _sessao = sessaoAtualizada;
        _solicitacoesDepartamento = solicitacoesMescladas;
        _notificacoes = notificacoesRemotas;
        _ordensCompra = ordensRemotas;
        _estabelecimentos = estabsRemotos;
      });

      await NotificacaoSistemaService.instance.processarAtualizacoesDeStatus(
        solicitacoes: solicitacoesMescladas,
        ordensCompra: ordensRemotas,
        notificacoes: notificacoesRemotas,
      );
      await NotificacaoSistemaService.instance
          .verificarResumoAutorizacoesGerente(
            sessao: sessaoAtualizada,
            solicitacoes: solicitacoesMescladas,
            ordensCompra: ordensRemotas,
          );

      if (!silencioso && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Dados sincronizados com o servidor.'),
            backgroundColor: CoresAquisio.sucesso,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } on AuthApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _sincronizando = false;
        if (e.semConexao) {
          _semConexao = true;
        }
      });
      if (!silencioso) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              e.semConexao
                  ? 'Sem conexão no momento. As pendências serão enviadas assim que a internet voltar.'
                  : e.message,
            ),
            backgroundColor:
                e.semConexao ? CoresAquisio.aviso : CoresAquisio.erro,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _sincronizando = false);
      if (!silencioso) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Não foi possível sincronizar os dados no momento.'),
            backgroundColor: CoresAquisio.aviso,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  Future<void> _trocarEstabelecimento() async {
    if (_semConexao) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'A troca de estabelecimento requer conexão ativa para carregar os dados da unidade.',
          ),
          backgroundColor: CoresAquisio.aviso,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    final escolhido = await Navigator.of(context).push<OpcaoEstabelecimento>(
      MaterialPageRoute<OpcaoEstabelecimento>(
        builder: (_) => TelaSelecaoEstabelecimento(
          sessao: _sessao,
          estabelecimentos: _estabelecimentos,
          modoTroca: true,
        ),
      ),
    );

    if (escolhido == null || !mounted) return;

    final sessaoAtualizada = await AuthRepository.instance
        .selecionarEstabelecimento(
          sessao: _sessao,
          estabelecimento: escolhido,
        );
    if (!mounted) return;

    setState(() {
      _sessao = sessaoAtualizada;
    });

    if (!_semConexao && !AquisioRepository.instance.modoTesteOffline) {
      await _sincronizarAgora(silencioso: true);
    }
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Estabelecimento alterado para ${escolhido.nome}.'),
        backgroundColor: CoresAquisio.primaria,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  (int, int) _calcularProximosIds() {
    final proximoIdLocal = _solicitacoesDepartamento.isEmpty
        ? 1
        : (_solicitacoesDepartamento
                  .map((s) => s.idLocal ?? 0)
                  .reduce((a, b) => a > b ? a : b) +
              1);
    final maiorNumero = _solicitacoesDepartamento
        .map((s) => s.numero ?? 100)
        .fold<int>(100, (a, b) => a > b ? a : b);
    return (proximoIdLocal, maiorNumero + 1);
  }

  void _irParaAutorizacoes({AbaModuloAutorizacao? aba}) {
    final idx = MenuNavegacao.abasVisiveis(
      exibirAutorizacoes: _exibeAbaAutorizacoes,
    ).indexOf(AbaMenuAquisio.autorizacoes);
    if (idx >= 0) {
      setState(() {
        if (aba != null) {
          _abaAutorizacoesSelecionada = aba;
        }
        _indiceAba = idx;
      });
    }
  }

  void _irParaSolicitacoes({String? status}) {
    setState(() {
      _filtroStatusSolicitacao = status;
      _indiceAba = 2;
    });
  }

  Future<void> _abrirFormularioNovaSolicitacao({
    Solicitacao? solicitacaoBaseRepeticao,
  }) async {
    final (proximoIdLocal, proximoNumero) = _calcularProximosIds();

    final nova = await Navigator.of(context).push<Solicitacao>(
      MaterialPageRoute<Solicitacao>(
        builder: (_) => TelaFormularioSolicitacao(
          sessao: _sessao,
          solicitacaoBaseRepeticao: solicitacaoBaseRepeticao,
          semConexao: _semConexao,
          proximoIdLocal: proximoIdLocal,
          proximoNumeroServidor: proximoNumero,
        ),
      ),
    );

    if (nova == null || !mounted) return;

    setState(() {
      _solicitacoesDepartamento = [nova, ..._solicitacoesDepartamento];
      _filtroStatusSolicitacao = null;
      _indiceAba = 2;
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          nova.pendenteSincronizacao
              ? 'Solicitação salva localmente (aguardando envio).'
              : 'Solicitação SOL #${nova.numero} registrada com sucesso!',
        ),
        backgroundColor: nova.pendenteSincronizacao
            ? CoresAquisio.aviso
            : CoresAquisio.sucesso,
        behavior: SnackBarBehavior.floating,
      ),
    );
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
                              if (!AquisioRepository.instance.modoTesteOffline) {
                                AquisioRepository.instance
                                    .marcarTodasNotificacoesLidas()
                                    .ignore();
                              }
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
                    if (_notificacoes.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 24),
                        child: Text(
                          'Nenhuma notificação registrada até o momento.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13,
                            color: CoresAquisio.textoSuave,
                          ),
                        ),
                      ),
                    for (final item in _notificacoes) ...[
                      InkWell(
                        onTap: () {
                          if (!item.lida) {
                            if (!AquisioRepository.instance.modoTesteOffline) {
                              AquisioRepository.instance
                                  .marcarNotificacaoLida(item.id)
                                  .ignore();
                            }
                            setState(() {
                              _notificacoes = [
                                for (final n in _notificacoes)
                                  if (n.id == item.id)
                                    Notificacao(
                                      id: n.id,
                                      assunto: n.assunto,
                                      mensagem: n.mensagem,
                                      categoria: n.categoria,
                                      lida: true,
                                      data: n.data,
                                      dataLeitura: DateTime.now(),
                                      referenciaTipo: n.referenciaTipo,
                                      referenciaId: n.referenciaId,
                                    )
                                  else
                                    n,
                              ];
                            });
                            atualizarModal(() {});
                          }

                          final numRef =
                              item.referenciaId ?? item.numeroDocumentoNoTexto;
                          if (numRef != null) {
                            if (item.referenciaTipo == 'ordem_compra') {
                              final oc = _ordensCompra
                                  .where((o) => o.numero == numRef || o.id == numRef)
                                  .firstOrNull;
                              if (oc != null) {
                                Navigator.of(ctx).pop();
                                Navigator.of(context).push<void>(
                                  MaterialPageRoute<void>(
                                    builder: (_) => TelaDetalheOrdemCompra(
                                      sessao: _sessao,
                                      ordemCompra: oc,
                                      semConexao: _semConexao,
                                      aoAtualizarOrdem: _atualizarOrdemNaLista,
                                    ),
                                  ),
                                );
                                return;
                              }
                            }
                            final sol = _solicitacoesDepartamento
                                .where(
                                  (s) =>
                                      s.numero == numRef ||
                                      s.idServidor == numRef,
                                )
                                .firstOrNull;
                            if (sol != null) {
                              Navigator.of(ctx).pop();
                              _abrirDetalhesSolicitacao(sol);
                            }
                          }
                        },
                        borderRadius: BorderRadius.circular(12),
                        child: Container(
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

    await AuthRepository.instance.logout();
    if (!mounted) return;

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
      body: FundoQuadriculado(
        child: Column(
          children: [
            _faixaConexaoESincronizacao(),
            Expanded(child: _construirCorpoAba()),
          ],
        ),
      ),
      bottomNavigationBar: MenuNavegacao(
        indiceSelecionado: _indiceAba,
        aoSelecionar: (novoIndice) {
          final abas = MenuNavegacao.abasVisiveis(
            exibirAutorizacoes: _exibeAbaAutorizacoes,
          );
          setState(() {
            _indiceAba = novoIndice;
            if (novoIndice >= 0 &&
                novoIndice < abas.length &&
                abas[novoIndice] == AbaMenuAquisio.solicitacoes) {
              _filtroStatusSolicitacao = null;
            }
          });
        },
        exibirAutorizacoes: _exibeAbaAutorizacoes,
        pendenciasAutorizacao: _totalPendenciasAutorizacao,
      ),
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
                      _iconeSvg(
                        'iconeEmpresa.svg',
                        tamanho: 15,
                        cor: CoresAquisio.primaria,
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
                      const SizedBox(width: 4),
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
              child: _iconeSvg(
                'iconeNotificacao.svg',
                tamanho: 20,
                cor: CoresAquisio.textoSecundario,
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
            _iconeSvg(
              'iconeAlerta.svg',
              tamanho: 15,
              cor: CoresAquisio.aviso,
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
          Container(
            width: 8,
            height: 8,
            decoration: const BoxDecoration(
              color: CoresAquisio.sucesso,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 8),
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
            onTap: _sincronizando ? null : () => _sincronizarAgora(),
            borderRadius: BorderRadius.circular(6),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _iconeSvg(
                    'iconeAtualizar.svg',
                    tamanho: 13,
                    cor: _sincronizando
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
    final abas = MenuNavegacao.abasVisiveis(
      exibirAutorizacoes: _exibeAbaAutorizacoes,
    );
    final abaAtiva = (_indiceAba >= 0 && _indiceAba < abas.length)
        ? abas[_indiceAba]
        : AbaMenuAquisio.inicio;

    return switch (abaAtiva) {
      AbaMenuAquisio.inicio => _abaInicio(),
      AbaMenuAquisio.produtos => _abaProdutosInicial(),
      AbaMenuAquisio.solicitacoes => _abaSolicitacoesInicial(),
      AbaMenuAquisio.autorizacoes => _abaAutorizacoesInicial(),
      AbaMenuAquisio.perfil => _abaPerfil(),
    };
  }

  Widget _abaInicio() {
    return RefreshIndicator(
      color: CoresAquisio.primaria,
      onRefresh: () => _sincronizarAgora(),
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
              aoTocarAcao: _irParaAutorizacoes,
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
              _iconeSvg(
                'iconeEmpresa.svg',
                tamanho: 15,
                cor: CoresAquisio.textoSuave,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Departamento: $nomeDepto',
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
                onPressed: _abrirFormularioNovaSolicitacao,
                icon: _iconeSvg(
                  'iconeInserir.svg',
                  tamanho: 15,
                  cor: Colors.white,
                ),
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
                icon: _iconeSvg(
                  'iconeLupa.svg',
                  tamanho: 15,
                  cor: CoresAquisio.textoSecundario,
                ),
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
                iconeSvg: 'iconeSolicitacoes.svg',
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
                iconeSvg: 'iconeAutorizarSol.svg',
                aoTocar: () => _irParaSolicitacoes(status: 'autorizado'),
              ),
            ),
            SizedBox(
              width: larguraCard,
              child: _cartaoIndicadorStatus(
                rotulo: 'Concluídas',
                valor: '$concluidas',
                detalhe: 'Atendidas no departamento',
                corDestaque: CoresAquisio.textoSecundario,
                corFundoIcone: CoresAquisio.superficieSuave,
                iconeMaterial: Icons.check_circle_outline_rounded,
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
                iconeSvg: 'iconeAtualizar.svg',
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
    String? iconeSvg,
    IconData? iconeMaterial,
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
                  child: iconeSvg != null
                      ? _iconeSvg(
                          iconeSvg,
                          tamanho: 18,
                          cor: corDestaque,
                        )
                      : Icon(
                          iconeMaterial ?? Icons.circle_outlined,
                          size: 18,
                          color: corDestaque,
                        ),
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
                '$_solicitacoesPendentesAutorizacaoCount solicitações abertas do departamento aguardam avaliação.',
            quantidade: _solicitacoesPendentesAutorizacaoCount,
            iconeSvg: 'iconeAutorizarSol.svg',
            aoTocar: () => _irParaAutorizacoes(
              aba: AbaModuloAutorizacao.solicitacoes,
            ),
          ),
        if (_sessao.podeAutorizarSolicitacoes &&
            _sessao.podeAutorizarOrdensCompra)
          const SizedBox(height: 10),
        if (_sessao.podeAutorizarOrdensCompra)
          _cartaoAtalhoPendencia(
            titulo: 'Autorização de Ordens de Compra',
            subtitulo:
                '$_ordensCompraPendentes ordens montadas pelos compradores aguardam liberação para envio ao fornecedor.',
            quantidade: _ordensCompraPendentes,
            iconeSvg: 'iconeAutorizarOC.svg',
            aoTocar: () => _irParaAutorizacoes(
              aba: AbaModuloAutorizacao.ordensCompra,
            ),
          ),
      ],
    );
  }

  Widget _cartaoAtalhoPendencia({
    required String titulo,
    required String subtitulo,
    required int quantidade,
    required String iconeSvg,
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
              child: _iconeSvg(
                iconeSvg,
                tamanho: 20,
                cor: CoresAquisio.aviso,
              ),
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
              child: _iconeSvg(
                'iconeNotificacao.svg',
                tamanho: 20,
                cor: _naoLidas > 0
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
    final recentes = _solicitacoesDepartamento.take(3).toList();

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
      onTap: () => _abrirDetalhesSolicitacao(sol),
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

  void _abrirDetalhesSolicitacao(Solicitacao sol) {
    final (proximoIdLocal, proximoNumero) = _calcularProximosIds();
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TelaDetalheSolicitacao(
          sessao: _sessao,
          solicitacao: sol,
          semConexao: _semConexao,
          proximoIdLocal: proximoIdLocal,
          proximoNumeroServidor: proximoNumero,
          aoAtualizarSolicitacao: _atualizarSolicitacaoNaLista,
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
    return const TelaBuscaProdutos(incorporada: true);
  }

  Widget _abaSolicitacoesInicial() {
    return TelaSolicitacoes(
      sessao: _sessao,
      solicitacoes: _solicitacoesDepartamento,
      statusInicial: _filtroStatusSolicitacao,
      incorporada: true,
      semConexao: _semConexao,
      aoAtualizarLista: (novaLista) {
        setState(() {
          _solicitacoesDepartamento = novaLista;
        });
      },
    );
  }

  void _atualizarSolicitacaoNaLista(Solicitacao atualizada) {
    setState(() {
      final idx = _solicitacoesDepartamento.indexWhere((s) {
        if (atualizada.idLocal != null && s.idLocal == atualizada.idLocal) {
          return true;
        }
        final idAtu = atualizada.idServidor ?? atualizada.numero;
        final idS = s.idServidor ?? s.numero;
        return idAtu != null && idS == idAtu;
      });
      if (idx >= 0) {
        _solicitacoesDepartamento[idx] = atualizada;
      } else {
        _solicitacoesDepartamento = [atualizada, ..._solicitacoesDepartamento];
      }
    });
    NotificacaoSistemaService.instance
        .processarAtualizacoesDeStatus(
          solicitacoes: _solicitacoesDepartamento,
          ordensCompra: _ordensCompra,
          notificacoes: _notificacoes,
        )
        .ignore();
  }

  void _atualizarOrdemNaLista(OrdemCompra atualizada) {
    setState(() {
      final idx = _ordensCompra.indexWhere((o) => o.id == atualizada.id);
      if (idx >= 0) {
        _ordensCompra[idx] = atualizada;
      } else {
        _ordensCompra = [atualizada, ..._ordensCompra];
      }
    });
    NotificacaoSistemaService.instance
        .processarAtualizacoesDeStatus(
          solicitacoes: _solicitacoesDepartamento,
          ordensCompra: _ordensCompra,
          notificacoes: _notificacoes,
        )
        .ignore();
  }

  Widget _abaAutorizacoesInicial() {
    return TelaAutorizacoes(
      sessao: _sessao,
      solicitacoes: _solicitacoesDepartamento,
      ordensCompra: _ordensCompra,
      abaInicial: _abaAutorizacoesSelecionada,
      incorporada: true,
      semConexao: _semConexao,
      aoAtualizarSolicitacao: _atualizarSolicitacaoNaLista,
      aoAtualizarOrdem: _atualizarOrdemNaLista,
      aoRecarregar: () => _sincronizarAgora(),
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
        _cartaoPreferenciasNotificacao(),
        const SizedBox(height: 16),
        Material(
          color: CoresAquisio.superficie,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: const BorderSide(color: CoresAquisio.borda),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              ListTile(
                leading: _iconeSvg(
                  'iconeEmpresa.svg',
                  tamanho: 20,
                  cor: CoresAquisio.primaria,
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
                leading: _iconeSvg(
                  'iconeSenha.svg',
                  tamanho: 20,
                  cor: CoresAquisio.primaria,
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
                leading: _iconeSvg(
                  'iconeAtualizar.svg',
                  tamanho: 20,
                  cor: CoresAquisio.primaria,
                ),
                title: const Text(
                  'Sincronizar manualmente',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  'Última sincronização às ${_formatarHorario(_sessao.ultimaSincronizacao)}',
                  style: const TextStyle(fontSize: 12.5),
                ),
                onTap: () => _sincronizarAgora(),
              ),
              const Divider(height: 1, color: CoresAquisio.borda),
              ListTile(
                leading: _iconeSvg(
                  'iconeSair.svg',
                  tamanho: 20,
                  cor: CoresAquisio.erro,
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

  Widget _cartaoPreferenciasNotificacao() {
    final servico = NotificacaoSistemaService.instance;
    final ehGerente = _exibeAbaAutorizacoes;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: CoresAquisio.superficie,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: CoresAquisio.borda),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _iconeSvg(
                'iconeNotificacao.svg',
                tamanho: 18,
                cor: CoresAquisio.primaria,
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Notificações no Celular (Firebase)',
                  style: TextStyle(
                    fontFamily: 'Montserrat',
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: CoresAquisio.texto,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'Personalize a frequência dos alertas na barra de notificações do aparelho.',
            style: TextStyle(
              fontSize: 12.5,
              color: CoresAquisio.textoSuave,
            ),
          ),
          const SizedBox(height: 14),
          const Text(
            'Atualizações de status (Solicitações e Ordens)',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: CoresAquisio.texto,
            ),
          ),
          const SizedBox(height: 6),
          DropdownButtonFormField<FrequenciaNotificacaoStatus>(
            key: const Key('seletor_frequencia_status_notificacao'),
            initialValue: servico.frequenciaStatus,
            isExpanded: true,
            decoration: InputDecoration(
              filled: true,
              fillColor: CoresAquisio.superficieCampo,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 10,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: CoresAquisio.borda),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: CoresAquisio.borda),
              ),
            ),
            items: [
              for (final freq in FrequenciaNotificacaoStatus.values)
                DropdownMenuItem(
                  value: freq,
                  child: Text(
                    freq.rotulo,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13),
                  ),
                ),
            ],
            onChanged: (nova) async {
              if (nova == null) return;
              await servico.definirFrequenciaStatus(nova);
              if (!mounted) return;
              setState(() {});
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    'Frequência de atualização de status: ${nova.rotulo}.',
                  ),
                  backgroundColor: CoresAquisio.primaria,
                  behavior: SnackBarBehavior.floating,
                ),
              );
            },
          ),
          if (ehGerente) ...[
            const SizedBox(height: 14),
            const Text(
              'Resumo de autorizações pendentes (Gerente)',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: CoresAquisio.texto,
              ),
            ),
            const SizedBox(height: 6),
            DropdownButtonFormField<FrequenciaResumoGerente>(
              key: const Key('seletor_frequencia_resumo_gerente'),
              initialValue: servico.frequenciaResumoGerente,
              isExpanded: true,
              decoration: InputDecoration(
                filled: true,
                fillColor: CoresAquisio.superficieCampo,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(color: CoresAquisio.borda),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(color: CoresAquisio.borda),
                ),
              ),
              items: [
                for (final freq in FrequenciaResumoGerente.values)
                  DropdownMenuItem(
                    value: freq,
                    child: Text(
                      freq.rotulo,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13),
                    ),
                  ),
              ],
              onChanged: (nova) async {
                if (nova == null) return;
                await servico.definirFrequenciaResumoGerente(nova);
                if (!mounted) return;
                setState(() {});
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      'Frequência do resumo de autorizações: ${nova.rotulo}.',
                    ),
                    backgroundColor: CoresAquisio.primaria,
                    behavior: SnackBarBehavior.floating,
                  ),
                );
              },
            ),
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerRight,
              child: OutlinedButton.icon(
                key: const Key('botao_enviar_resumo_autorizacoes_agora'),
                onPressed: () async {
                  await servico.verificarResumoAutorizacoesGerente(
                    sessao: _sessao,
                    solicitacoes: _solicitacoesDepartamento,
                    ordensCompra: _ordensCompra,
                    forcarEnvioImediato: true,
                  );
                  if (!mounted) return;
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
                icon: _iconeSvg(
                  'iconeNotificacao.svg',
                  tamanho: 15,
                  cor: CoresAquisio.primaria,
                ),
                label: const Text(
                  'Receber resumo agora',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                ),
              ),
            ),
          ],
        ],
      ),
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
}
