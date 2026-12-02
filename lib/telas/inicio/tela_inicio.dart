import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../data/auth_api_client.dart';
import '../../data/notificacao_sistema_service.dart';
import '../../data/token_storage.dart';
import '../../model/notificacao.dart';
import '../../model/ordem_compra.dart';
import '../../model/sessao.dart';
import '../../model/solicitacao.dart';
import '../../repository/aquisio_repository.dart';
import '../../repository/auth_repository.dart';
import '../../repository/solicitacao_repository.dart';
import '../autorizacoes/componentes_autorizacao.dart';
import '../autorizacoes/tela_autorizacoes.dart';
import '../autorizacoes/tela_detalhe_ordem_compra.dart';
import '../autorizacoes/tela_ordens_compra.dart';
import '../estabelecimento/tela_selecao_estabelecimento.dart';
import '../login/tela_login.dart';
import '../perfil/tela_preferencias_notificacao.dart';
import '../produtos/tela_busca_produtos.dart';
import '../recuperacao_senha/tela_alterar_senha.dart';
import '../solicitacoes/tela_detalhe_solicitacao.dart';
import '../solicitacoes/tela_formulario_solicitacao.dart';
import '../solicitacoes/tela_solicitacoes.dart';
import '../tema/cores.dart';
import '../widgets/bloco_colapsavel.dart';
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
    this.estabelecimentos = const [],
    this.semConexaoInicial,
    this.solicitacoesIniciais,
    this.notificacoesIniciais,
    this.ordensCompraIniciais,
  });

  final Sessao sessao;
  final List<OpcaoEstabelecimento> estabelecimentos;
  final bool? semConexaoInicial;

  /// Listas pré-carregadas, usadas apenas pelos testes automatizados (modo offline
  /// de teste). No app real as listas sempre vêm da API / SQLite.
  final List<Solicitacao>? solicitacoesIniciais;
  final List<Notificacao>? notificacoesIniciais;
  final List<OrdemCompra>? ordensCompraIniciais;

  @override
  State<TelaInicio> createState() => _TelaInicioState();
}

/// Estado central da tela inicial que mantém listas em memória, conectividade e navegação entre abas.
class _TelaInicioState extends State<TelaInicio> with WidgetsBindingObserver {
  // =========================================================================
  // ESTADO DA TELA PRINCIPAL (gerenciamento centralizado via setState)
  // =========================================================================
  /// Sessão autenticada atual (pode ser atualizada ao trocar unidade ou sincronizar).
  late Sessao _sessao;

  /// Indica se o aparelho está sem conectividade ativa com a API.
  late bool _semConexao;

  /// Listas principais centralizadas na tela inicial e compartilhadas com as abas filhas.
  late List<Solicitacao> _solicitacoesDepartamento;
  late List<Notificacao> _notificacoes;
  late List<OrdemCompra> _ordensCompra;
  late List<OpcaoEstabelecimento> _estabelecimentos;

  /// Aba atualmente selecionada no menu inferior e filtros iniciais de navegação.
  int _indiceAba = 0;
  String? _filtroStatusSolicitacao;
  AbaModuloAutorizacao? _abaAutorizacoesSelecionada;

  // Controles de sincronização, sondagem periódica de rede e redirecionamento por HTTP 401.
  bool _sincronizando = false;
  bool _verificandoConexao = false;
  DateTime _ultimaVerificacaoConexao = DateTime.fromMillisecondsSinceEpoch(0);
  bool _redirecionandoSessaoExpirada = false;
  Timer? _monitorConexao;

  /// Configura observador, sessão expirada, callbacks FCM, primeira sincronização e monitor de rede.
  @override
  void initState() {
    super.initState();
    // 1. Observa mudanças de estado do aplicativo (por exemplo, voltar do segundo plano).
    WidgetsBinding.instance.addObserver(this);
    _sessao = widget.sessao;
    _semConexao = widget.semConexaoInicial ?? false;
    _estabelecimentos = List<OpcaoEstabelecimento>.from(
      widget.estabelecimentos,
    );

    // 2. Redireciona ao login se qualquer chamada autenticada retornar sessão expirada (HTTP 401).
    AuthApiClient.aoExpirarSessao = (mensagem) {
      _tratarSessaoExpirada(mensagem);
    };

    // 3. Em uso normal, dispara a primeira sincronização depois que a tela montar.
    if (AquisioRepository.instance.modoTesteOffline) { // Usa listas simuladas em memória nos testes.
      _solicitacoesDepartamento = widget.solicitacoesIniciais ?? [];
      _atualizarRecentesDoDepartamento();
      _notificacoes = widget.notificacoesIniciais ?? [];
      _ordensCompra = widget.ordensCompraIniciais ?? [];
      NotificacaoSistemaService.instance.registrarEstadoBase(
        solicitacoes: _solicitacoesDepartamento,
        ordensCompra: _ordensCompra,
        notificacoes: _notificacoes,
      );
    } else {
      _solicitacoesDepartamento = [];
      _notificacoes = [];
      _ordensCompra = [];
      WidgetsBinding.instance.addPostFrameCallback((_) { // Aguarda a tela montar antes de carregar o banco local e sincronizar.
        if (mounted) {
          _inicializarDadosLocaisERemotos();
        }
      });
    }

    // 4. Escuta notificações recebidas com o aplicativo aberto para atualizar o sino na hora.
    NotificacaoSistemaService.instance.aoReceberNotificacaoPush =
        (notificacao) {
          if (!mounted) return;
          setState(() {
            _notificacoes = [
              notificacao,
              ..._notificacoes.where((n) => n.id != notificacao.id),
            ];
          });
        };

    // 5. Escuta toques em notificações da barra do aparelho para marcar como lida e abrir a tela.
    NotificacaoSistemaService.instance.aoTocarNotificacaoSistema =
        (notificacao, tipo) {
          if (!mounted) return;
          _marcarComoLidaAoTocarNaBarra(notificacao.id);
          _abrirDestinoNotificacao(notificacao, tipoDisparo: tipo);
        };

    // 6. Registra o aparelho para receber notificações e verifica se o app foi aberto por uma delas.
    NotificacaoSistemaService.instance.inicializarParaSessao(_sessao).then((_) {
      if (!mounted) return;
      setState(() {});
      NotificacaoSistemaService.instance.verificarNotificacaoTocadaAoIniciar();
    });

    if (widget.semConexaoInicial == null && // Verifica a conexão periodicamente (20s online, 5s offline).
        !Platform.environment.containsKey('FLUTTER_TEST')) {
      _verificarConexaoAutomaticamente();
      _monitorConexao = Timer.periodic(
        const Duration(seconds: 5),
        (_) {
          // Conectado: confere a cada 20 s. Sem conexão: tenta reconectar a cada 5 s.
          final intervalo = _semConexao
              ? const Duration(seconds: 5)
              : const Duration(seconds: 20);
          if (DateTime.now().difference(_ultimaVerificacaoConexao) <
              intervalo - const Duration(milliseconds: 500)) {
            return;
          }
          _verificarConexaoAutomaticamente();
        },
      );
    }
  }

