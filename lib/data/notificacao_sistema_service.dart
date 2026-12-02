import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

import '../model/notificacao.dart';
import '../model/ordem_compra.dart';
import '../model/sessao.dart';
import '../model/solicitacao.dart';
import 'codigo_padrao.dart';

/// Frequência de notificações no celular para mudanças de status
/// de Solicitações e Ordens de Compra (usuários e compradores/gestores).
enum FrequenciaNotificacaoStatus {
  imediata('imediata', 'Imediata (a cada atualização)', Duration.zero),
  aCadaHora('a_cada_hora', 'A cada 1 hora', Duration(hours: 1)),
  duasVezesAoDia(
    'duas_vezes_dia',
    '2 vezes ao dia (a cada 12h)',
    Duration(hours: 12),
  ),
  umaVezAoDia('uma_vez_dia', '1 vez ao dia (a cada 24h)', Duration(hours: 24)),
  desativada('desativada', 'Desativada', Duration(days: 36500));

  const FrequenciaNotificacaoStatus(
    this.codigo,
    this.rotulo,
    this.intervaloMinimo,
  );
  final String codigo;
  final String rotulo;
  final Duration intervaloMinimo;

  static FrequenciaNotificacaoStatus fromCodigo(String? codigo) {
    for (final item in values) {
      if (item.codigo == codigo) return item;
    }
    return FrequenciaNotificacaoStatus.imediata;
  }
}

/// Frequência do resumo periódico de autorizações pendentes para o Gerente
/// (informa quantas solicitações e/ou ordens de compra aguardam autorização).
enum FrequenciaResumoGerente {
  duasVezesAoDia(
    'duas_vezes_dia',
    '2 vezes ao dia (Manhã e Tarde)',
    Duration(hours: 12),
  ),
  umaVezAoDia('uma_vez_dia', '1 vez ao dia', Duration(hours: 24)),
  aCada4Horas('a_cada_4_horas', 'A cada 4 horas', Duration(hours: 4)),
  desativada('desativada', 'Desativado', Duration(days: 36500));

  const FrequenciaResumoGerente(this.codigo, this.rotulo, this.intervaloMinimo);
  final String codigo;
  final String rotulo;
  final Duration intervaloMinimo;

  static FrequenciaResumoGerente fromCodigo(String? codigo) {
    for (final item in values) {
      if (item.codigo == codigo) return item;
    }
    return FrequenciaResumoGerente.duasVezesAoDia;
  }
}

/// Registro de uma notificação disparada para a barra do sistema operacional.
class DisparoNotificacaoSistema {
  final int id;
  final String titulo;
  final String mensagem;
  final String tipo; // 'status', 'resumo_gerente' ou 'manutencao'
  final DateTime horario;
  final String topico;

  const DisparoNotificacaoSistema({
    required this.id,
    required this.titulo,
    required this.mensagem,
    required this.tipo,
    required this.horario,
    this.topico = NotificacaoSistemaService.topicoPadrao,
  });
}

/// Serviço que integra o canal de notificações push (Firebase Cloud Messaging /
/// NotificationManager nativo do Android) configurado via `google-services.json`,
/// mantendo por padrão a inscrição no tópico `aquisio-default` para avisos de
/// agendamento de manutenção e inativação temporária do sistema.
class NotificacaoSistemaService {
  NotificacaoSistemaService._();

  static final NotificacaoSistemaService instance =
      NotificacaoSistemaService._();

  static const MethodChannel _canal = MethodChannel(
    'aquisio/notificacoes_sistema',
  );

  /// Configurações extraídas do arquivo `google-services.json` (projeto `aquisio-tech`).
  static const String firebaseProjectId = 'aquisio-tech';
  static const String firebaseProjectNumber = '419731654511';
  static const String firebaseAppId =
      '1:419731654511:android:2676cf5dc59fcb6bf1ca9a';
  static const String firebaseApiKey =
      'AIzaSyAcrNgHhZZXau6qAvK8v1_SJ5qP8yufRC4';
  static const String firebasePackageName = 'br.com.aquisio.mobile';
  static const String firebaseStorageBucket =
      'aquisio-tech.firebasestorage.app';

  /// Tópico FCM padrão para avisos de agendamento de manutenção / inativação temporária do sistema.
  static const String topicoPadrao = 'aquisio-default';
  static const String topicoManutencao = 'aquisio-default';

  /// Gera o tópico FCM da empresa (`aquisio_empresa_<empresaId>`).
  static String gerarTopicoEmpresa(int empresaId) =>
      'aquisio_empresa_$empresaId';

  /// Gera o tópico FCM do usuário separado por empresa
  /// (`aquisio_empresa_<empresaId>_usuario_<usuarioId>`), ou
  /// `aquisio_fcm_usuario_<usuarioId>` quando não houver empresa vinculada.
  static String gerarTopicoUsuario({required int usuarioId, int? empresaId}) {
    if (empresaId != null && empresaId > 0) {
      return 'aquisio_empresa_${empresaId}_usuario_$usuarioId';
    }
    return 'aquisio_fcm_usuario_$usuarioId';
  }

  static Map<String, dynamic> get configuracaoFirebase =>
      const <String, dynamic>{
        'project_id': firebaseProjectId,
        'project_number': firebaseProjectNumber,
        'mobilesdk_app_id': firebaseAppId,
        'package_name': firebasePackageName,
        'storage_bucket': firebaseStorageBucket,
        'api_key': firebaseApiKey,
        'topico_padrao': topicoPadrao,
      };

