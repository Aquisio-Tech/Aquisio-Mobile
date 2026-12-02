import 'package:sqflite/sqflite.dart';

import '../../model/fila_sincronizacao.dart';
import '../app_database.dart';

/// Acesso ao banco local da tabela `fila_sincronizacao` (fila de operações feitas sem internet).
class FilaSincronizacaoDAO {
  /// Conexão única aberta com o banco SQLite local.
  Future<Database> get _db async => await AppDatabase.instance.database;

  /// Enfileira uma nova operação offline (`criar`, `atualizar`, `cancelar`, `marcar_lida`).
  // Remove `id` antes de inserir para o banco gerar a sequência automática na ordem de chegada.
  Future<int> enfileirar(FilaSincronizacao item) async {
    final db = await _db;
    final mapa = Map<String, dynamic>.from(item.toMap())..remove('id');
    return db.insert('fila_sincronizacao', mapa);
  }

  /// Lista todas as operações pendentes na ordem em que foram feitas (da mais antiga para a mais nova).
  // Ordenar por `criado_em` e `id` garante que edições e cancelamentos nunca rodem antes da criação.
  Future<List<FilaSincronizacao>> listarPendentesFIFO() async {
    final db = await _db;
    // Desempata pelo id quando duas ações ocorrem no mesmo instante.
    final linhas = await db.query(
      'fila_sincronizacao',
      orderBy: 'criado_em ASC, id ASC',
    );
    return linhas.map(FilaSincronizacao.fromMap).toList();
  }

  /// Obtém a próxima operação da fila a ser enviada ao servidor.
  // Consulta o primeiro item da fila sem removê-lo até a API confirmar o recebimento.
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

  /// Conta quantas operações aguardam envio (usado antes de sair da conta e no indicador de pendências).
  // Alimenta o contador de pendências e o aviso de perda de dados no logout.
  Future<int> contarPendentes() async {
    final db = await _db;
    final resultado = await db.rawQuery(
      'SELECT COUNT(*) AS total FROM fila_sincronizacao',
    );
    return Sqflite.firstIntValue(resultado) ?? 0;
  }

  /// Registra falha de envio incrementando `tentativas` e gravando `ultimo_erro`.
  // Mantém o histórico da última falha para diagnóstico sem remover o item da fila.
  Future<int> registrarFalha(int id, String erro) async {
    final db = await _db;
    // Usa SQL direto porque o método update padrão não incrementa `tentativas + 1` de forma atômica.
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
  // Só deve ser chamado após o servidor confirmar o recebimento com sucesso.
  Future<int> remover(int id) async {
    final db = await _db;
    return db.delete('fila_sincronizacao', where: 'id = ?', whereArgs: [id]);
  }

  /// Cancela operações pendentes de um registro específico (ex.: rascunho cancelado sem internet).
  // Evita enviar ao servidor um rascunho criado e cancelado enquanto o aparelho estava offline.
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

  /// Limpa toda a fila de sincronização ao sair da conta.
  // Executado no encerramento da sessão após confirmação do usuário.
  Future<int> limpar() async {
    final db = await _db;
    return db.delete('fila_sincronizacao');
  }
}
