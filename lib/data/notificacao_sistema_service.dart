import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

import '../model/notificacao.dart';
import '../model/ordem_compra.dart';
import '../model/sessao.dart';
import '../model/solicitacao.dart';

/// Frequência de notificações no celular para mudanças de status
/// de Solicitações e Ordens de Compra (usuários e compradores/gestores).
enum FrequenciaNotificacaoStatus {
  imediata('imediata', 'Imediata (a cada atualização)', Duration.zero),
  aCadaHora('a_cada_hora', 'A cada 1 hora', Duration(hours: 1)),
  duasVezesAoDia('duas_vezes_dia', '2 vezes ao dia (a cada 12h)', Duration(hours: 12)),
  umaVezAoDia('uma_vez_dia', '1 vez ao dia (a cada 24h)', Duration(hours: 24)),
  desativada('desativada', 'Desativada', Duration(days: 36500));

  const FrequenciaNotificacaoStatus(this.codigo, this.rotulo, this.intervaloMinimo);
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
  duasVezesAoDia('duas_vezes_dia', '2 vezes ao dia (Manhã e Tarde)', Duration(hours: 12)),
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
  final String tipo; // 'status' ou 'resumo_gerente'
  final DateTime horario;

  const DisparoNotificacaoSistema({
    required this.id,
    required this.titulo,
    required this.mensagem,
    required this.tipo,
    required this.horario,
  });
}

/// Serviço que integra o canal de notificações push (Firebase Cloud Messaging /
/// NotificationManager nativo do Android) com controle de frequência personalizável.
class NotificacaoSistemaService {
  NotificacaoSistemaService._();

  static final NotificacaoSistemaService instance = NotificacaoSistemaService._();

  static const MethodChannel _canal = MethodChannel('aquisio/notificacoes_sistema');

  FrequenciaNotificacaoStatus _frequenciaStatus =
      FrequenciaNotificacaoStatus.imediata;
  FrequenciaResumoGerente _frequenciaResumoGerente =
      FrequenciaResumoGerente.duasVezesAoDia;

  DateTime? _ultimoDisparoStatus;
  DateTime? _ultimoDisparoResumoGerente;
  String? _tokenFcm;
  String? _topicoFcm;

  final Map<int, String> _ultimoStatusSolicitacao = <int, String>{};
  final Map<int, String> _ultimoStatusOrdem = <int, String>{};
  final Set<int> _idsNotificacoesApiExibidas = <int>{};
  final List<DisparoNotificacaoSistema> _historicoDisparos =
      <DisparoNotificacaoSistema>[];

  FrequenciaNotificacaoStatus get frequenciaStatus => _frequenciaStatus;
  FrequenciaResumoGerente get frequenciaResumoGerente => _frequenciaResumoGerente;
  String? get tokenFcm => _tokenFcm;
  String? get topicoFcm => _topicoFcm;
  List<DisparoNotificacaoSistema> get historicoDisparos =>
      List.unmodifiable(_historicoDisparos);

