import 'package:sqflite/sqflite.dart';

import '../../model/produto.dart';
import '../app_database.dart';

/// Acesso ao banco local da tabela `produto` (catálogo offline para busca por código, nome, descrição e categoria).
class ProdutoDAO {
  /// Conexão única aberta com o banco SQLite local.
  Future<Database> get _db async => await AppDatabase.instance.database;

  /// Atualiza o catálogo local de produtos sincronizado da API.
  // Usa transação única e lote para evitar que a lista fique vazia durante a atualização.
  Future<void> salvarCatalogo(List<Produto> produtos) async {
    final db = await _db;
    await db.transaction((txn) async {
      await txn.delete('produto');
      final batch = txn.batch();
      for (final produto in produtos) {
        batch.insert(
          'produto',
          produto.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      await batch.commit(noResult: true);
    });
  }

  /// Pesquisa produtos por código, nome ou descrição, filtrando por categoria e status ativo.
  // Monta o filtro com parâmetros seguros; `apenasAtivos` oculta inativos ao criar solicitações.
  Future<List<Produto>> pesquisar({
    String? termo,
    int? categoriaId,
    bool apenasAtivos = true,
  }) async {
    final db = await _db;
    final condicoes = <String>[];
    final args = <Object?>[];

    if (apenasAtivos) {
      condicoes.add('status = 1');
    }

    if (categoriaId != null) {
      condicoes.add('categoria_id = ?');
      args.add(categoriaId);
    }

    final busca = termo?.trim();
    if (busca != null && busca.isNotEmpty) {
      final curinga = '%$busca%';
      // COALESCE evita que uma descrição nula impeça a busca por LIKE no SQLite.
      condicoes.add(
        '(codigo LIKE ? OR nome LIKE ? OR COALESCE(descricao, \'\') LIKE ?)',
      );
      args.addAll([curinga, curinga, curinga]);
    }

    final linhas = await db.query(
      'produto',
      where: condicoes.isEmpty ? null : condicoes.join(' AND '),
      whereArgs: args.isEmpty ? null : args,
      orderBy: 'nome COLLATE NOCASE ASC',
    );
    return linhas.map(Produto.fromMap).toList();
  }

  /// Carrega os produtos solicitados recentemente mantendo a ordem dos IDs informados.
  // Usado para exibir os 5 últimos produtos pedidos pelo departamento na tela de seleção.
  Future<List<Produto>> listarRecentesPorIds(
    List<int> ids, {
    bool apenasAtivos = true,
  }) async {
    if (ids.isEmpty) return const [];
    final db = await _db;
    final placeholders = List.filled(ids.length, '?').join(', ');
    final filtroStatus = apenasAtivos ? 'status = 1 AND ' : '';

    final linhas = await db.query(
      'produto',
      where: '${filtroStatus}id IN ($placeholders)',
      whereArgs: ids,
    );
    final porId = {
      for (final linha in linhas)
        int.parse(linha['id'].toString()): Produto.fromMap(linha),
    };
    // O operador IN do SQLite não garante ordem; reordena pela lista original de IDs.
    return [
      for (final id in ids)
        if (porId.containsKey(id)) porId[id]!,
    ];
  }

  /// Busca um produto pelo `id` (inclusive inativos, para validar repetição de solicitações).
  // Permite exibir itens antigos no histórico e avisar quando um produto inativo não pode ser repetido.
  Future<Produto?> buscarPorId(int id) async {
    final db = await _db;
    final linhas = await db.query(
      'produto',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (linhas.isEmpty) return null;
    return Produto.fromMap(linhas.first);
  }

  /// Limpa o catálogo local de produtos ao sair da conta.
  // Remove os produtos salvos ao encerrar a sessão.
  Future<int> limpar() async {
    final db = await _db;
    return db.delete('produto');
  }
}