  // Preferências locais de ativação e frequências (carregadas do arquivo JSON).
  bool _notificacoesAtivas = true;
  FrequenciaNotificacaoStatus _frequenciaStatus =
      FrequenciaNotificacaoStatus.imediata;
  FrequenciaResumoGerente _frequenciaResumoGerente =
      FrequenciaResumoGerente.duasVezesAoDia;

  // Controle de horários dos últimos disparos para respeitar os intervalos.
  DateTime? _ultimoDisparoStatus;
  DateTime? _ultimoDisparoResumoGerente;

  // Identificadores e estado atual de inscrição do Firebase Cloud Messaging (FCM).
  String? _tokenFcm;
  String _topicoFcm = topicoPadrao;
  String? _topicoEmpresa;
  String? _topicoUsuario;
  bool _listenerNativoConfigurado = false;

  /// Conjunto dos tópicos FCM em que o aparelho está inscrito nesta sessão.
  final Set<String> _topicosInscritos = <String>{topicoPadrao};

  /// Quando `true`, os avisos de mudança de status e de notificação nova chegam
  /// por push do servidor (Firebase) e o app não gera o aviso local equivalente.
  bool pushServidorAtivo = true;

  // Mapas de estado anterior e IDs já exibidos para evitar notificações duplicadas.
  final Map<int, String> _ultimoStatusSolicitacao = <int, String>{};
  final Map<int, String> _ultimoStatusOrdem = <int, String>{};
  final Set<int> _idsNotificacoesApiExibidas = <int>{};
  final List<DisparoNotificacaoSistema> _historicoDisparos =
      <DisparoNotificacaoSistema>[];

  /// Callback opcional acionado quando uma notificação push FCM chega em tempo real.
  void Function(Notificacao notificacao)? aoReceberNotificacaoPush;

  /// Callback opcional acionado quando o usuário toca na notificação na barra do Android.
  void Function(Notificacao notificacao, String? tipo)?
  aoTocarNotificacaoSistema;

  /// Indica se as notificações operacionais na barra do celular estão ativadas.
  bool get notificacoesAtivas => _notificacoesAtivas;

  /// Frequência escolhida para avisos de alteração de status (imediata, 1h, 2x/dia, 1x/dia).
  FrequenciaNotificacaoStatus get frequenciaStatus => _frequenciaStatus;

  /// Frequência escolhida para o resumo de autorizações pendentes do gerente.
  FrequenciaResumoGerente get frequenciaResumoGerente =>
      _frequenciaResumoGerente;

  /// Token real do Firebase Cloud Messaging (FCM) deste aparelho, quando disponível.
  String? get tokenFcm => _tokenFcm;

  /// Tópico FCM global de avisos do sistema (`aquisio-default`).
  String get topicoFcm => _topicoFcm;

  /// Tópico FCM da empresa ativa (`aquisio_empresa_<empresaId>`).
  String? get topicoEmpresa => _topicoEmpresa;

  /// Tópico FCM exclusivo do usuário logado na empresa (`aquisio_empresa_<empresaId>_usuario_<id>`).
  String? get topicoUsuario => _topicoUsuario;

  /// Lista somente leitura dos tópicos FCM em que o aparelho está inscrito.
  List<String> get topicosInscritos => List.unmodifiable(_topicosInscritos);

  /// Histórico recente de notificações disparadas localmente neste aparelho.
  List<DisparoNotificacaoSistema> get historicoDisparos =>
      List.unmodifiable(_historicoDisparos);

  /// Inicializa o Firebase FCM e garante a assinatura no tópico padrão `aquisio-default`
  /// para avisos de agendamento de manutenção mesmo antes do login.
  Future<void> inicializarFirebasePadrao() async {
    await carregarPreferencias();
    _topicoFcm = topicoPadrao;
    _topicosInscritos.add(topicoPadrao);

    if (Platform.environment.containsKey('FLUTTER_TEST')) { // Evita acionar canal nativo durante testes.
      return;
    }

    _configurarEscutaFcmNativo();

    try {
      final resp = await _canal.invokeMapMethod<String, dynamic>( // Chama o código nativo Android (MainActivity.kt) para iniciar o FCM.
        'inicializarFirebase',
        <String, dynamic>{
          'projectId': firebaseProjectId,
          'projectNumber': firebaseProjectNumber,
          'appId': firebaseAppId,
          'packageName': firebasePackageName,
          'topico': topicoPadrao,
          'topicoPadrao': topicoPadrao,
          'topicos': _topicosInscritos.toList(),
        },
      );
      if (resp != null && resp['tokenFcm'] != null) {
        _tokenFcm = resp['tokenFcm'].toString();
      }
    } catch (_) {}
  }

