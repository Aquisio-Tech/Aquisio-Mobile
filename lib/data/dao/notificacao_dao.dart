import 'package:sqflite/sqflite.dart';

import '../../model/notificacao.dart';
import '../app_database.dart';

/// Acesso ao banco local da tabela `notificacao` (avisos, contador de não lidas e abertura direta).
class NotificacaoDAO {
  /// Conexão única aberta com o banco SQLite local.
  Future<Database> get _db async => await AppDatabase.instance.database;

  /// Atualiza a lista local de notificações recebidas da API.
  // Substitui os registros em transação e lote para manter os dados íntegros na leitura offline.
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
  // Ordenar por `data DESC, id DESC` garante desempate previsível quando dois avisos têm o mesmo horário.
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
  // Consulta leve usada pelo indicador da tela inicial sem carregar todos os registros.
  Future<int> contarNaoLidas() async {
    final db = await _db;
    final resultado = await db.rawQuery(
      'SELECT COUNT(*) AS total FROM notificacao WHERE lida = 0',
    );
    return Sqflite.firstIntValue(resultado) ?? 0;
  }

  /// Busca uma notificação pelo `id` para abrir o registro relacionado (`referencia_id`).
  // Usado na navegação direta ao tocar em um aviso da lista ou notificação push.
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

  /// Marca uma notificação específica como lida registrando a data e hora da leitura.
  // Marca como lida no aparelho antes de avisar o servidor.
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
  // Filtra `lida = 0` para preservar a data original das notificações já lidas.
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

  /// Limpa todas as notificações locais ao sair da conta.
  // Remove avisos da conta anterior ao trocar de usuário.
  Future<int> limpar() async {
    final db = await _db;
    return db.delete('notificacao');
  }
}
