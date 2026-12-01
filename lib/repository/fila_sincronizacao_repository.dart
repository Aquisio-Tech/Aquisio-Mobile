import '../data/auth_api_client.dart';
import '../data/dao/fila_sincronizacao_dao.dart';
import '../model/fila_sincronizacao.dart';
import '../model/solicitacao.dart';
import 'solicitacao_repository.dart';

/// Repository da tabela `fila_sincronizacao` (enfileiramento e envio FIFO das operações offline).
class FilaSincronizacaoRepository {
  final FilaSincronizacaoDAO _dao = FilaSincronizacaoDAO();

  /// Lista todas as operações pendentes em estrita ordem FIFO (`criado_em ASC`).
  Future<List<FilaSincronizacao>> listar() => _dao.listarPendentesFIFO();

  /// Obtém a próxima operação pendente da fila.
  Future<FilaSincronizacao?> obterProxima() => _dao.obterProxima();

  /// Conta quantas operações aguardam sincronização.
  Future<int> contarPendentes() => _dao.contarPendentes();

  /// Adiciona uma operação offline ao final da fila FIFO.
  Future<FilaSincronizacao> enfileirar(FilaSincronizacao item) async {
    final id = await _dao.enfileirar(item);
    return FilaSincronizacao(
      id: id,
      operacao: item.operacao,
      entidade: item.entidade,
      registroId: item.registroId,
      dados: item.dados,
      tentativas: item.tentativas,
      ultimoErro: item.ultimoErro,
      criadoEm: item.criadoEm,
    );
  }

  /// Registra falha de envio incrementando `tentativas` e gravando `ultimo_erro`.
  Future<void> registrarFalha(int id, String erro) =>
      _dao.registrarFalha(id, erro);

  /// Remove uma operação da fila após confirmação do servidor.
  Future<void> remover(int id) => _dao.remover(id);

  /// Remove operações pendentes de um registro específico (ex.: rascunho cancelado antes do envio).
  Future<void> removerPorEntidadeERegistro(
    String entidade,
    int registroId,
  ) => _dao.removerPorEntidadeERegistro(entidade, registroId);

  /// Processa em ordem FIFO todas as operações pendentes na fila.
  Future<int> sincronizarPendentes({
    required AuthApiClient api,
    required SolicitacaoRepository solicitacaoRepository,
  }) async {
    final pendentes = await listar();
    var enviados = 0;

    for (final item in pendentes) {
      try {
        await _enviarItem(
          api: api,
          solicitacaoRepository: solicitacaoRepository,
          item: item,
        );
        if (item.id != null) {
          await remover(item.id!);
        }
        enviados++;
      } on AuthApiException catch (e) {
        if (item.id != null) {
          await registrarFalha(item.id!, e.message);
        }
        // Interrompe na primeira falha de rede para preservar a ordem FIFO das operações.
        if (e.semConexao) break;
        // Erro de regra/validação do servidor: marca o registro local para revisão do usuário.
        if (item.entidade == 'solicitacao') {
          await solicitacaoRepository.marcarErroSincronizacao(item.registroId);
        }
      }
    }
    return enviados;
  }

  /// Despacha uma operação individual da fila FIFO (`criar`, `atualizar`, `cancelar` ou leitura de notificação).
  Future<void> _enviarItem({
    required AuthApiClient api,
    required SolicitacaoRepository solicitacaoRepository,
    required FilaSincronizacao item,
  }) async {
    if (item.entidade == 'solicitacao') {
      final local = await solicitacaoRepository.buscarPorIdLocal(
        item.registroId,
      );
      if (item.operacao == 'criar') {
        final json = await api.post('/solicitacoes', body: item.dados);
        final data = SolicitacaoRepository.extrairMapaSolicitacao(json);
        if (data != null || local != null) {
          final confirmada = SolicitacaoRepository.mesclarSolicitacaoConfirmada(
            confirmada: data != null ? Solicitacao.fromMap(data) : local!,
            rascunho: local,
          );
          await solicitacaoRepository.salvar(confirmada);
        }
        return;
      }

      if (item.operacao == 'atualizar' || item.operacao == 'cancelar') {
        final idSrv = local?.idServidor;
        if (idSrv == null) {
          throw const AuthApiException(
            message: 'A solicitação ainda não foi enviada ao servidor.',
          );
        }
        final json = await api.put('/solicitacoes/$idSrv', body: item.dados);
        final data = SolicitacaoRepository.extrairMapaSolicitacao(json);
        if (data != null || local != null) {
          final confirmada = SolicitacaoRepository.mesclarSolicitacaoConfirmada(
            confirmada: data != null ? Solicitacao.fromMap(data) : local!,
            rascunho: local,
            motivoCancelamento: item.operacao == 'cancelar'
                ? item.dados['motivo_cancelamento']?.toString()
                : null,
          );
          await solicitacaoRepository.salvar(confirmada);
        }
        return;
      }
    }

    if (item.entidade == 'notificacao') {
      if (item.operacao == 'marcar_lida') {
        await api.post('/notificacoes/${item.registroId}/lida');
      } else if (item.operacao == 'marcar_todas_lidas') {
        await api.post('/notificacoes/marcar-todas');
      }
    }
  }

  /// Limpa toda a fila de sincronização.
  Future<void> limpar() => _dao.limpar();
}