  /// Inicializa o Firebase FCM para a sessão autenticada, mantendo por padrão o tópico
  /// `aquisio-default` (avisos de agendamento de manutenção) e adicionando os tópicos
  /// separados por empresa (`aquisio_empresa_<empresaId>` e
  /// `aquisio_empresa_<empresaId>_usuario_<usuarioId>`).
  Future<void> inicializarParaSessao(Sessao sessao) async {
    await carregarPreferencias();
    final empresaId = sessao.empresaId;
    final topicoEmpresaAtual = (empresaId != null && empresaId > 0)
        ? gerarTopicoEmpresa(empresaId)
        : null;
    final topicoIndividual = gerarTopicoUsuario(
      usuarioId: sessao.usuarioId,
      empresaId: empresaId,
    );

    if (_topicoUsuario != null && _topicoUsuario != topicoIndividual) { // Cancela inscrição do usuário anterior ao trocar de conta.
      await cancelarInscricaoTopico(_topicoUsuario!);
    }
    if (_topicoEmpresa != null && _topicoEmpresa != topicoEmpresaAtual) { // Limpa o tópico da empresa antiga.
      await cancelarInscricaoTopico(_topicoEmpresa!);
    }

    _topicoFcm = topicoPadrao; // Mantém sempre o tópico global `aquisio-default`.
    _topicoEmpresa = topicoEmpresaAtual;
    _topicoUsuario = topicoIndividual;
    _topicosInscritos // Remove tópicos antigos de outras contas ou empresas antes de inscrever os atuais.
      ..removeWhere(
        (t) =>
            (t.startsWith('aquisio_fcm_usuario_') ||
                t.startsWith('aquisio_empresa_')) &&
            t != topicoIndividual &&
            t != topicoEmpresaAtual,
      )
      ..add(topicoPadrao);

    // Só inscreve nos tópicos pessoais quando as notificações estiverem ativadas.
    if (_notificacoesAtivas) {
      _topicosInscritos.add(topicoIndividual);
      if (topicoEmpresaAtual != null) {
        _topicosInscritos.add(topicoEmpresaAtual);
      }
    } else { // Remove assinaturas operacionais mantendo apenas o tópico global de manutenção.
      _topicosInscritos.remove(topicoIndividual);
      if (topicoEmpresaAtual != null) {
        _topicosInscritos.remove(topicoEmpresaAtual);
      }
    }

    if (Platform.environment.containsKey('FLUTTER_TEST')) { // Evita acionar canal nativo fora do aplicativo real.
      return;
    }

    _configurarEscutaFcmNativo();

    try {
      final resp = await _canal.invokeMapMethod<String, dynamic>( // Inicia o SDK nativo com as configurações do google-services.json.
        'inicializarFirebase',
        <String, dynamic>{
          'projectId': firebaseProjectId,
          'projectNumber': firebaseProjectNumber,
          'appId': firebaseAppId,
          'packageName': firebasePackageName,
          'usuarioId': sessao.usuarioId,
          'empresaId': empresaId,
          'topico': topicoPadrao,
          'topicoPadrao': topicoPadrao,
          if (_notificacoesAtivas && topicoEmpresaAtual != null)
            'topicoEmpresa': topicoEmpresaAtual,
          'topicoUsuario': _notificacoesAtivas ? topicoIndividual : null,
          'topicos': _topicosInscritos.toList(),
        },
      );
      if (resp != null && resp['tokenFcm'] != null) {
        _tokenFcm = resp['tokenFcm'].toString();
      }
    } catch (_) {}

    // Reconcilia inscrições antigas persistidas no dispositivo quando desativado.
    if (!_notificacoesAtivas) {
      await cancelarInscricaoTopico(topicoIndividual);
      if (topicoEmpresaAtual != null) {
        await cancelarInscricaoTopico(topicoEmpresaAtual);
      }
    }
  }

  /// Inscreve o dispositivo em um tópico FCM adicional mantendo sempre `aquisio-default`.
  Future<void> inscreverTopico(String topico) async {
    final limpo = topico.trim();
    if (limpo.isEmpty) return;
    _topicosInscritos
      ..add(topicoPadrao)
      ..add(limpo);

    if (Platform.environment.containsKey('FLUTTER_TEST')) {
      return;
    }

    try {
      await _canal.invokeMethod<bool>('inscreverTopico', <String, dynamic>{
        'topico': limpo,
      });
    } catch (_) {}
  }

  /// Remove a inscrição de um tópico secundário sem remover o tópico padrão `aquisio-default`.
  Future<void> cancelarInscricaoTopico(String topico) async {
    final limpo = topico.trim();
    if (limpo.isEmpty || limpo == topicoPadrao) return;
    _topicosInscritos.remove(limpo);

    if (Platform.environment.containsKey('FLUTTER_TEST')) {
      return;
    }

    try {
      await _canal.invokeMethod<bool>(
        'cancelarInscricaoTopico',
        <String, dynamic>{'topico': limpo},
      );
    } catch (_) {}
  }

  /// Desvincula os tópicos FCM individuais do usuário e da empresa ao fazer logout,
  /// mantendo apenas o tópico global `aquisio-default` (avisos de manutenção).
  Future<void> encerrarSessaoUsuario() async {
    // 1. Guarda referências atuais e zera estado em memória antes de desinscrever.
    final topicoAntigo = _topicoUsuario;
    final topicoEmpresaAntigo = _topicoEmpresa;
    _topicoUsuario = null;
    _topicoEmpresa = null;
    if (topicoAntigo != null) {
      await cancelarInscricaoTopico(topicoAntigo);
    }
    if (topicoEmpresaAntigo != null) {
      await cancelarInscricaoTopico(topicoEmpresaAntigo);
    }
    // 2. Por segurança, remove qualquer outro tópico de usuário/empresa ainda inscrito.
    for (final t
        in _topicosInscritos
            .where(
              (t) =>
                  t.startsWith('aquisio_fcm_usuario_') ||
                  t.startsWith('aquisio_empresa_'),
            )
            .toList()) {
      await cancelarInscricaoTopico(t);
    }
    // 3. Limpa caches de controle de status e IDs já exibidos para a próxima sessão.
    _ultimoStatusSolicitacao.clear();
    _ultimoStatusOrdem.clear();
    _idsNotificacoesApiExibidas.clear();
  }

