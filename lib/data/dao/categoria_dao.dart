import 'package:sqflite/sqflite.dart';

import '../../model/categoria.dart';
import '../app_database.dart';

/// Acesso ao banco local da tabela `categoria` (catálogo usado no filtro por categoria).
class CategoriaDAO {
  /// Conexão única aberta com o banco SQLite local.
  Future<Database> get _db async => await AppDatabase.instance.database;

  /// Substitui todo o catálogo local de categorias recebido da API.
  // Usa transação e gravação em lote para evitar leitura incompleta e acelerar a atualização.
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
  // Ignora diferença entre maiúsculas e minúsculas ao ordenar no SQLite.
  Future<List<Categoria>> listarTodas() async {
    final db = await _db;
    final linhas = await db.query('categoria', orderBy: 'nome COLLATE NOCASE ASC');
    return linhas.map(Categoria.fromMap).toList();
  }

  /// Lista apenas as categorias ativas (`status = 1`) para o filtro de busca.
  // Categorias inativas ficam ocultas na criação de novas solicitações.
  Future<List<Categoria>> listarAtivas() async {
    final db = await _db;
    final linhas = await db.query(
      'categoria',
      where: 'status = 1',
      orderBy: 'nome COLLATE NOCASE ASC',
    );
    return linhas.map(Categoria.fromMap).toList();
  }

  /// Pesquisa categorias ativas pelo nome (usado no filtro de produtos por categoria).
  // Termo vazio retorna todas as ativas; usa consulta parametrizada por segurança.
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
  // Limita a 1 resultado para encerrar a busca assim que encontrar o registro.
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

  /// Limpa o catálogo local de categorias ao encerrar a sessão.
  // Remove dados locais ao sair da conta para evitar mistura entre usuários diferentes.
  Future<int> limpar() async {
    final db = await _db;
    return db.delete('categoria');
  }
}
