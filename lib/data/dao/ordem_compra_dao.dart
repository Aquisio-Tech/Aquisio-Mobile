import 'package:sqflite/sqflite.dart';

import '../../model/ordem_compra.dart';
import '../app_database.dart';

/// Acesso ao banco local da tabela `ordem_compra` (ordens de compra para consulta e autorização do gerente).
class OrdemCompraDAO {
  /// Conexão única aberta com o banco SQLite local.
  Future<Database> get _db async => await AppDatabase.instance.database;

  /// Salva ou atualiza os dados principais de uma ordem de compra recebida da API.
  // Insere ou atualiza pelo `id` oficial do servidor.
  Future<int> salvarCapa(OrdemCompra ordem) async {
    final db = await _db;
    return db.insert(
      'ordem_compra',
      ordem.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  /// Lista as ordens de compra com filtro opcional por `status`.
  // Filtra pelo status quando informado e ordena da emissão mais recente para a mais antiga.
  Future<List<OrdemCompra>> listar({String? status}) async {
    final db = await _db;
    final filtro = (status != null && status.trim().isNotEmpty)
        ? 'status = ?'
        : null;
    final args = filtro != null ? [status!.trim()] : null;

    final linhas = await db.query(
      'ordem_compra',
      where: filtro,
      whereArgs: args,
      orderBy: 'data_emissao DESC, numero DESC, id DESC',
    );
    return linhas.map(OrdemCompra.fromMap).toList();
  }

  /// Lista as ordens em aberto aguardando autorização do gerente de compras.
  // Ordenação crescente (`data_emissao ASC`) prioriza as ordens mais antigas na fila de aprovação.
  Future<List<OrdemCompra>> listarAbertasParaAutorizacao() async {
    final db = await _db;
    final linhas = await db.query(
      'ordem_compra',
      where: "status = 'aberto'",
      orderBy: 'data_emissao ASC, numero ASC',
    );
    return linhas.map(OrdemCompra.fromMap).toList();
  }

  /// Busca uma ordem de compra pelo `id` do servidor.
  // Consulta pontual com limite de 1 registro pela chave primária.
  Future<OrdemCompra?> buscarPorId(int id) async {
    final db = await _db;
    final linhas = await db.query(
      'ordem_compra',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (linhas.isEmpty) return null;
    return OrdemCompra.fromMap(linhas.first);
  }

  /// Busca uma ordem de compra pelo seu `numero` de documento.
  // Usado para abrir a ordem diretamente pelo número ou por notificação.
  Future<OrdemCompra?> buscarPorNumero(int numero) async {
    final db = await _db;
    final linhas = await db.query(
      'ordem_compra',
      where: 'numero = ?',
      whereArgs: [numero],
      limit: 1,
    );
    if (linhas.isEmpty) return null;
    return OrdemCompra.fromMap(linhas.first);
  }

  /// Atualiza o status de autorização (`autorizado` ou `aberto`) e a data.
  // Ao retirar a autorização (`aberto`), grava `data_autorizacao = null`.
  Future<int> atualizarAutorizacao(
    int id, {
    required String status,
    DateTime? dataAutorizacao,
  }) async {
    final db = await _db;
    return db.update(
      'ordem_compra',
      {
        'status': status,
        'data_autorizacao': dataAutorizacao?.toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  /// Limpa todas as ordens de compra salvas localmente.
  // Remove o cache local ao sair da conta.
  Future<int> limpar() async {
    final db = await _db;
    return db.delete('ordem_compra');
  }
}