  /// Registra o listener do MethodChannel para receber eventos FCM vindos do Android (Kotlin).
  void _configurarEscutaFcmNativo() {
    // Evita registrar múltiplos handlers duplicados no canal nativo.
    if (_listenerNativoConfigurado) return;
    _listenerNativoConfigurado = true;

    _canal.setMethodCallHandler((call) async { // Recebe eventos enviados pelo código Android nativo (MainActivity / Service).
      // 1. Firebase gerou ou renovou o token FCM do aparelho.
      if (call.method == 'onNovoTokenFcm') {
        final args = call.arguments;
        if (args is Map && args['tokenFcm'] != null) {
          _tokenFcm = args['tokenFcm'].toString();
        }
      // 2. Push recebido com o app em primeiro plano: registra no histórico e atualiza o sino.
      } else if (call.method == 'onMensagemFcmRecebida') { // Converte a mensagem push em item na Central de Notificações.
        final args = call.arguments;
        if (args is Map) {
          final id =
              int.tryParse(args['id']?.toString() ?? '') ??
              (DateTime.now().millisecondsSinceEpoch % 90000) + 50000; // Faixa 50000+ para não colidir com IDs do servidor.
          final titulo = (args['titulo'] ?? 'Manutenção Programada — AQUISIO')
              .toString();
          final mensagem = (args['mensagem'] ?? '').toString();
          final categoria = (args['categoria'] ?? 'manutencao').toString();
          final topico = (args['topico'] ?? topicoPadrao).toString();

          final ehManutencao = // Classifica como aviso global de manutenção se veio de aquisio-default.
              topico == topicoPadrao ||
              categoria.toLowerCase() == 'manutencao' ||
              categoria.toLowerCase() == 'agendamento';

          final registro = DisparoNotificacaoSistema(
            id: id,
            titulo: titulo,
            mensagem: mensagem,
            tipo: ehManutencao ? 'manutencao' : 'status',
            horario: DateTime.now(),
            topico: topico,
          );
          _adicionarAoHistorico(registro);

          final notif = Notificacao.fromMap({
            'id': id,
            'assunto': titulo,
            'mensagem': mensagem,
            'categoria': ehManutencao ? 'manutencao' : categoria,
            'lida': false,
            'data': registro.horario.toIso8601String(),
            'referencia_tipo': args['referenciaTipo'],
            'referencia_id': args['referenciaId'],
            'destinatario_id': args['destinatarioId'],
          });
          // Marca como exibida para evitar disparo local repetido quando a API sincronizar.
          _idsNotificacoesApiExibidas.add(id);
          aoReceberNotificacaoPush?.call(notif);
        }
      // 3. Usuário tocou em uma notificação na barra do Android.
      } else if (call.method == 'onNotificacaoTocada') {
        final args = call.arguments;
        if (args is Map) {
          _processarToqueNat(args);
        }
      }
      return null;
    });
  }

  /// Converte os dados do Intent nativo em [Notificacao] e aciona o callback de navegação.
  void _processarToqueNat(Map<dynamic, dynamic> args) {
    final id =
        int.tryParse(args['id']?.toString() ?? '') ??
        (DateTime.now().millisecondsSinceEpoch % 90000) + 50000;
    final titulo = (args['titulo'] ?? 'AQUISIO Mobile').toString();
    final mensagem = (args['mensagem'] ?? '').toString();
    final tipo = args['tipo']?.toString();
    // Quando os dados recebidos não informam categoria explícita, deduz pelo título da notificação.
    final categoria =
        (args['categoria'] ??
                (titulo.toLowerCase().contains('ordem')
                    ? 'ordem'
                    : titulo.toLowerCase().contains('solicita')
                    ? 'solicitacao'
                    : 'sistema'))
            .toString();

    final notif = Notificacao.fromMap({
      'id': id,
      'assunto': titulo,
      'mensagem': mensagem,
      'categoria': categoria,
      'lida': true,
      'data': DateTime.now().toIso8601String(),
      'referencia_tipo': args['referenciaTipo'],
      'referencia_id': args['referenciaId'],
    });
    aoTocarNotificacaoSistema?.call(notif, tipo);
  }

  /// Verifica se o app foi aberto a partir do toque em uma notificação da barra do Android.
  Future<void> verificarNotificacaoTocadaAoIniciar() async {
    if (Platform.environment.containsKey('FLUTTER_TEST')) return;
    try {
      final pendente = await _canal.invokeMapMethod<String, dynamic>(
        'consumirNotificacaoTocada',
      );
      if (pendente != null) {
        _processarToqueNat(pendente);
      }
    } catch (_) {}
  }

