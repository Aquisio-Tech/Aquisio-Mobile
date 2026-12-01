import 'package:sqflite/sqflite.dart';

import '../../model/fila_sincronizacao.dart';
import '../app_database.dart';

/// DAO da tabela `fila_sincronizacao` (fila FIFO de operações realizadas sem internet).
class FilaSincronizacaoDAO {
  /// Conexão única aberta com o banco SQLite local.
  Future<Database> get _db async => await AppDatabase.instance.database;

  /// Enfileira uma nova operação offline (`criar`, `atualizar`, `cancelar`, `marcar_lida`).
  Future<int> enfileirar(FilaSincronizacao item) async {
    final db = await _db;
    final mapa = Map<String, dynamic>.from(item.toMap())..remove('id');
    return db.insert('fila_sincronizacao', mapa);
  }

  /// Lista todas as operações pendentes na ordem exata em que foram criadas (FIFO).
  Future<List<FilaSincronizacao>> listarPendentesFIFO() async {
    final db = await _db;
    // Ordena por criado_em e desempata por id para garantir estrita ordem FIFO.
    final linhas = await db.query(
      'fila_sincronizacao',
      orderBy: 'criado_em ASC, id ASC',
    );
    return linhas.map(FilaSincronizacao.fromMap).toList();
  }

  /// Obtém a próxima operação da fila a ser enviada ao servidor.
  Future<FilaSincronizacao?> obterProxima() async {
    final db = await _db;
    final linhas = await db.query(
      'fila_sincronizacao',
      orderBy: 'criado_em ASC, id ASC',
      limit: 1,
    );
    if (linhas.isEmpty) return null;
    return FilaSincronizacao.fromMap(linhas.first);
  }

  /// Conta quantas operações aguardam envio (usado antes do logout e no indicador de sync).
  Future<int> contarPendentes() async {
    final db = await _db;
    final resultado = await db.rawQuery(
      'SELECT COUNT(*) AS total FROM fila_sincronizacao',
    );
    return Sqflite.firstIntValue(resultado) ?? 0;
  }

  /// Registra falha de envio incrementando `tentativas` e gravando `ultimo_erro`.
  Future<int> registrarFalha(int id, String erro) async {
    final db = await _db;
    // Usa rawUpdate porque db.update não suporta incremento atômico (tentativas + 1).
    return db.rawUpdate(
      '''
      UPDATE fila_sincronizacao
      SET tentativas = tentativas + 1,
          ultimo_erro = ?
      WHERE id = ?
      ''',
      [erro, id],
    );
  }

  /// Remove uma operação da fila assim que confirmada pelo servidor.
  Future<int> remover(int id) async {
    final db = await _db;
    return db.delete('fila_sincronizacao', where: 'id = ?', whereArgs: [id]);
  }

  /// Cancela operações pendentes de um registro específico (ex.: rascunho cancelado offline).
  Future<int> removerPorEntidadeERegistro(
    String entidade,
    int registroId,
  ) async {
    final db = await _db;
    return db.delete(
      'fila_sincronizacao',
      where: 'entidade = ? AND registro_id = ?',
      whereArgs: [entidade, registroId],
    );
  }

  /// Limpa toda a fila de sincronização no logout.
  Future<int> limpar() async {
    final db = await _db;
    return db.delete('fila_sincronizacao');
  }
}
