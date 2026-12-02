import '../data/auth_api_client.dart';
import '../data/dao/fila_sincronizacao_dao.dart';
import '../model/fila_sincronizacao.dart';
import '../model/solicitacao.dart';
import 'solicitacao_repository.dart';

/// Repositório da tabela `fila_sincronizacao` (enfileiramento e envio das operações feitas offline).
class FilaSincronizacaoRepository {
  final FilaSincronizacaoDAO _dao = FilaSincronizacaoDAO();

  /// Lista todas as operações pendentes na ordem em que foram feitas (da mais antiga para a mais nova).
  Future<List<FilaSincronizacao>> listar() => _dao.listarPendentesFIFO();

  /// Obtém a próxima operação pendente da fila.
  Future<FilaSincronizacao?> obterProxima() => _dao.obterProxima();

  /// Conta quantas operações aguardam sincronização.
  Future<int> contarPendentes() => _dao.contarPendentes();

  /// Adiciona uma operação offline ao final da fila de envio.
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

  /// Processa, na ordem em que foram feitas (da mais antiga para a mais nova), todas as operações pendentes.
  Future<int> sincronizarPendentes({
    required AuthApiClient api,
    required SolicitacaoRepository solicitacaoRepository,
  }) async {
    final pendentes = await listar(); // Lê operações na ordem em que foram feitas (da mais antiga para a mais nova)
    var enviados = 0;

    for (final item in pendentes) {
      try {
        await _enviarItem(
          api: api,
          solicitacaoRepository: solicitacaoRepository,
          item: item,
        );
        if (item.id != null) {
          await remover(item.id!); // Remove da fila somente após confirmação de sucesso do servidor
        }
        enviados++;
      } on AuthApiException catch (e) {
        if (item.id != null) {
          await registrarFalha(item.id!, e.message);
        }
        // Interrompe na primeira falha de rede para manter a ordem das operações.
        if (e.semConexao) break;
        // Erro de validação do servidor: marca o registro local para revisão do usuário.
        if (item.entidade == 'solicitacao') {
          await solicitacaoRepository.marcarErroSincronizacao(item.registroId);
        }
      }
    }
    return enviados;
  }

  /// Envia uma operação individual da fila (`criar`, `atualizar`, `cancelar` ou leitura de notificação).
  // Traduz cada item da fila para a rota correspondente da API e atualiza o resultado no SQLite.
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
        // Envia rascunho criado offline e atualiza o registro local com `id_servidor` e `numero`.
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
        // Atualização ou cancelamento remoto depende do `id_servidor` obtido na criação anterior.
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
      // Reenvia confirmações de leitura feitas enquanto o aparelho estava sem internet.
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