  /// Dispara e registra imediatamente um aviso de agendamento de manutenção ou
  /// inativação temporária do sistema recebido pelo tópico padrão `aquisio-default`.
  ///
  /// Avisos de manutenção do sistema ignoram bloqueios de frequência de status para
  /// garantir que todos os usuários sejam avisados sobre janelas de indisponibilidade.
  Future<Notificacao> registrarAvisoManutencao({
    required String titulo,
    required String mensagem,
    int? id,
    DateTime? horario,
    String topico = topicoPadrao,
  }) async {
    final instante = horario ?? DateTime.now();
    final notifId = id ?? (50000 + (_historicoDisparos.length + 1));

    await exibirNotificacaoNoCelular(
      id: notifId,
      titulo: titulo,
      mensagem: mensagem,
      tipo: 'manutencao',
      horario: instante,
      topico: topico,
    );

    final notificacao = Notificacao(
      id: notifId,
      assunto: titulo,
      mensagem: mensagem,
      categoria: 'manutencao',
      lida: false,
      data: instante,
    );
    _idsNotificacoesApiExibidas.add(notifId);
    aoReceberNotificacaoPush?.call(notificacao);
    return notificacao;
  }

  /// Ativa ou desativa as notificações operacionais na barra do dispositivo,
  /// atualizando as inscrições pessoais no Firebase (mantendo `aquisio-default`).
  Future<void> definirNotificacoesAtivas(bool ativas) async {
    _notificacoesAtivas = ativas;
    await _salvarPreferencias();

    final topicosPessoais = <String>{ // Coleta apenas tópicos individuais (empresa e usuário), preservando aquisio-default.
      if (_topicoUsuario != null && _topicoUsuario!.isNotEmpty)
        _topicoUsuario!,
      if (_topicoEmpresa != null && _topicoEmpresa!.isNotEmpty)
        _topicoEmpresa!,
    };

    for (final topico in topicosPessoais) {
      if (ativas) {
        await inscreverTopico(topico);
      } else {
        await cancelarInscricaoTopico(topico);
      }
    }
  }

  /// Atualiza a frequência de alertas de atualização de status (Solicitações e OCs).
  Future<void> definirFrequenciaStatus(
    FrequenciaNotificacaoStatus novaFrequencia,
  ) async {
    _frequenciaStatus = novaFrequencia;
    await _salvarPreferencias();
  }

  /// Atualiza a frequência do resumo diário de autorizações pendentes para o Gerente.
  Future<void> definirFrequenciaResumoGerente(
    FrequenciaResumoGerente novaFrequencia,
  ) async {
    _frequenciaResumoGerente = novaFrequencia;
    await _salvarPreferencias();
  }

  /// Registra o estado inicial das solicitações/ordens já conhecidas sem disparar alerta duplicado.
  void registrarEstadoBase({ // Usado na abertura ou em testes para não notificar registros antigos como novos.
    required List<Solicitacao> solicitacoes,
    required List<OrdemCompra> ordensCompra,
    required List<Notificacao> notificacoes,
  }) {
    for (final s in solicitacoes) {
      final chave = s.idServidor ?? s.idLocal;
      if (chave != null) {
        _ultimoStatusSolicitacao[chave] = s.status.toLowerCase();
      }
    }
    for (final oc in ordensCompra) {
      _ultimoStatusOrdem[oc.id] = oc.status.toLowerCase();
    }
    for (final n in notificacoes) {
      _idsNotificacoesApiExibidas.add(n.id);
    }
  }

  /// Verifica se uma notificação é um aviso global de agendamento de manutenção /
  /// inativação temporária do sistema (tópico `aquisio-default`).
  static bool ehNotificacaoManutencao(Notificacao n) { // Detecta aviso de manutenção pela categoria ou por palavras-chave no texto.
    final cat = n.categoria.toLowerCase();
    if (cat == 'manutencao' || cat == 'agendamento' || cat == 'inativacao') {
      return true;
    }
    if (cat == 'sistema' || cat == 'alerta') {
      final texto = '${n.assunto} ${n.mensagem}'.toLowerCase();
      return texto.contains('manutenção') ||
          texto.contains('manutencao') ||
          texto.contains('inativ') ||
          texto.contains('indispon');
    }
    return false;
  }

  /// Verifica se uma notificação deve ser exibida ao usuário de [sessao].
  ///
  /// `GET /api/notificacoes` já devolve apenas avisos com
  /// `usuario_destinatario_id` igual ao usuário logado (solicitante, comprador
  /// responsável, gerentes e demais filas de trabalho definidas pelo backend).
  /// Por isso só se descarta um aviso explicitamente endereçado a outro usuário
  /// e avisos de Ordem de Compra para quem não acessa ordens. Avisos de
  /// manutenção/sistema (`aquisio-default`) são exibidos a todos.
  ///
  /// [solicitacoes] e [ordensCompra] são mantidos por compatibilidade.
  static bool notificacaoDestinadaAoUsuario(
    Notificacao n, {
    required Sessao sessao,
    List<Solicitacao> solicitacoes = const [],
    List<OrdemCompra> ordensCompra = const [],
  }) {
    // Avisos de indisponibilidade programada ignoram bloqueios de frequência.
    if (ehNotificacaoManutencao(n)) {
      return true;
    }

    // Descarta notificações endereçadas explicitamente a outro usuário.
    if (n.destinatarioId != null && n.destinatarioId != sessao.usuarioId) {
      return false;
    }

    final cat = n.categoria.toLowerCase();
    final ref = n.referenciaTipo?.toLowerCase();
    final ehOrdem = cat == 'ordem' || ref == 'ordem_compra';
    if (ehOrdem) {
      return sessao.visualizaOrdensCompra; // Solicitante comum não recebe avisos de Ordem de Compra.
    }

    // Funcionalidades exclusivas do sistema web (cotações, notas fiscais etc.) não aparecem no app.
    final ehSolicitacao = cat == 'solicitacao' || ref == 'solicitacao';
    return ehSolicitacao;
  }

