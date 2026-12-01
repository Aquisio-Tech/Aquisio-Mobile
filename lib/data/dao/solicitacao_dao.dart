import 'package:sqflite/sqflite.dart';

import '../../model/solicitacao.dart';
import '../app_database.dart';

/// DAO da tabela `solicitacao` (criação/edição offline, filtros por status e fila de autorização do gerente).
class SolicitacaoDAO {
  /// Conexão única aberta com o banco SQLite local.
  Future<Database> get _db async => await AppDatabase.instance.database;

  /// Registra uma nova solicitação local e retorna o `id_local` gerado.
  Future<int> inserir(Solicitacao solicitacao) async {
    final db = await _db;
    // Remove id_local para que o AUTOINCREMENT do SQLite gere a chave primária.
    final mapa = Map<String, dynamic>.from(solicitacao.toMap())
      ..remove('id_local');
    return db.insert(
      'solicitacao',
      mapa,
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  /// Atualiza os dados da capa de uma solicitação pelo `id_local`.
  Future<int> atualizar(Solicitacao solicitacao) async {
    final db = await _db;
    return db.update(
      'solicitacao',
      solicitacao.toMap(),
      where: 'id_local = ?',
      whereArgs: [solicitacao.idLocal],
    );
  }

  /// Lista solicitações do departamento com filtro opcional por `status` e busca pelo `numero`.
  Future<List<Solicitacao>> listar({
    String? status,
    String? buscaNumero,
    int? departamentoId,
  }) async {
    final db = await _db;
    final condicoes = <String>[];
    final args = <Object?>[];

    if (status != null && status.trim().isNotEmpty) {
      condicoes.add('status = ?');
      args.add(status.trim());
    }

    if (departamentoId != null) {
      condicoes.add('departamento_id = ?');
      args.add(departamentoId);
    }

    // Remove '#' caso o usuário digite o código formatado na busca.
    final termoNumero = buscaNumero?.trim().replaceAll('#', '');
    if (termoNumero != null && termoNumero.isNotEmpty) {
      // COALESCE usado apenas para exibição/busca local quando ainda não há número oficial.
      condicoes.add(
        '(CAST(COALESCE(numero, id_servidor, id_local) AS TEXT) LIKE ? OR justificativa LIKE ?)',
      );
      args.addAll(['%$termoNumero%', '%$termoNumero%']);
    }

    final linhas = await db.query(
      'solicitacao',
      where: condicoes.isEmpty ? null : condicoes.join(' AND '),
      whereArgs: args.isEmpty ? null : args,
      orderBy: 'COALESCE(numero, id_servidor, id_local) DESC, id_local DESC',
    );
    return linhas.map(Solicitacao.fromMap).toList();
  }

  /// Lista as solicitações abertas aguardando autorização do gerente (da mais antiga para a mais recente).
  Future<List<Solicitacao>> listarPendentesAutorizacao({
    int? departamentoId,
  }) async {
    final db = await _db;
    final condicoes = <String>["status = 'aberto'"];
    final args = <Object?>[];

    if (departamentoId != null) {
      condicoes.add('departamento_id = ?');
      args.add(departamentoId);
    }

    final linhas = await db.query(
      'solicitacao',
      where: condicoes.join(' AND '),
      whereArgs: args.isEmpty ? null : args,
      orderBy: 'data_abertura ASC, id_local ASC',
    );
    return linhas.map(Solicitacao.fromMap).toList();
  }

  /// Lista solicitações criadas ou editadas sem internet (`situacao_envio != 'sincronizado'`).
  Future<List<Solicitacao>> listarPendentesEnvio() async {
    final db = await _db;
    final linhas = await db.query(
      'solicitacao',
      where: "situacao_envio != 'sincronizado'",
      orderBy: 'id_local ASC',
    );
    return linhas.map(Solicitacao.fromMap).toList();
  }

  /// Busca uma solicitação pelo `id_local`.
  Future<Solicitacao?> buscarPorIdLocal(int idLocal) async {
    final db = await _db;
    final linhas = await db.query(
      'solicitacao',
      where: 'id_local = ?',
      whereArgs: [idLocal],
      limit: 1,
    );
    if (linhas.isEmpty) return null;
    return Solicitacao.fromMap(linhas.first);
  }

  /// Busca uma solicitação pelo `id_servidor` oficial da API.
  Future<Solicitacao?> buscarPorIdServidor(int idServidor) async {
    final db = await _db;
    final linhas = await db.query(
      'solicitacao',
      where: 'id_servidor = ?',
      whereArgs: [idServidor],
      limit: 1,
    );
    if (linhas.isEmpty) return null;
    return Solicitacao.fromMap(linhas.first);
  }

  /// Grava o `id_servidor` e o `numero` definitivos quando a solicitação chega ao servidor.
  Future<int> confirmarSincronizacao({
    required int idLocal,
    required int idServidor,
    required int? numero,
  }) async {
    final db = await _db;
    return db.update(
      'solicitacao',
      {
        'id_servidor': idServidor,
        'numero': numero,
        'situacao_envio': 'sincronizado',
      },
      where: 'id_local = ?',
      whereArgs: [idLocal],
    );
  }

  /// Marca a solicitação com erro quando o servidor recusa a operação na sincronização.
  Future<int> marcarErroSincronizacao(int idLocal) async {
    final db = await _db;
    return db.update(
      'solicitacao',
      {'situacao_envio': 'erro'},
      where: 'id_local = ?',
      whereArgs: [idLocal],
    );
  }

  /// Remove apenas as solicitações já sincronizadas antes de recarregar o cache do servidor.
  Future<int> removerSincronizadas() async {
    final db = await _db;
    return db.delete('solicitacao', where: "situacao_envio = 'sincronizado'");
  }

  /// Limpa todas as solicitações locais no logout.
  Future<int> limpar() async {
    final db = await _db;
    return db.delete('solicitacao');
  }
}