  /// Inicializa a assinatura do tópico Firebase FCM do usuário e carrega suas preferências.
  Future<void> inicializarParaSessao(Sessao sessao) async {
    await carregarPreferencias();
    final topico = sessao.podeAutorizarOrdensCompra
        ? 'aquisio_fcm_gerente_compras_${sessao.empresaId ?? 1}'
        : sessao.podeAutorizarSolicitacoes
        ? 'aquisio_fcm_gerente_depto_${sessao.departamentoId ?? 1}'
        : 'aquisio_fcm_usuario_${sessao.usuarioId}';

    _topicoFcm = topico;
    _tokenFcm ??= 'fcm_aquisio_user_${sessao.usuarioId}';

    if (Platform.environment.containsKey('FLUTTER_TEST')) {
      return;
    }

    try {
      final resp = await _canal.invokeMapMethod<String, dynamic>(
        'inicializarFirebase',
        <String, dynamic>{
          'usuarioId': sessao.usuarioId,
          'topico': topico,
        },
      );
      if (resp != null && resp['tokenFcm'] != null) {
        _tokenFcm = resp['tokenFcm'].toString();
      }
    } catch (_) {}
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
  void registrarEstadoBase({
    required List<Solicitacao> solicitacoes,
    required List<OrdemCompra> ordensCompra,
    required List<Notificacao> notificacoes,
  }) {
    for (final s in solicitacoes) {
      final chave = s.idServidor ?? s.numero ?? s.idLocal;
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

  /// Detecta mudanças de status em Solicitações e Ordens de Compra (ou novas notificações da API)
  /// e dispara a notificação na barra do celular respeitando a frequência configurada pelo usuário.
  Future<int> processarAtualizacoesDeStatus({
    required List<Solicitacao> solicitacoes,
    required List<OrdemCompra> ordensCompra,
    required List<Notificacao> notificacoes,
    DateTime? agora,
  }) async {
    final instante = agora ?? DateTime.now();
    final mensagensPendentes = <({int id, String titulo, String corpo})>[];

    // 1. Mudanças diretas de status em Solicitações
    for (final s in solicitacoes) {
      final chave = s.idServidor ?? s.numero ?? s.idLocal;
      if (chave == null) continue;
      final novoStatus = s.status.toLowerCase();
      final statusAnterior = _ultimoStatusSolicitacao[chave];
      _ultimoStatusSolicitacao[chave] = novoStatus;

      if (statusAnterior != null && statusAnterior != novoStatus) {
        mensagensPendentes.add((
          id: 10000 + chave,
          titulo: 'Solicitação SOL #${s.numero ?? chave} atualizada',
          corpo:
              'Status alterado de ${_rotuloStatus(statusAnterior)} para ${_rotuloStatus(novoStatus)}.',
        ));
      }
    }

    // 2. Mudanças diretas de status em Ordens de Compra
    for (final oc in ordensCompra) {
      final novoStatus = oc.status.toLowerCase();
      final statusAnterior = _ultimoStatusOrdem[oc.id];
      _ultimoStatusOrdem[oc.id] = novoStatus;

      if (statusAnterior != null && statusAnterior != novoStatus) {
        mensagensPendentes.add((
          id: 20000 + oc.id,
          titulo: 'Ordem de Compra OC #${oc.numero} atualizada',
          corpo:
              'Status alterado de ${_rotuloStatus(statusAnterior)} para ${_rotuloStatus(novoStatus)}.',
        ));
      }
    }

    // 3. Novas notificações não lidas vindas da API sobre Solicitação ou Ordem de Compra
    final tinhaBaseNotif = _idsNotificacoesApiExibidas.isNotEmpty;
    for (final n in notificacoes) {
      final jaVista = _idsNotificacoesApiExibidas.contains(n.id);
      _idsNotificacoesApiExibidas.add(n.id);
      if (tinhaBaseNotif && !jaVista && !n.lida) {
        mensagensPendentes.add((
          id: 30000 + n.id,
          titulo: n.assunto,
          corpo: n.mensagem,
        ));
      }
    }

    if (mensagensPendentes.isEmpty) return 0;
    if (_frequenciaStatus == FrequenciaNotificacaoStatus.desativada) return 0;

    if (!_podeDispararStatus(instante)) {
      return 0;
    }

    _ultimoDisparoStatus = instante;

    if (mensagensPendentes.length == 1) {
      final unica = mensagensPendentes.first;
      await exibirNotificacaoNoCelular(
        id: unica.id,
        titulo: unica.titulo,
        mensagem: unica.corpo,
        tipo: 'status',
        horario: instante,
      );
      return 1;
    }

    // Se a frequência for agrupada (1h, 2x/dia, 1x/dia) e houver várias mudanças,
    // consolida ou envia cada uma se for imediata.
    if (_frequenciaStatus == FrequenciaNotificacaoStatus.imediata) {
      for (final msg in mensagensPendentes) {
        await exibirNotificacaoNoCelular(
          id: msg.id,
          titulo: msg.titulo,
          mensagem: msg.corpo,
          tipo: 'status',
          horario: instante,
        );
      }
      return mensagensPendentes.length;
    } else {
      await exibirNotificacaoNoCelular(
        id: 19999,
        titulo: '${mensagensPendentes.length} atualizações de status no AQUISIO',
        mensagem: mensagensPendentes.map((m) => m.titulo).join(' • '),
        tipo: 'status',
        horario: instante,
      );
      return 1;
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
        _frequenciaResumoGerente == FrequenciaResumoGerente.desativada) {
      return false;
    }

    final instante = agora ?? DateTime.now();
    if (!forcarEnvioImediato && !_podeDispararResumoGerente(instante)) {
      return false;
    }

    final qtdSolPendentes = podeSol
        ? solicitacoes
              .where((s) => s.status == 'aberto' && !s.pendenteSincronizacao)
              .length
        : 0;
    final qtdOcPendentes = podeOc
        ? ordensCompra.where((o) => o.podeAutorizar).length
        : 0;

    if (qtdSolPendentes == 0 && qtdOcPendentes == 0 && !forcarEnvioImediato) {
      return false;
    }

    final String mensagemResumo;
    if (podeSol && podeOc) {
      mensagemResumo =
          '$qtdSolPendentes solicitação(ões) e $qtdOcPendentes ordem(ns) de compra aguardam sua autorização.';
    } else if (podeSol) {
      mensagemResumo =
          '$qtdSolPendentes solicitação(ões) do departamento aguardam sua autorização.';
    } else {
      mensagemResumo =
          '$qtdOcPendentes ordem(ns) de compra aguardam sua autorização.';
    }

    _ultimoDisparoResumoGerente = instante;
    await exibirNotificacaoNoCelular(
      id: 40500,
      titulo: 'Resumo de Autorizações Pendentes',
      mensagem: mensagemResumo,
      tipo: 'resumo_gerente',
      horario: instante,
    );
    return true;
  }

  /// Dispara uma notificação diretamente na barra de status do celular via Firebase/Android NotificationManager.
  Future<void> exibirNotificacaoNoCelular({
    required int id,
    required String titulo,
    required String mensagem,
    String tipo = 'status',
    DateTime? horario,
  }) async {
    final registro = DisparoNotificacaoSistema(
      id: id,
      titulo: titulo,
      mensagem: mensagem,
      tipo: tipo,
      horario: horario ?? DateTime.now(),
    );
    _historicoDisparos.insert(0, registro);
    if (_historicoDisparos.length > 30) {
      _historicoDisparos.removeLast();
    }

    if (Platform.environment.containsKey('FLUTTER_TEST')) {
      return;
    }

    try {
      await _canal.invokeMethod<bool>('exibirNotificacao', <String, dynamic>{
        'id': id,
        'titulo': titulo,
        'mensagem': mensagem,
      });
    } catch (_) {}
  }

  bool _podeDispararStatus(DateTime agora) {
    if (_frequenciaStatus == FrequenciaNotificacaoStatus.imediata) return true;
    if (_ultimoDisparoStatus == null) return true;
    return agora.difference(_ultimoDisparoStatus!) >=
        _frequenciaStatus.intervaloMinimo;
  }

  bool _podeDispararResumoGerente(DateTime agora) {
    if (_ultimoDisparoResumoGerente == null) return true;
    return agora.difference(_ultimoDisparoResumoGerente!) >=
        _frequenciaResumoGerente.intervaloMinimo;
  }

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

  Future<void> carregarPreferencias() async {
    if (Platform.environment.containsKey('FLUTTER_TEST')) return;
    try {
      final arq = _arquivoPreferencias();
      if (!await arq.exists()) return;
      final dados = jsonDecode(await arq.readAsString());
      if (dados is Map<String, dynamic>) {
        _frequenciaStatus = FrequenciaNotificacaoStatus.fromCodigo(
          dados['frequencia_status']?.toString(),
        );
        _frequenciaResumoGerente = FrequenciaResumoGerente.fromCodigo(
          dados['frequencia_resumo_gerente']?.toString(),
        );
      }
    } catch (_) {}
  }

  Future<void> _salvarPreferencias() async {
    if (Platform.environment.containsKey('FLUTTER_TEST')) return;
    try {
      final arq = _arquivoPreferencias();
      await arq.writeAsString(
        jsonEncode({
          'frequencia_status': _frequenciaStatus.codigo,
          'frequencia_resumo_gerente': _frequenciaResumoGerente.codigo,
        }),
        flush: true,
      );
    } catch (_) {}
  }

  File _arquivoPreferencias() {
    return File(
      '${Directory.systemTemp.path}${Platform.pathSeparator}aquisio_mobile_notif_prefs.json',
    );
  }

  /// Limpa o estado em memória para testes automatizados.
  void resetarParaTestes() {
    _frequenciaStatus = FrequenciaNotificacaoStatus.imediata;
    _frequenciaResumoGerente = FrequenciaResumoGerente.duasVezesAoDia;
    _ultimoDisparoStatus = null;
    _ultimoDisparoResumoGerente = null;
    _ultimoStatusSolicitacao.clear();
    _ultimoStatusOrdem.clear();
    _idsNotificacoesApiExibidas.clear();
    _historicoDisparos.clear();
  }
}