  /// Detecta mudanças de status em Solicitações (apenas do solicitante), Ordens
  /// de Compra (apenas do comprador responsável) e avisos de manutenção (`aquisio-default`),
  /// disparando a notificação na barra do celular conforme a frequência configurada.
  Future<int> processarAtualizacoesDeStatus({
    Sessao? sessao,
    required List<Solicitacao> solicitacoes,
    required List<OrdemCompra> ordensCompra,
    required List<Notificacao> notificacoes,
    DateTime? agora,
  }) async {
    final incluiOrdens = sessao?.visualizaOrdensCompra ?? true;
    final instante = agora ?? DateTime.now();
    final mensagensPendentes =
        <
          ({int id, String titulo, String corpo, String? refTipo, int? refId})
        >[];
    final avisosManutencao = <({int id, String titulo, String corpo})>[];

    // 1. Mudanças diretas de status em Solicitações (somente para o solicitante).
    for (final s in solicitacoes) {
      final chave = s.idServidor ?? s.idLocal;
      if (chave == null) continue;
      final novoStatus = s.status.toLowerCase();
      final statusAnterior = _ultimoStatusSolicitacao[chave];
      _ultimoStatusSolicitacao[chave] = novoStatus;

      // Com pushServidorAtivo ligado, evita duplicar na barra o aviso já enviado pelo FCM.
      final ehSolicitante = sessao == null || s.pertenceAoSolicitante(sessao);
      if (!pushServidorAtivo &&
          ehSolicitante &&
          statusAnterior != null &&
          statusAnterior != novoStatus) {
        mensagensPendentes.add((
          id: 10000 + chave, // Faixa 10000+ reservada para mudanças locais de Solicitação.
          titulo:
              'Solicitação ${s.codigoFormatado ?? CodigoPadrao.documento('SOL', chave, exercicio: s.exercicio, dataReferencia: s.dataAbertura)} atualizada',
          corpo:
              'Status alterado de ${_rotuloStatus(statusAnterior)} para ${_rotuloStatus(novoStatus)}.',
          refTipo: 'solicitacao',
          refId: chave,
        ));
      }
    }

    // 2. Mudanças diretas de status em Ordens de Compra (somente para o comprador responsável).
    if (incluiOrdens) {
      for (final oc in ordensCompra) {
        final novoStatus = oc.status.toLowerCase();
        final statusAnterior = _ultimoStatusOrdem[oc.id];
        _ultimoStatusOrdem[oc.id] = novoStatus;

        final ehComprador = sessao == null || oc.pertenceAoComprador(sessao);
        if (!pushServidorAtivo &&
            ehComprador &&
            statusAnterior != null &&
            statusAnterior != novoStatus) {
          mensagensPendentes.add((
            id: 20000 + oc.id, // Faixa 20000+ reservada para mudanças locais de Ordem de Compra.
            titulo: 'Ordem de Compra ${oc.codigoFormatado} atualizada',
            corpo:
                'Status alterado de ${_rotuloStatus(statusAnterior)} para ${_rotuloStatus(novoStatus)}.',
            refTipo: 'ordem_compra',
            refId: oc.id,
          ));
        }
      }
    }

    // 3. Novas notificações não lidas vindas da API ou do FCM destinadas a este usuário.
    final tinhaBaseNotif = _idsNotificacoesApiExibidas.isNotEmpty;
    for (final n in notificacoes) {
      final jaVista = _idsNotificacoesApiExibidas.contains(n.id);
      _idsNotificacoesApiExibidas.add(n.id);
      if (sessao != null &&
          !notificacaoDestinadaAoUsuario(
            n,
            sessao: sessao,
            solicitacoes: solicitacoes,
            ordensCompra: ordensCompra,
          )) {
        continue;
      }

      if (!jaVista && !n.lida && ehNotificacaoManutencao(n)) { // Manutenção dispara alerta imediato.
        avisosManutencao.add((
          id: 50000 + n.id,
          titulo: n.assunto,
          corpo: n.mensagem,
        ));
        continue;
      }

      if (!pushServidorAtivo && tinhaBaseNotif && !jaVista && !n.lida) { // Só gera alerta local quando o push do servidor estiver desativado.
        mensagensPendentes.add((
          id: 30000 + n.id, // Faixa 30000+ reservada para notificações sincronizadas da API.
          titulo: n.assunto,
          corpo: n.mensagem,
          refTipo: n.referenciaTipo,
          refId: n.referenciaId,
        ));
      }
    }

    var totalDisparos = 0;

    // Avisos de agendamento de manutenção (tópico aquisio-default) são disparados imediatamente
    for (final aviso in avisosManutencao) {
      await exibirNotificacaoNoCelular(
        id: aviso.id,
        titulo: aviso.titulo,
        mensagem: aviso.corpo,
        tipo: 'manutencao',
        horario: instante,
        topico: topicoPadrao,
      );
      totalDisparos++;
    }

    if (mensagensPendentes.isEmpty) return totalDisparos;
    if (!_notificacoesAtivas || // Respeita o interruptor geral ou a frequência "Desativada".
        _frequenciaStatus == FrequenciaNotificacaoStatus.desativada) {
      return totalDisparos;
    }

    if (!_podeDispararStatus(instante)) { // Aguarda o intervalo configurado (1h, 12h ou 24h).
      return totalDisparos;
    }

    _ultimoDisparoStatus = instante;

    if (mensagensPendentes.length == 1) { // Quando há só 1 atualização, dispara com título, corpo e atalho direto.
      final unica = mensagensPendentes.first;
      await exibirNotificacaoNoCelular(
        id: unica.id,
        titulo: unica.titulo,
        mensagem: unica.corpo,
        tipo: 'status',
        horario: instante,
        topico: _topicoUsuario ?? topicoPadrao,
        referenciaTipo: unica.refTipo,
        referenciaId: unica.refId,
      );
      return totalDisparos + 1;
    }

    // Se a frequência for agrupada (1h, 2x/dia, 1x/dia) e houver várias mudanças,
    // consolida ou envia cada uma se for imediata.
    if (_frequenciaStatus == FrequenciaNotificacaoStatus.imediata) { // Dispara alertas individuais em sequência.
      for (final msg in mensagensPendentes) {
        await exibirNotificacaoNoCelular(
          id: msg.id,
          titulo: msg.titulo,
          mensagem: msg.corpo,
          tipo: 'status',
          horario: instante,
          topico: _topicoUsuario ?? topicoPadrao,
          referenciaTipo: msg.refTipo,
          referenciaId: msg.refId,
        );
      }
      return totalDisparos + mensagensPendentes.length;
    } else { // Consolida múltiplas mudanças em um único aviso (ID 19999) para reduzir ruído.
      await exibirNotificacaoNoCelular(
        id: 19999,
        titulo:
            '${mensagensPendentes.length} atualizações de status no AQUISIO',
        mensagem: mensagensPendentes.map((m) => m.titulo).join(' • '),
        tipo: 'status',
        horario: instante,
        topico: _topicoUsuario ?? topicoPadrao,
      );
      return totalDisparos + 1;
    }
  }

