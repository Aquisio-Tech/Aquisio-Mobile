import 'package:sqflite/sqflite.dart';

import '../../model/ordem_compra_item.dart';
import '../app_database.dart';

/// Acesso ao banco local da tabela `ordem_compra_item` (itens da ordem de compra com preço, prazo e subtotal).
class OrdemCompraItemDAO {
  /// Conexão única aberta com o banco SQLite local.
  Future<Database> get _db async => await AppDatabase.instance.database;

  /// Salva um item da ordem de compra no banco local.
  // Insere ou atualiza pelo `id` do item no servidor.
  Future<int> salvarItem(OrdemCompraItem item) async {
    final db = await _db;
    return db.insert(
      'ordem_compra_item',
      item.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  /// Lista os itens pertencentes a uma ordem de compra (`ordem_compra_id`).
  // Ordena por `id ASC` para manter a mesma sequência exibida na tela de aprovação.
  Future<List<OrdemCompraItem>> listarPorOrdem(int ordemCompraId) async {
    final db = await _db;
    final linhas = await db.query(
      'ordem_compra_item',
      where: 'ordem_compra_id = ?',
      whereArgs: [ordemCompraId],
      orderBy: 'id ASC',
    );
    return linhas.map(OrdemCompraItem.fromMap).toList();
  }

  /// Calcula a soma dos subtotais dos itens de uma ordem de compra.
  // COALESCE garante retorno 0 (e não nulo) quando a ordem ainda não tem itens locais.
  Future<double> calcularValorTotalOrdem(int ordemCompraId) async {
    final db = await _db;
    final resultado = await db.rawQuery(
      '''
      SELECT COALESCE(SUM(subtotal), 0) AS total
      FROM ordem_compra_item
      WHERE ordem_compra_id = ?
      ''',
      [ordemCompraId],
    );
    if (resultado.isEmpty || resultado.first['total'] == null) return 0;
    return double.tryParse(resultado.first['total'].toString()) ?? 0;
  }

  /// Remove os itens vinculados a uma ordem específica antes de atualizá-los.
  // Evita itens antigos sobrando quando a lista da ordem é regravada na sincronização.
  Future<int> deletarPorOrdem(int ordemCompraId) async {
    final db = await _db;
    return db.delete(
      'ordem_compra_item',
      where: 'ordem_compra_id = ?',
      whereArgs: [ordemCompraId],
    );
  }

  /// Limpa todos os itens de ordens de compra ao sair da conta.
  // Executado junto com a limpeza da tabela principal `ordem_compra`.
  Future<int> limpar() async {
    final db = await _db;
    return db.delete('ordem_compra_item');
  }
}
