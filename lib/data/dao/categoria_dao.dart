import 'package:sqflite/sqflite.dart';

import '../../model/categoria.dart';
import '../app_database.dart';

/// DAO da tabela `categoria` (catálogo local para a busca aninhada de 2º nível).
class CategoriaDAO {
  /// Conexão única aberta com o banco SQLite local.
  Future<Database> get _db async => await AppDatabase.instance.database;

  /// Atualiza o catálogo local de categorias recebido da API em lote.
  Future<void> salvarCatalogo(List<Categoria> categorias) async {
    final db = await _db;
    await db.transaction((txn) async {
      await txn.delete('categoria');
      final batch = txn.batch();
      for (final categoria in categorias) {
        batch.insert(
          'categoria',
          categoria.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      await batch.commit(noResult: true);
    });
  }

  /// Lista todas as categorias salvas localmente em ordem alfabética.
  Future<List<Categoria>> listarTodas() async {
    final db = await _db;
    final linhas = await db.query('categoria', orderBy: 'nome COLLATE NOCASE ASC');
    return linhas.map(Categoria.fromMap).toList();
  }

  /// Lista apenas as categorias ativas (`status = 1`) para o filtro de busca aninhada.
  Future<List<Categoria>> listarAtivas() async {
    final db = await _db;
    final linhas = await db.query(
      'categoria',
      where: 'status = 1',
      orderBy: 'nome COLLATE NOCASE ASC',
    );
    return linhas.map(Categoria.fromMap).toList();
  }

  /// Pesquisa categorias ativas pelo nome (2º nível da busca aninhada de produtos).
  Future<List<Categoria>> pesquisarPorNome(String termo) async {
    final db = await _db;
    final filtro = termo.trim();
    if (filtro.isEmpty) return listarAtivas();

    final linhas = await db.query(
      'categoria',
      where: 'status = 1 AND nome LIKE ?',
      whereArgs: ['%$filtro%'],
      orderBy: 'nome COLLATE NOCASE ASC',
    );
    return linhas.map(Categoria.fromMap).toList();
  }

  /// Busca uma categoria específica pelo seu `id`.
  Future<Categoria?> buscarPorId(int id) async {
    final db = await _db;
    final linhas = await db.query(
      'categoria',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (linhas.isEmpty) return null;
    return Categoria.fromMap(linhas.first);
  }

  /// Limpa o cache de categorias ao encerrar a sessão.
  Future<int> limpar() async {
    final db = await _db;
    return db.delete('categoria');
  }
}