  /// Verifica e dispara na barra do celular o resumo periódico para o Gerente
  /// (1 ou 2 vezes por dia, ou conforme configurado) informando quantas
  /// Solicitações e/ou Ordens de Compra aguardam autorização.
  Future<bool> verificarResumoAutorizacoesGerente({
    required Sessao sessao,
    required List<Solicitacao> solicitacoes,
    required List<OrdemCompra> ordensCompra,
    bool forcarEnvioImediato = false,
    DateTime? agora,
  }) async {
    final podeSol = sessao.podeAutorizarSolicitacoes;
    final podeOc = sessao.podeAutorizarOrdensCompra;
    if (!podeSol && !podeOc) return false;

    if (!forcarEnvioImediato &&
        (!_notificacoesAtivas ||
            _frequenciaResumoGerente == FrequenciaResumoGerente.desativada)) {
      return false;
    }

    final instante = agora ?? DateTime.now();
    if (!forcarEnvioImediato && !_podeDispararResumoGerente(instante)) {
      return false;
    }

    final qtdSolPendentes = podeSol // Conta apenas solicitações sincronizadas aguardando aprovação.
        ? solicitacoes
              .where((s) => s.status == 'aberto' && !s.pendenteSincronizacao)
              .length
        : 0;
    final qtdOcPendentes = podeOc // Conta ordens de compra abertas aptas para aprovação.
        ? ordensCompra.where((o) => o.podeAutorizar).length
        : 0;

    if (qtdSolPendentes == 0 && qtdOcPendentes == 0 && !forcarEnvioImediato) { // Evita resumo vazio quando automático.
      return false;
    }

    var enviouAlguma = false;

    if (podeSol && // ID fixo 40501 para o resumo periódico de Solicitações.
        (qtdSolPendentes > 0 ||
            (forcarEnvioImediato && (!podeOc || qtdOcPendentes == 0)))) {
      await exibirNotificacaoNoCelular(
        id: 40501,
        titulo: 'Solicitações em aberto no departamento',
        mensagem:
            '$qtdSolPendentes solicitação(ões) em aberto aguardam sua autorização.',
        tipo: 'resumo_solicitacoes',
        horario: instante,
        topico: _topicoUsuario ?? topicoPadrao,
      );
      enviouAlguma = true;
    }

    if (podeOc && (qtdOcPendentes > 0 || (forcarEnvioImediato && !podeSol))) { // ID fixo 40502 para o resumo de Ordens de Compra.
      await exibirNotificacaoNoCelular(
        id: 40502,
        titulo: 'Ordens de compra em aberto',
        mensagem:
            '$qtdOcPendentes ordem(ns) de compra em aberto aguardam sua autorização.',
        tipo: 'resumo_ordens',
        horario: instante,
        topico: _topicoUsuario ?? topicoPadrao,
      );
      enviouAlguma = true;
    }

    if (enviouAlguma) {
      _ultimoDisparoResumoGerente = instante;
    }
    return enviouAlguma;
  }