  /// Limpa callbacks globais, observador de ciclo de vida e timer ao destruir a tela.
  @override
  void dispose() {
    if (AuthApiClient.aoExpirarSessao != null) {
      AuthApiClient.aoExpirarSessao = null;
    }
    NotificacaoSistemaService.instance.aoReceberNotificacaoPush = null;
    NotificacaoSistemaService.instance.aoTocarNotificacaoSistema = null;
    WidgetsBinding.instance.removeObserver(this);
    _monitorConexao?.cancel();
    super.dispose();
  }

  /// Invalida a sessão expirada (401) preservando a fila offline e retorna ao login.
  Future<void> _tratarSessaoExpirada([String? mensagem]) async {
    if (_redirecionandoSessaoExpirada || !mounted) return;
    _redirecionandoSessaoExpirada = true;
    await AuthRepository.instance.invalidarSessaoExpirada();
    if (!mounted) return;

    final texto = (mensagem != null && mensagem.trim().isNotEmpty)
        ? mensagem.trim()
        : 'Sua sessão expirou. Faça login novamente.';

    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute<void>(
        builder: (_) => TelaLogin(mensagemInicial: texto),
      ),
      (_) => false,
    );
  }

  /// Revalida conectividade ao retornar com o app do segundo plano.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        widget.semConexaoInicial == null &&
        !Platform.environment.containsKey('FLUTTER_TEST')) {
      _verificarConexaoAutomaticamente();
    }
  }

  /// Verifica se a API está acessível via `GET /sanctum/csrf-cookie`.
  Future<bool> _possuiInternetAtiva() async {
    try {
      return await AquisioRepository.instance.verificarConexaoApi();
    } catch (_) {
      return false;
    }
  }

  /// Monitora periodicamente a conectividade com a API (a cada 20s online ou
  /// a cada 5s quando offline) e dispara sincronização automática ao reconectar.
  Future<void> _verificarConexaoAutomaticamente() async { // Detecta quando a conexão volta e envia pendências locais.
    if (_verificandoConexao) return;
    _verificandoConexao = true;
    _ultimaVerificacaoConexao = DateTime.now();
    try {
      var conectado = await _possuiInternetAtiva(); // Primeira verificação de acesso ao servidor.
      if (!conectado) {
        // Uma única falha pode ser só uma oscilação do servidor: tenta de novo
        // antes de avisar o usuário que está sem conexão.
        await Future<void>.delayed(const Duration(seconds: 2));
        if (!mounted) return;
        conectado = await _possuiInternetAtiva();
      }
      if (!mounted) return;

      final estavaSemConexao = _semConexao;
      if (estavaSemConexao != !conectado) {
        setState(() => _semConexao = !conectado);
      }

      if (estavaSemConexao && conectado) { // Conexão voltou: envia pendências locais imediatamente.
        await _sincronizarAgora(silencioso: true);
      }
    } finally {
      _verificandoConexao = false;
    }
  }

  /// Renderiza um ícone SVG da pasta de assets com tamanho e cor configuráveis.
  Widget _iconeSvg(String nomeArquivo, {double tamanho = 18, Color? cor}) {
    return SvgPicture.asset(
      'assets/icones/$nomeArquivo',
      width: tamanho,
      height: tamanho,
      fit: BoxFit.contain,
      colorFilter: cor != null ? ColorFilter.mode(cor, BlendMode.srcIn) : null,
    );
  }

  /// Indica se a aba Autorizações deve aparecer no menu inferior para o perfil atual.
  bool get _exibeAbaAutorizacoes =>
      _sessao.podeAutorizarSolicitacoes || _sessao.podeAutorizarOrdensCompra;

  /// Filtra apenas as notificações destinadas ao usuário autenticado.
  List<Notificacao> get _notificacoesVisiveis => [
    for (final n in _notificacoes)
      if (NotificacaoSistemaService.notificacaoDestinadaAoUsuario(
        n,
        sessao: _sessao,
        solicitacoes: _solicitacoesDepartamento,
        ordensCompra: _ordensCompra,
      ))
        n,
  ];

  /// Quantidade de notificações visíveis ainda não lidas (badge do sino).
  int get _naoLidas => _notificacoesVisiveis.where((n) => !n.lida).length;

  /// Conta solicitações do departamento em um determinado [status].
  int _contarPorStatus(String status) =>
      _solicitacoesDepartamento.where((s) => s.status == status).length;

  /// Quantidade de solicitações locais aguardando sincronização ou com erro.
  int get _aguardandoEnvio =>
      _solicitacoesDepartamento.where((s) => s.pendenteSincronizacao).length;

  /// Solicitações abertas já sincronizadas prontas para autorização do gerente.
  int get _solicitacoesPendentesAutorizacaoCount => _solicitacoesDepartamento
      .where((s) => s.status == 'aberto' && !s.pendenteSincronizacao)
      .length;

  /// Quantidade de ordens de compra abertas aguardando autorização.
  int get _ordensCompraPendentes =>
      _ordensCompra.where((o) => o.status == 'aberto').length;

  /// Total de pendências de autorização (solicitações + ordens) conforme permissão do usuário.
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

  /// Primeiro nome do usuário exibido na saudação do dashboard.
  String get _primeiroNome {
    final partes = _sessao.nome.trim().split(RegExp(r'\s+'));
    return partes.isNotEmpty && partes.first.isNotEmpty
        ? partes.first
        : 'Colaborador';
  }

  /// Rótulo amigável do perfil/cargo exibido no cartão de boas-vindas.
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

  /// Formata horário no padrão `HH:MM` para exibir a última sincronização.
  String _formatarHorario(DateTime? data) {
    final alvo = data ?? DateTime.now();
    final h = alvo.hour.toString().padLeft(2, '0');
    final m = alvo.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  // =========================================================================
  // SINCRONIZAÇÃO COM A API E FILA OFFLINE
  // =========================================================================
  /// Envia pendências locais e atualiza catálogo, solicitações, notificações e ordens em paralelo.
  Future<void> _sincronizarAgora({bool silencioso = false}) async {
    // 1. Se estiver no modo de teste sem rede, apenas informa o usuário.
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

    // 2. Ativa indicador visual de sincronização na faixa superior.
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
      // 3. Reenvia solicitações pendentes do aparelho em ordem antes de baixar a lista atualizada.
      final pendentesLocais = _solicitacoesDepartamento
          .where((s) => s.pendenteSincronizacao)
          .toList();
      final falhasLocais = <Solicitacao>[];

      for (final pendente in pendentesLocais) {
        try {
          final idServidor = pendente.idServidor;
          if (idServidor == null) {
            // Rascunho criado sem conexão: envia nova solicitação para o servidor.
            await AquisioRepository.instance.criarSolicitacao(
              pendente,
              usuarioSolicitanteId: _sessao.usuarioId,
            );
          } else if (pendente.status == 'cancelado') {
            // Cancelamento feito sem conexão: envia cancelamento com motivo para o servidor.
            await AquisioRepository.instance.cancelarSolicitacao(
              pendente,
              motivo:
                  pendente.motivoCancelamento ?? 'Cancelado em modo offline.',
            );
          } else {
            // Edição feita sem conexão: envia atualização da solicitação para o servidor.
            await AquisioRepository.instance.atualizarSolicitacao(
              idServidor,
              pendente.toApiMap(usuarioSolicitanteId: _sessao.usuarioId),
              rascunho: pendente,
            );
          }
        } catch (_) {
          // Guarda o item caso falhe para não sumir da lista local após o refresh.
          falhasLocais.add(pendente);
        }
      }

      List<OpcaoEstabelecimento> estabsRemotos = _estabelecimentos;
      List<OrdemCompra> ordensRemotas = _ordensCompra;

      late final List<Solicitacao> solicitacoesRemotas;
      late final List<Notificacao> notificacoesRemotas;

      // 4. Busca em paralelo catálogo, solicitações, notificações, unidades e ordens de compra.
      await Future.wait([
        AquisioRepository.instance.sincronizarCatalogo(),
        AquisioRepository.instance.listarSolicitacoes().then(
          (lista) => solicitacoesRemotas = lista,
        ),
        AquisioRepository.instance.listarNotificacoes().then(
          (lista) => notificacoesRemotas = lista,
        ),
        AquisioRepository.instance
            .listarEstabelecimentos()
            .then((listaEstabs) {
              if (listaEstabs.isNotEmpty) {
                estabsRemotos = listaEstabs;
              }
            })
            .catchError((_) {}),
        if (_sessao.visualizaOrdensCompra) // Solicitante comum não consulta Ordens de Compra.
          AquisioRepository.instance
              .listarOrdensCompra()
              .then<void>((lista) => ordensRemotas = lista)
              .catchError((_) => <OrdemCompra>[])
        else
          Future<void>.value().then((_) => ordensRemotas = const []),
      ]);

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

      // Mantém em tela eventuais pendências que falharam para não perdê-las após o refresh.
      final solicitacoesMescladas = List<Solicitacao>.from(solicitacoesRemotas);
      for (final falha in falhasLocais.reversed) {
        final idFalha = falha.idServidor;
        if (idFalha != null) {
          final idxRemota = solicitacoesMescladas.indexWhere(
            (s) => s.idServidor == idFalha,
          );
          if (idxRemota >= 0) {
            solicitacoesMescladas[idxRemota] = falha;
            continue;
          }
        }
        solicitacoesMescladas.insert(0, falha);
      }

      // 5. Atualiza as listas na tela, o cache de recentes e dispara alertas locais após sincronizar.
      setState(() {
        _sincronizando = false;
        _semConexao = false;
        _sessao = sessaoAtualizada;
        _solicitacoesDepartamento = solicitacoesMescladas;
        _notificacoes = notificacoesRemotas;
        _ordensCompra = ordensRemotas;
        _estabelecimentos = estabsRemotos;
      });
      _atualizarRecentesDoDepartamento();

      await NotificacaoSistemaService.instance.processarAtualizacoesDeStatus(
        sessao: sessaoAtualizada,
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
      // Token expirado durante o refresh: força novo login preservando a fila offline.
      if (e.statusCode == 401) {
        await _tratarSessaoExpirada(e.message);
        return;
      }
      setState(() {
        _sincronizando = false;
        // Só muda a faixa para "Sem conexão" se foi queda real (não lentidão/timeout).
        if (e.semConexao && !e.porTimeout) {
          _semConexao = true;
        }
      });
      if (!silencioso) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              e.semConexao && !e.porTimeout
                  ? 'Sem conexão no momento. As pendências serão enviadas assim que a internet voltar.'
                  : e.message,
            ),
            backgroundColor: e.semConexao
                ? CoresAquisio.aviso
                : CoresAquisio.erro,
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

  /// Abre a seleção de estabelecimento (exigindo conexão) e recarrega os dados da nova unidade.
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
        .selecionarEstabelecimento(sessao: _sessao, estabelecimento: escolhido);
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

  /// Calcula os próximos IDs locais/numéricos usados apenas no modo de teste offline.
  (int, int?) _calcularProximosIds() {
    final proximoIdLocal = _solicitacoesDepartamento.isEmpty
        ? 1
        : (_solicitacoesDepartamento
                  .map((s) => s.idLocal ?? 0)
                  .reduce((a, b) => a > b ? a : b) +
              1);
    final numeros = _solicitacoesDepartamento
        .map((s) => s.numero)
        .whereType<int>();
    final proximoNumero = numeros.isEmpty
        ? null
        : numeros.reduce((a, b) => a > b ? a : b) + 1;
    return (proximoIdLocal, proximoNumero);
  }

  /// Navega para a aba da Central de Autorizações, selecionando opcionalmente a sub-aba.
  void _irParaAutorizacoes({AbaModuloAutorizacao? aba}) {
    final idx = MenuNavegacao.abasVisiveis(
      exibirAutorizacoes: _exibeAbaAutorizacoes,
    ).indexOf(AbaMenuAquisio.autorizacoes);
    if (idx >= 0) { Navigator.of(context).popUntil((r) => r.isFirst); // Volta para TelaInicio se aberta notificação sobre outra rota.
      setState(() {
        if (aba != null) {
          _abaAutorizacoesSelecionada = aba;
        }
        _indiceAba = idx;
      });
    }
  }

  /// Navega para a aba Solicitações aplicando um filtro inicial de status quando informado.
  void _irParaSolicitacoes({String? status}) { Navigator.of(context).popUntil((r) => r.isFirst);
    setState(() {
      _filtroStatusSolicitacao = status;
      _indiceAba = 2;
    });
  }

  /// Abre o formulário de nova solicitação (ou repetição) e insere o retorno no topo da lista.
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
    _atualizarRecentesDoDepartamento();

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          nova.pendenteSincronizacao
              ? 'Solicitação salva localmente (aguardando envio).'
              : 'Solicitação ${nova.codigoFormatado ?? ''} registrada com sucesso!',
        ),
        backgroundColor: nova.pendenteSincronizacao
            ? CoresAquisio.aviso
            : CoresAquisio.sucesso,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  // =========================================================================
  // NOTIFICAÇÕES (BARRA DO SISTEMA E CENTRAL IN-APP)
  // =========================================================================
  /// Marca uma notificação sincronizada da API como lida ao tocar na barra do sistema.
  void _marcarComoLidaAoTocarNaBarra(int id) {
    // Ignora IDs locais sintéticos que não existem na lista sincronizada da API.
    final existente = _notificacoes.where((n) => n.id == id).firstOrNull;
    if (existente == null || existente.lida) return;

    if (!AquisioRepository.instance.modoTesteOffline) {
      AquisioRepository.instance.marcarNotificacaoLida(id).ignore();
    }

    setState(() {
      _notificacoes = [
        for (final n in _notificacoes)
          if (n.id == id)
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
              destinatarioId: n.destinatarioId,
            )
          else
            n,
      ];
    });
  }

  /// Roteia o toque em uma notificação (barra do celular ou central interna)
  /// diretamente para a aba de Autorizações (resumos do gerente) ou para o
  /// detalhe da Solicitação / Ordem de Compra referenciada.
  void _abrirDestinoNotificacao(
    Notificacao item, {
    String? tipoDisparo,
    VoidCallback? fecharModal,
  }) {
    if (tipoDisparo == 'resumo_solicitacoes') { // Resumo de solicitações abre direto a sub-aba correspondente em Autorizações.
      fecharModal?.call();
      if (_sessao.podeAutorizarSolicitacoes) {
        _irParaAutorizacoes(aba: AbaModuloAutorizacao.solicitacoes);
      } else {
        _irParaSolicitacoes();
      }
      return;
    }

    if (tipoDisparo == 'resumo_ordens') { // Resumo de ordens abre direto a sub-aba Ordens de Compra.
      fecharModal?.call();
      if (_sessao.podeAutorizarOrdensCompra) {
        _irParaAutorizacoes(aba: AbaModuloAutorizacao.ordensCompra);
      } else if (_sessao.visualizaOrdensCompra) {
        _abrirOrdensCompra();
      }
      return;
    }

    if (tipoDisparo == 'resumo_gerente' ||
        item.assunto.toLowerCase().contains('resumo de autoriza')) {
      fecharModal?.call();
      if (_exibeAbaAutorizacoes) {
        _irParaAutorizacoes();
      }
      return;
    }

    final refId = item.referenciaId; // Identificador do documento enviado nos dados da notificação.
    final numDoc = item.numeroDocumentoNoTexto; // Alternativa caso o número venha apenas no texto da notificação.
    final ehOrdem =
        item.referenciaTipo == 'ordem_compra' || item.categoria == 'ordem';
    if (ehOrdem && _sessao.visualizaOrdensCompra) { // Localiza a ordem de compra em memória por identificador ou número.
      OrdemCompra? oc;
      if (refId != null) {
        oc = _ordensCompra.where((o) => o.id == refId).firstOrNull;
      }
      if (oc == null && numDoc != null) {
        oc = _ordensCompra
            .where(
              (o) =>
                  o.numero == numDoc ||
                  (numDoc > 10000 && o.numero == numDoc % 10000), // Trata código composto (ano+número).
            )
            .firstOrNull;
      }
      fecharModal?.call();
      if (oc != null) { // Abre TelaDetalheOrdemCompra direto quando a OC existe na lista carregada.
        final ordemSelecionada = oc;
        Navigator.of(context).push<void>(
          MaterialPageRoute<void>(
            builder: (_) => TelaDetalheOrdemCompra(
              sessao: _sessao,
              ordemCompra: ordemSelecionada,
              semConexao: _semConexao,
              aoAtualizarOrdem: _atualizarOrdemNaLista,
            ),
          ),
        );
      } else if (_sessao.podeAutorizarOrdensCompra) { // Caso contrário, leva para a lista/fila correspondente.
        _irParaAutorizacoes(aba: AbaModuloAutorizacao.ordensCompra);
      } else {
        _abrirOrdensCompra();
      }
      return;
    }

    final ehSolicitacao = // Identifica notificações ligadas a solicitações.
        item.referenciaTipo == 'solicitacao' ||
        item.categoria == 'solicitacao' ||
        refId != null ||
        numDoc != null;
    if (ehSolicitacao) {
      Solicitacao? sol;
      if (refId != null) {
        sol = _solicitacoesDepartamento
            .where((s) => s.idServidor == refId)
            .firstOrNull;
      }
      if (sol == null && numDoc != null) {
        sol = _solicitacoesDepartamento
            .where((s) => s.numero == numDoc)
            .firstOrNull;
      }
      if (sol != null) { // Abre TelaDetalheSolicitacao direto se encontrada.
        fecharModal?.call();
        _abrirDetalhesSolicitacao(sol);
        return;
      }

      fecharModal?.call(); // Se não encontrar na lista local, abre Autorizações ou Solicitações.
      final textoLower = '${item.assunto} ${item.mensagem}'.toLowerCase();
      if (_sessao.podeAutorizarSolicitacoes &&
          (textoLower.contains('aguarda') || textoLower.contains('autoriz'))) {
        _irParaAutorizacoes(aba: AbaModuloAutorizacao.solicitacoes);
      } else {
        _irParaSolicitacoes();
      }
      return;
    }

    if (fecharModal == null) { // Avisos gerais (por exemplo, manutenção) abrem a Central de Notificações.
      _abrirCentralNotificacoes();
    }
  }

  /// Exibe a central de notificações na parte inferior da tela com marcação de leitura.
  void _abrirCentralNotificacoes() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: CoresAquisio.superficie,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return StatefulBuilder( // Permite atualizar estado visual do modal ao marcar itens como lidos.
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
                          TextButton( // Marca todas como lidas imediatamente na tela e envia ao servidor.
                            onPressed: () {
                              if (!AquisioRepository
                                  .instance
                                  .modoTesteOffline) {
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
                    if (_notificacoesVisiveis.isEmpty)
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
                    for (final item in _notificacoesVisiveis) ...[
                      InkWell(
                        onTap: () { // Marca como lida e abre o destino da notificação.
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

                          _abrirDestinoNotificacao(
                            item,
                            fecharModal: () => Navigator.of(ctx).pop(),
                          );
                        },
                        borderRadius: BorderRadius.circular(12),
                        child: Container( // Fundo azul claro destaca notificações ainda não lidas.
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
                                  if (!item.lida) // Ponto azul sinalizando leitura pendente.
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

  /// Confirma a saída avisando sobre pendências offline, encerra a sessão e volta ao login.
  Future<void> _confirmarSaida() async { // Avisa caso existam itens não sincronizados no aparelho.
    final pendentes = _aguardandoEnvio;

    final confirmar = await showDialog<bool>( // Pede confirmação antes de limpar sessão e dados locais.
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: CoresAquisio.superficie,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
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

  /// Monta a estrutura principal com cabeçalho, faixa de status, corpo da aba e menu inferior.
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

  PreferredSizeWidget _construirCabecalho() { // Barra superior com logotipo, seletor rápido de unidade e sino de notificações.
    final nomeUnidade = _sessao.estabelecimentoNome ?? 'Não informado';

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
              child: InkWell( // Abre a seleção para trocar entre matriz e filiais.
                onTap: _trocarEstabelecimento,
                borderRadius: BorderRadius.circular(10),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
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
                        Flexible( // Evita corte de texto em nomes longos de unidade.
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
          ),
        ],
      ),
      actions: [
        Padding( // Botão do sino com contador de avisos não lidos.
          padding: const EdgeInsets.only(right: 8),
          child: IconButton(
            onPressed: _abrirCentralNotificacoes,
            tooltip: 'Notificações',
            icon: Badge( // Oculta o contador vermelho quando não há avisos não lidos.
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

  /// Faixa superior com status de conexão (Conectado/Sem conexão) e botão Atualizar.
  Widget _faixaConexaoESincronizacao() {
    final horario = _formatarHorario(_sessao.ultimaSincronizacao);

    if (_semConexao) { // Faixa de alerta exibida quando o servidor está inacessível.
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: const BoxDecoration(
          color: CoresAquisio.avisoFundo,
          border: Border(bottom: BorderSide(color: CoresAquisio.avisoBorda)),
        ),
        child: Row(
          children: [
            _iconeSvg('iconeAlerta.svg', tamanho: 15, cor: CoresAquisio.aviso),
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

    return Container( // Faixa discreta com indicador verde e botão de atualização manual.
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
          InkWell( // Desabilitado enquanto uma sincronização já estiver em andamento.
            onTap: _sincronizando ? null : () => _sincronizarAgora(),
            borderRadius: BorderRadius.circular(8),
            child: ConstrainedBox( // Garante área mínima de toque confortável na faixa.
              constraints: const BoxConstraints(minWidth: 48, minHeight: 44),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 10,
                ),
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
          ),
        ],
      ),
    );
  }

  /// Seleciona o conteúdo correspondente à aba ativa no menu inferior.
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

  /// Painel principal (Dashboard) com resumo do usuário, indicadores por status
  /// de Solicitações, Ordens de Compra e atalhos de autorização conforme o perfil.
  // =========================================================================
  // ABA INÍCIO (DASHBOARD) E ABA PERFIL
  // =========================================================================
  /// Aba inicial (dashboard) com boas-vindas, indicadores, pendências e movimentações recentes.
  Widget _abaInicio() {
    return RefreshIndicator(
      color: CoresAquisio.primaria,
      onRefresh: () => _sincronizarAgora(),
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _cartaoBoasVindas(),
            const SizedBox(height: 18),
            BlocoColapsavel(
              headerKey: const Key('cabecalho_inicio_solicitacoes'),
              titulo: 'Solicitações do Departamento',
              comMoldura: false,
              acaoCabecalho: _botaoAcaoSecao(
                'Ver todas',
                () => _irParaSolicitacoes(),
              ),
              child: _gradeStatusSolicitacoes(),
            ),
            if (_sessao.visualizaOrdensCompra) ...[ // Visível apenas para compradores e gerentes de compras.
              const SizedBox(height: 18),
              BlocoColapsavel(
                headerKey: const Key('cabecalho_inicio_ordens'),
                titulo: 'Ordens de Compra',
                comMoldura: false,
                acaoCabecalho: _botaoAcaoSecao(
                  'Ver ordens',
                  _abrirOrdensCompra,
                ),
                child: _cartaoResumoOrdensCompra(),
              ),
            ],
            if (_exibeAbaAutorizacoes) ...[ // Visível apenas para quem aprova solicitações ou ordens.
              const SizedBox(height: 18),
              BlocoColapsavel(
                headerKey: const Key('cabecalho_inicio_autorizacoes'),
                titulo: 'Pendências de Autorização',
                comMoldura: false,
                acaoCabecalho: _botaoAcaoSecao(
                  'Abrir fila',
                  _irParaAutorizacoes,
                ),
                child: _secaoAutorizacoesPendentes(),
              ),
            ],
            const SizedBox(height: 18),
            BlocoColapsavel(
              headerKey: const Key('cabecalho_inicio_recentes'),
              titulo: 'Movimentações Recentes',
              comMoldura: false,
              acaoCabecalho: _botaoAcaoSecao(
                'Acompanhar',
                () => _irParaSolicitacoes(),
              ),
              child: _cartaoSolicitacoesRecentes(),
            ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }

  /// Card de boas-vindas com saudação, perfil, departamento e unidade atual.
  Widget _cartaoBoasVindas() {
    final nomeDepto = _sessao.departamentoNome ?? 'Não informado';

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
          Wrap( // Quebra a etiqueta do perfil para baixo em telas estreitas sem cortar texto.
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
              Container( // Etiqueta com o cargo definido por `_rotuloPerfil`.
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
              OutlinedButton.icon( // Vai diretamente para a aba de busca de produtos.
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

  /// Grade com os contadores clicáveis de solicitações (Abertas, Autorizadas, Concluídas e Aguardando envio).
  Widget _gradeStatusSolicitacoes() {
    final abertas = _contarPorStatus('aberto');
    final autorizadas = _contarPorStatus('autorizado');
    final concluidas = _contarPorStatus('concluido');
    final pendentesEnvio = _aguardandoEnvio;

    return LayoutBuilder(
      builder: (context, constraints) {
        final larguraCard = (constraints.maxWidth - 12) / 2; // Duas colunas com espaçamento de 12px.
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

  /// Card individual de indicador numérico clicável na grade de status.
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
            Row( // Ícone colorido à esquerda + seta indicativa de clique à direita.
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    color: corFundoIcone,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: iconeSvg != null
                      ? _iconeSvg(iconeSvg, tamanho: 18, cor: corDestaque)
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

  /// Abre a listagem completa de ordens de compra.
  void _abrirOrdensCompra() {
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => TelaOrdensCompra(
          sessao: _sessao,
          ordensCompra: _ordensCompra,
          semConexao: _semConexao,
          aoAtualizarOrdem: _atualizarOrdemNaLista,
          aoRecarregar: () => _sincronizarAgora(),
        ),
      ),
    );
  }

  /// Card com resumo das ordens de compra abertas e autorizadas.
  Widget _cartaoResumoOrdensCompra() {
    final autorizadas = _ordensCompra
        .where((o) => o.status == 'autorizado')
        .length;
    final abertas = _ordensCompra.where((o) => o.status == 'aberto').length;
    final subtitulo = _ordensCompra.isEmpty
        ? 'Nenhuma ordem de compra registrada no momento.'
        : '$abertas aberta(s) • $autorizadas autorizada(s) para compra/envio';

    return InkWell(
      key: const Key('atalho_ordens_compra_inicio'),
      onTap: _abrirOrdensCompra,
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
            Container( // Ícone em destaque azul claro para módulo de Ordens de Compra.
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: CoresAquisio.primariaClara,
                borderRadius: BorderRadius.circular(10),
              ),
              child: _iconeSvg(
                'iconeOrdensCompra.svg',
                tamanho: 20,
                cor: CoresAquisio.primaria,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${_ordensCompra.length} ordem(ns) de compra',
                    style: const TextStyle(
                      fontSize: 13.5,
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
            const Icon(
              Icons.chevron_right_rounded,
              color: CoresAquisio.textoSuave,
            ),
          ],
        ),
      ),
    );
  }

  /// Seção com atalhos para solicitações e ordens aguardando autorização do gestor.
  Widget _secaoAutorizacoesPendentes() { // Exibe cartões separados conforme permissões individuais de aprovação.
    return Column(
      children: [
        if (_sessao.podeAutorizarSolicitacoes) // Atalho visível para Gerente de Departamento / Admin.
          _cartaoAtalhoPendencia(
            titulo: 'Autorização de Solicitações',
            subtitulo:
                '$_solicitacoesPendentesAutorizacaoCount solicitações abertas do departamento aguardam avaliação.',
            quantidade: _solicitacoesPendentesAutorizacaoCount,
            iconeSvg: 'iconeAutorizarSol.svg',
            aoTocar: () =>
                _irParaAutorizacoes(aba: AbaModuloAutorizacao.solicitacoes),
          ),
        if (_sessao.podeAutorizarSolicitacoes &&
            _sessao.podeAutorizarOrdensCompra)
          const SizedBox(height: 10),
        if (_sessao.podeAutorizarOrdensCompra) // Atalho visível para Gerente de Compras / Admin.
          _cartaoAtalhoPendencia(
            titulo: 'Autorização de Ordens de Compra',
            subtitulo:
                '$_ordensCompraPendentes ordens montadas pelos compradores aguardam liberação para envio ao fornecedor.',
            quantidade: _ordensCompraPendentes,
            iconeSvg: 'iconeAutorizarOC.svg',
            aoTocar: () =>
                _irParaAutorizacoes(aba: AbaModuloAutorizacao.ordensCompra),
          ),
      ],
    );
  }

  /// Card de atalho clicável para abrir uma fila específica de autorizações.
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
            Container( // Ícone em destaque âmbar sinalizando fila pendente de decisão.
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: CoresAquisio.avisoFundo,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: CoresAquisio.avisoBorda),
              ),
              child: _iconeSvg(iconeSvg, tamanho: 20, cor: CoresAquisio.aviso),
            ),
            const SizedBox(width: 12),
            Expanded( // Título da fila e quantidade descritiva aguardando ação.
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

  /// Lista as 3 movimentações mais recentes de solicitações no dashboard.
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

  /// Linha resumida de solicitação exibida no bloco de movimentações recentes.
  Widget _linhaSolicitacao(Solicitacao sol) {
    final codigo = sol.codigoFormatado ?? 'Rascunho local';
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
            PilulaStatusCompra( // Rascunhos locais exibem etiqueta âmbar "Aguardando envio".
              status: aguardaEnvio ? 'aguardando_envio' : sol.status,
            ),
          ],
        ),
      ),
    );
  }

  /// Abre os detalhes da solicitação selecionada e propaga alterações para a lista principal.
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

  /// Botão de ação rápida exibido no cabeçalho de blocos colapsáveis.
  Widget _botaoAcaoSecao(String acaoRotulo, VoidCallback aoTocarAcao) {
    return TextButton(
      onPressed: aoTocarAcao,
      style: TextButton.styleFrom(
        foregroundColor: CoresAquisio.primaria,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        minimumSize: const Size(48, 44),
        tapTargetSize: MaterialTapTargetSize.padded,
      ),
      child: Text(
        acaoRotulo,
        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
      ),
    );
  }

  /// Recalcula os 5 produtos mais recentes do departamento para o catálogo em memória.
  void _atualizarRecentesDoDepartamento() {
    final ids = SolicitacaoRepository.extrairIdsRecentesDoDepartamento(
      _solicitacoesDepartamento,
      departamentoId: _sessao.departamentoId,
      limite: 5,
    );
    CatalogoProdutosPadrao.atualizarCache(idsRecentes: ids);
  }

  /// Aba de consulta ao catálogo de produtos incorporada na navegação principal.
  Widget _abaProdutosInicial() {
    return const TelaBuscaProdutos(incorporada: true);
  }

  /// Aba de listagem e gerenciamento de solicitações incorporada na tela inicial.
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
        _atualizarRecentesDoDepartamento();
      },
    );
  }

  /// Atualiza ou insere uma solicitação na lista em memória e reavalia alertas locais.
  void _atualizarSolicitacaoNaLista(Solicitacao atualizada) {
    setState(() {
      // Procura pelo identificador local (rascunho offline) ou pelo identificador do servidor.
      final idx = _solicitacoesDepartamento.indexWhere((s) {
        if (atualizada.idLocal != null && s.idLocal == atualizada.idLocal) {
          return true;
        }
        final idAtu = atualizada.idServidor;
        final idS = s.idServidor;
        return idAtu != null && idS == idAtu;
      });
      if (idx >= 0) {
        _solicitacoesDepartamento[idx] = atualizada;
      } else {
        _solicitacoesDepartamento = [atualizada, ..._solicitacoesDepartamento];
      }
    });
    _atualizarRecentesDoDepartamento();
    NotificacaoSistemaService.instance
        .processarAtualizacoesDeStatus(
          sessao: _sessao,
          solicitacoes: _solicitacoesDepartamento,
          ordensCompra: _ordensCompra,
          notificacoes: _notificacoes,
        )
        .ignore();
  }

  /// Atualiza uma ordem de compra na lista em memória após aprovação ou reversão.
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
          sessao: _sessao,
          solicitacoes: _solicitacoesDepartamento,
          ordensCompra: _ordensCompra,
          notificacoes: _notificacoes,
        )
        .ignore();
  }

  /// Aba da Central de Autorizações incorporada na tela inicial.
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

  /// Aba Perfil com dados da conta, troca de unidade, senha, notificações, sincronização e saída.
  Widget _abaPerfil() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // Identificação do usuário, cargo, departamento e estabelecimento ativo.
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: CoresAquisio.superficie,
            borderRadius: BorderRadius.circular(14),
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
                _sessao.departamentoNome ?? 'Não informado',
              ),
              const SizedBox(height: 8),
              _linhaDadoPerfil(
                'Estabelecimento ativo',
                _sessao.estabelecimentoNome ?? 'Não informado',
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        // Lista de ações da conta (unidade, senha, notificações, sincronização manual e saída).
        Material(
          color: CoresAquisio.superficie,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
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
                key: const Key('item_perfil_notificacoes'),
                leading: _iconeSvg(
                  'iconeNotificacao.svg',
                  tamanho: 20,
                  cor: CoresAquisio.primaria,
                ),
                title: const Text(
                  'Notificações',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  _subtituloNotificacoesPerfil(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12.5),
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: _abrirPreferenciasNotificacao,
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
              // Exibe confirmação antes de apagar a sessão e os dados salvos no aparelho.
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

  /// Resumo exibido abaixo de "Notificações no celular" na aba Perfil conforme perfil e status.
  String _subtituloNotificacoesPerfil() {
    final servico = NotificacaoSistemaService.instance;
    if (!servico.notificacoesAtivas) {
      return 'Desativadas neste aparelho';
    }
    if (_exibeAbaAutorizacoes) {
      return 'Status e resumo de autorizações (${servico.frequenciaResumoGerente.rotulo})';
    }
    if (_sessao.visualizaOrdensCompra) {
      return 'Solicitações e ordens: ${servico.frequenciaStatus.rotulo}';
    }
    return 'Solicitações: ${servico.frequenciaStatus.rotulo}';
  }

  /// Abre as preferências de notificação e atualiza o resumo exibido no Perfil ao retornar.
  Future<void> _abrirPreferenciasNotificacao() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => TelaPreferenciasNotificacao(
          sessao: _sessao,
          solicitacoesDepartamento: _solicitacoesDepartamento,
          ordensCompra: _ordensCompra,
        ),
      ),
    );
    if (mounted) setState(() {});
  }

  /// Linha de exibição de dado cadastral no cartão do Perfil.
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

  /// Carrega imediatamente os dados salvos no banco local e depois sincroniza com o servidor.
  Future<void> _inicializarDadosLocaisERemotos() async {
    try {
      final cache = await AquisioRepository.instance.carregarCacheLocal(
        visualizaOrdensCompra: _sessao.visualizaOrdensCompra,
      );
      if (!mounted) return;
      if (cache.solicitacoes.isNotEmpty ||
          cache.notificacoes.isNotEmpty ||
          cache.ordensCompra.isNotEmpty) {
        setState(() {
          _solicitacoesDepartamento = cache.solicitacoes;
          _notificacoes = cache.notificacoes;
          _ordensCompra = cache.ordensCompra;
        });
        _atualizarRecentesDoDepartamento();
      }
    } catch (_) {}

    if (!mounted) return;
    if (!_semConexao) {
      await _sincronizarAgora(silencioso: true);
    }
  }
}
