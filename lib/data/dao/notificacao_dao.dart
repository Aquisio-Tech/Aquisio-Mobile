import 'package:sqflite/sqflite.dart';

import '../../model/notificacao.dart';
import '../app_database.dart';

/// DAO da tabela `notificacao` (central de avisos, contador de não lidas e vínculo deep link).
class NotificacaoDAO {
  /// Conexão única aberta com o banco SQLite local.
  Future<Database> get _db async => await AppDatabase.instance.database;

  /// Atualiza o cache local de notificações recebidas da API.
  Future<void> salvarCatalogo(List<Notificacao> notificacoes) async {
    final db = await _db;
    await db.transaction((txn) async {
      await txn.delete('notificacao');
      final batch = txn.batch();
      for (final notif in notificacoes) {
        batch.insert(
          'notificacao',
          notif.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      await batch.commit(noResult: true);
    });
  }

  /// Lista notificações da mais recente para a mais antiga (todas ou apenas não lidas).
  Future<List<Notificacao>> listar({bool apenasNaoLidas = false}) async {
    final db = await _db;
    final linhas = await db.query(
      'notificacao',
      where: apenasNaoLidas ? 'lida = 0' : null,
      orderBy: 'data DESC, id DESC',
    );
    return linhas.map(Notificacao.fromMap).toList();
  }

  /// Retorna a quantidade de notificações não lidas (`lida = 0`) para o contador na tela inicial.
  Future<int> contarNaoLidas() async {
    final db = await _db;
    final resultado = await db.rawQuery(
      'SELECT COUNT(*) AS total FROM notificacao WHERE lida = 0',
    );
    return Sqflite.firstIntValue(resultado) ?? 0;
  }

  /// Busca uma notificação pelo `id` para abertura do registro relacionado (`referencia_id`).
  Future<Notificacao?> buscarPorId(int id) async {
    final db = await _db;
    final linhas = await db.query(
      'notificacao',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (linhas.isEmpty) return null;
    return Notificacao.fromMap(linhas.first);
  }

  /// Marca uma notificação específica como lida registrando a data/hora da leitura.
  Future<int> marcarComoLida(int id, {DateTime? dataLeitura}) async {
    final db = await _db;
    return db.update(
      'notificacao',
      {
        'lida': 1,
        'data_leitura': (dataLeitura ?? DateTime.now()).toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  /// Marca todas as notificações do usuário como lidas de uma só vez.
  Future<int> marcarTodasComoLidas({DateTime? dataLeitura}) async {
    final db = await _db;
    return db.update(
      'notificacao',
      {
        'lida': 1,
        'data_leitura': (dataLeitura ?? DateTime.now()).toIso8601String(),
      },
      where: 'lida = 0',
    );
  }

  /// Limpa todas as notificações locais no logout.
  Future<int> limpar() async {
    final db = await _db;
    return db.delete('notificacao');
  }
}