  /// Dispara uma notificação diretamente na barra de status do celular via MethodChannel e NotificationManager do Android.
  Future<void> exibirNotificacaoNoCelular({
    required int id,
    required String titulo,
    required String mensagem,
    String tipo = 'status',
    DateTime? horario,
    String topico = topicoPadrao,
    String? referenciaTipo,
    int? referenciaId,
  }) async {
    final registro = DisparoNotificacaoSistema(
      id: id,
      titulo: titulo,
      mensagem: mensagem,
      tipo: tipo,
      horario: horario ?? DateTime.now(),
      topico: topico,
    );
    _adicionarAoHistorico(registro);

    if (Platform.environment.containsKey('FLUTTER_TEST')) { // Mantém histórico em memória sem chamar canal Android nos testes.
      return;
    }

    try {
      await _canal.invokeMethod<bool>('exibirNotificacao', <String, dynamic>{ // Solicita ao código nativo Android (MainActivity.kt) a exibição da notificação.
        'id': id,
        'titulo': titulo,
        'mensagem': mensagem,
        'tipo': tipo,
        'topico': topico,
        'referenciaTipo': referenciaTipo,
        'referenciaId': referenciaId,
      });
    } catch (_) {}
  }

  /// Insere o disparo no topo da lista mantendo no máximo os 30 últimos registros.
  void _adicionarAoHistorico(DisparoNotificacaoSistema registro) {
    _historicoDisparos.insert(0, registro);
    if (_historicoDisparos.length > 30) {
      _historicoDisparos.removeLast();
    }
  }

  /// Verifica se o intervalo mínimo configurado para avisos de status já foi atingido.
  bool _podeDispararStatus(DateTime agora) {
    if (_frequenciaStatus == FrequenciaNotificacaoStatus.imediata) return true;
    if (_ultimoDisparoStatus == null) return true;
    return agora.difference(_ultimoDisparoStatus!) >=
        _frequenciaStatus.intervaloMinimo;
  }

  /// Verifica se o intervalo mínimo configurado para o resumo do gerente já foi atingido.
  bool _podeDispararResumoGerente(DateTime agora) {
    if (_ultimoDisparoResumoGerente == null) return true;
    return agora.difference(_ultimoDisparoResumoGerente!) >=
        _frequenciaResumoGerente.intervaloMinimo;
  }

  /// Converte o código técnico de status (snake_case) em rótulo legível para notificações.
  static String _rotuloStatus(String status) {
    return switch (status.toLowerCase()) {
      'aberto' => 'Aberta',
      'autorizado' => 'Autorizada',
      'em_cotacao' => 'Em cotação',
      'em_ordem' => 'Em ordem',
      'enviado' => 'Enviada',
      'parcial' || 'parcialmente_atendido' => 'Parcial',
      'atendido' || 'concluido' => 'Concluída',
      'cancelado' => 'Cancelada',
      _ => status,
    };
  }

  /// Lê do disco as preferências salvas de notificações e frequências do usuário.
  Future<void> carregarPreferencias() async {
    if (Platform.environment.containsKey('FLUTTER_TEST')) return;
    try {
      final arq = _arquivoPreferencias();
      if (!await arq.exists()) return;
      final dados = jsonDecode(await arq.readAsString());
      if (dados is Map<String, dynamic>) { // Aplica valores salvos mantendo os padrões caso alguma chave falte.
        if (dados['notificacoes_ativas'] is bool) {
          _notificacoesAtivas = dados['notificacoes_ativas'] as bool;
        }
        _frequenciaStatus = FrequenciaNotificacaoStatus.fromCodigo(
          dados['frequencia_status']?.toString(),
        );
        _frequenciaResumoGerente = FrequenciaResumoGerente.fromCodigo(
          dados['frequencia_resumo_gerente']?.toString(),
        );
      }
    } catch (_) {}
  }

  /// Grava as preferências de notificação em JSON no diretório temporário do sistema.
  Future<void> _salvarPreferencias() async {
    if (Platform.environment.containsKey('FLUTTER_TEST')) return;
    try {
      final arq = _arquivoPreferencias();
      await arq.writeAsString(
        jsonEncode({
          'notificacoes_ativas': _notificacoesAtivas,
          'frequencia_status': _frequenciaStatus.codigo,
          'frequencia_resumo_gerente': _frequenciaResumoGerente.codigo,
          'topico_padrao': topicoPadrao, // Registra explicitamente o tópico global padrão no JSON.
        }),
        flush: true,
      );
    } catch (_) {}
  }

  /// Retorna o caminho do arquivo JSON de preferências em armazenamento temporário.
  File _arquivoPreferencias() {
    return File(
      '${Directory.systemTemp.path}${Platform.pathSeparator}aquisio_mobile_notif_prefs.json',
    );
  }

  /// Limpa o estado em memória para isolar testes automatizados.
  void resetarParaTestes() {
    pushServidorAtivo = false;
    _notificacoesAtivas = true;
    _frequenciaStatus = FrequenciaNotificacaoStatus.imediata;
    _frequenciaResumoGerente = FrequenciaResumoGerente.duasVezesAoDia;
    _ultimoDisparoStatus = null;
    _ultimoDisparoResumoGerente = null;
    _topicoFcm = topicoPadrao;
    _topicoEmpresa = null;
    _topicoUsuario = null;
    _topicosInscritos
      ..clear()
      ..add(topicoPadrao);
    _ultimoStatusSolicitacao.clear();
    _ultimoStatusOrdem.clear();
    _idsNotificacoesApiExibidas.clear();
    _historicoDisparos.clear();
    aoReceberNotificacaoPush = null;
    aoTocarNotificacaoSistema = null;
  }
}
