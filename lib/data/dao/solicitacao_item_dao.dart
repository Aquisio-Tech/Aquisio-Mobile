import 'package:sqflite/sqflite.dart';

import '../../model/solicitacao_item.dart';
import '../app_database.dart';

/// DAO da tabela `solicitacao_item` (itens `1:N` da solicitação e controle de cancelamento/cotação).
class SolicitacaoItemDAO {
  /// Conexão única aberta com o banco SQLite local.
  Future<Database> get _db async => await AppDatabase.instance.database;

  /// Insere um item vinculado a uma solicitação e retorna o `id_local` gerado.
  Future<int> inserir(SolicitacaoItem item) async {
    final db = await _db;
    final mapa = Map<String, dynamic>.from(item.toMap())..remove('id_local');
    return db.insert('solicitacao_item', mapa);
  }

  /// Atualiza quantidade, observação ou status de um item específico.
  Future<int> atualizar(SolicitacaoItem item) async {
    final db = await _db;
    return db.update(
      'solicitacao_item',
      item.toMap(),
      where: 'id_local = ?',
      whereArgs: [item.idLocal],
    );
  }

  /// Lista os itens de uma solicitação ordenados por `numero_item`.
  Future<List<SolicitacaoItem>> listarPorSolicitacao(
    int solicitacaoIdLocal, {
    bool incluirCancelados = true,
  }) async {
    final db = await _db;
    final filtro = incluirCancelados
        ? 'solicitacao_id = ?'
        : "solicitacao_id = ? AND status != 'cancelado'";

    final linhas = await db.query(
      'solicitacao_item',
      where: filtro,
      whereArgs: [solicitacaoIdLocal],
      orderBy: 'numero_item ASC, id_local ASC',
    );
    return linhas.map(SolicitacaoItem.fromMap).toList();
  }

  /// Cancela um item específico da solicitação (`status = 'cancelado'`).
  Future<int> cancelarItem(int idLocal) async {
    final db = await _db;
    return db.update(
      'solicitacao_item',
      {'status': 'cancelado'},
      where: 'id_local = ?',
      whereArgs: [idLocal],
    );
  }

  /// Cancela todos os itens de uma solicitação quando a capa é cancelada.
  Future<int> cancelarTodosDaSolicitacao(int solicitacaoIdLocal) async {
    final db = await _db;
    return db.update(
      'solicitacao_item',
      {'status': 'cancelado'},
      where: 'solicitacao_id = ?',
      whereArgs: [solicitacaoIdLocal],
    );
  }

  /// Verifica se algum item da solicitação já entrou em cotação, ordem de compra ou foi concluído.
  Future<bool> possuiItemEmCotacaoOuOrdem(int solicitacaoIdLocal) async {
    final db = await _db;
    final resultado = await db.rawQuery(
      '''
      SELECT COUNT(*) AS total
      FROM solicitacao_item
      WHERE solicitacao_id = ?
        AND status IN ('em_cotacao', 'em_ordem', 'concluido')
      ''',
      [solicitacaoIdLocal],
    );
    return (Sqflite.firstIntValue(resultado) ?? 0) > 0;
  }

  /// Conta quantos itens ativos (`status != 'cancelado'`) restam na solicitação.
  Future<int> contarItensAtivos(int solicitacaoIdLocal) async {
    final db = await _db;
    final resultado = await db.rawQuery(
      '''
      SELECT COUNT(*) AS total
      FROM solicitacao_item
      WHERE solicitacao_id = ?
        AND status != 'cancelado'
      ''',
      [solicitacaoIdLocal],
    );
    return Sqflite.firstIntValue(resultado) ?? 0;
  }

  /// Remove os itens vinculados a uma solicitação antes de regravá-los.
  Future<int> deletarPorSolicitacao(int solicitacaoIdLocal) async {
    final db = await _db;
    return db.delete(
      'solicitacao_item',
      where: 'solicitacao_id = ?',
      whereArgs: [solicitacaoIdLocal],
    );
  }

  /// Limpa todos os itens solicitados no logout.
  Future<int> limpar() async {
    final db = await _db;
    return db.delete('solicitacao_item');
  }
}
