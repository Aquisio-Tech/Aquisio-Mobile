import '../data/auth_api_client.dart';
import '../data/dao/notificacao_dao.dart';
import '../model/fila_sincronizacao.dart';
import '../model/notificacao.dart';
import 'fila_sincronizacao_repository.dart';

/// Repository da tabela `notificacao` (central de avisos, contador de não lidas e leitura offline).
class NotificacaoRepository {
  final NotificacaoDAO _dao = NotificacaoDAO();
  final FilaSincronizacaoRepository _filaRepository =
      FilaSincronizacaoRepository();

  /// Lista notificações salvas no SQLite (todas ou apenas não lidas).
  Future<List<Notificacao>> listar({bool apenasNaoLidas = false}) =>
      _dao.listar(apenasNaoLidas: apenasNaoLidas);

  /// Retorna a quantidade de notificações não lidas no SQLite.
  Future<int> contarNaoLidas() => _dao.contarNaoLidas();

  /// Busca uma notificação pelo `id`.
  Future<Notificacao?> buscarPorId(int id) => _dao.buscarPorId(id);

  /// Atualiza o cache local de notificações.
  Future<void> salvarLista(List<Notificacao> notificacoes) =>
      _dao.salvarCatalogo(notificacoes);

  /// Marca localmente uma notificação como lida.
  Future<void> marcarComoLida(int id, {DateTime? dataLeitura}) =>
      _dao.marcarComoLida(id, dataLeitura: dataLeitura);

  /// Marca localmente todas as notificações como lidas.
  Future<void> marcarTodasComoLidas({DateTime? dataLeitura}) =>
      _dao.marcarTodasComoLidas(dataLeitura: dataLeitura);

  /// Sincroniza notificações da API (`GET /api/notificacoes`) com fallback no SQLite.
  Future<List<Notificacao>> sincronizar({
    required AuthApiClient api,
    required bool usarBancoLocal,
    required bool modoTesteOffline,
  }) async {
    if (modoTesteOffline) return const [];

    try {
      final json = await api.get('/notificacoes');
      final rawList = json['data'];
      final notificacoes = <Notificacao>[];
      if (rawList is List) {
        // A API não envia a data real, então a data local de cada notificação
        // é preservada entre sincronizações e a ordem da API é mantida.
        final datasExistentes = <int, DateTime>{};
        if (usarBancoLocal) {
          try {
            for (final existente in await listar()) {
              datasExistentes[existente.id] = existente.data;
            }
          } catch (_) {}
        }
        final agora = DateTime.now();
        var posicao = 0;
        for (final item in rawList) {
          if (item is Map<String, dynamic>) {
            final recebida = Notificacao.fromMap(item);
            final temDataReal =
                item['data'] != null || item['criado_em'] != null;
            notificacoes.add(
              temDataReal
                  ? recebida
                  : Notificacao(
                      id: recebida.id,
                      assunto: recebida.assunto,
                      mensagem: recebida.mensagem,
                      categoria: recebida.categoria,
                      lida: recebida.lida,
                      data:
                          datasExistentes[recebida.id] ??
                          agora.subtract(Duration(seconds: posicao)),
                      dataLeitura: recebida.dataLeitura,
                      referenciaTipo: recebida.referenciaTipo,
                      referenciaId: recebida.referenciaId,
                      destinatarioId: recebida.destinatarioId,
                    ),
            );
            posicao++;
          }
        }
      }
      if (usarBancoLocal) {
        try {
          await salvarLista(notificacoes);
        } catch (_) {}
      }
      return notificacoes;
    } on AuthApiException catch (e) {
      if (e.semConexao && usarBancoLocal) {
        return listar();
      }
      rethrow;
    }
  }

  /// Marca uma notificação como lida na API ou enfileira a leitura offline na fila FIFO.
  Future<void> registrarLeitura({
    required AuthApiClient api,
    required bool usarBancoLocal,
    required bool modoTesteOffline,
    required int id,
  }) async {
    if (modoTesteOffline) return;

    // Atualiza primeiro no SQLite para refletir imediatamente no contador da tela mesmo offline.
    if (usarBancoLocal) {
      try {
        await marcarComoLida(id);
      } catch (_) {}
    }

    try {
      await api.post('/notificacoes/$id/lida');
    } on AuthApiException catch (e) {
      // Se estiver offline, enfileira a confirmação de leitura para envio posterior.
      if (e.semConexao && usarBancoLocal) {
        await _filaRepository.enfileirar(
          FilaSincronizacao(
            operacao: 'marcar_lida',
            entidade: 'notificacao',
            registroId: id,
            criadoEm: DateTime.now(),
          ),
        );
        return;
      }
      rethrow;
    }
  }

  /// Marca todas as notificações como lidas na API ou enfileira na fila FIFO.
  Future<void> registrarLeituraDeTodas({
    required AuthApiClient api,
    required bool usarBancoLocal,
    required bool modoTesteOffline,
  }) async {
    if (modoTesteOffline) return;

    // Marca todas no banco local antes de tentar a API para manter feedback instantâneo.
    if (usarBancoLocal) {
      try {
        await marcarTodasComoLidas();
      } catch (_) {}
    }

    try {
      await api.post('/notificacoes/marcar-todas');
    } on AuthApiException catch (e) {
      // Sem internet, agenda a marcação em lote na fila FIFO.
      if (e.semConexao && usarBancoLocal) {
        await _filaRepository.enfileirar(
          FilaSincronizacao(
            operacao: 'marcar_todas_lidas',
            entidade: 'notificacao',
            registroId: 0,
            criadoEm: DateTime.now(),
          ),
        );
        return;
      }
      rethrow;
    }
  }

  /// Limpa todas as notificações locais.
  Future<void> limpar() => _dao.limpar();
}
