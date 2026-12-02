import 'package:sqflite/sqflite.dart';

import '../../model/sessao.dart';
import '../app_database.dart';

/// Acesso ao banco local da tabela `sessao` (mantém o registro único do usuário autenticado).
class SessaoDAO {
  /// Conexão única aberta com o banco SQLite local.
  Future<Database> get _db async => await AppDatabase.instance.database;

  /// Salva ou substitui os dados da sessão ativa no aparelho.
  // Apaga a sessão anterior na mesma transação para garantir apenas uma sessão por aparelho.
  Future<void> salvarSessao(Sessao sessao) async {
    final db = await _db;
    await db.transaction((txn) async {
      await txn.delete('sessao');
      await txn.insert(
        'sessao',
        sessao.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    });
  }

  /// Retorna a sessão ativa salva no aparelho (permite reabrir o app sem internet).
  // Lê o único registro da tabela `sessao` (`limit: 1`).
  Future<Sessao?> obterSessaoAtiva() async {
    final db = await _db;
    final linhas = await db.query('sessao', limit: 1);
    if (linhas.isEmpty) return null;
    return Sessao.fromMap(linhas.first);
  }

  /// Atualiza o estabelecimento ativo quando o usuário troca de unidade (matriz/filial).
  // Mantém a unidade selecionada atualizada no banco local.
  Future<int> atualizarEstabelecimento({
    required int usuarioId,
    required int estabelecimentoId,
    required String estabelecimentoNome,
  }) async {
    final db = await _db;
    return db.update(
      'sessao',
      {
        'estabelecimento_id': estabelecimentoId,
        'estabelecimento_nome': estabelecimentoNome,
      },
      where: 'usuario_id = ?',
      whereArgs: [usuarioId],
    );
  }

  /// Atualiza o horário da última sincronização exibido na faixa de modo offline.
  // Grava data e hora para informar ao usuário quando o cache local foi atualizado pela última vez.
  Future<int> atualizarUltimaSincronizacao(
    int usuarioId,
    DateTime dataHora,
  ) async {
    final db = await _db;
    return db.update(
      'sessao',
      {'ultima_sincronizacao': dataHora.toIso8601String()},
      where: 'usuario_id = ?',
      whereArgs: [usuarioId],
    );
  }

  /// Remove a sessão ao sair do aplicativo (logout).
  // Apaga os dados do usuário autenticado no banco local ao encerrar a sessão.
  Future<int> limparSessao() async {
    final db = await _db;
    return db.delete('sessao');
  }
}
