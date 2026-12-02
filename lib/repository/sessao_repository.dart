import '../data/dao/sessao_dao.dart';
import '../model/sessao.dart';

/// Repositório da tabela `sessao` (gerencia a sessão ativa no SQLite).
class SessaoRepository {
  final SessaoDAO _dao = SessaoDAO();

  /// Obtém a sessão ativa salva localmente no aparelho.
  Future<Sessao?> obterAtiva() => _dao.obterSessaoAtiva();

  /// Salva ou substitui o registro único da sessão logada.
  Future<void> salvar(Sessao sessao) => _dao.salvarSessao(sessao);

  /// Atualiza o estabelecimento ativo do usuário.
  Future<void> atualizarEstabelecimento({
    required int usuarioId,
    required int estabelecimentoId,
    required String estabelecimentoNome,
  }) {
    return _dao.atualizarEstabelecimento(
      usuarioId: usuarioId,
      estabelecimentoId: estabelecimentoId,
      estabelecimentoNome: estabelecimentoNome,
    );
  }

  /// Registra o horário da última sincronização bem-sucedida.
  Future<void> registrarSincronizacao(int usuarioId, [DateTime? dataHora]) {
    return _dao.atualizarUltimaSincronizacao(
      usuarioId,
      dataHora ?? DateTime.now(),
    );
  }

  /// Apaga a sessão ativa ao sair da conta.
  Future<void> limpar() => _dao.limparSessao();
}
