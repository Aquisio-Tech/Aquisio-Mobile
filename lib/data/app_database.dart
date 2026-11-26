import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// Conexão central do banco de dados SQLite local (`aquisio_mobile.db`).
///
/// Abre o banco e executa os `CREATE TABLE` das 9 tabelas do diagrama local.
class AppDatabase {
  AppDatabase._();
  static final AppDatabase instance = AppDatabase._();

  Database? _db;

  /// Retorna a conexão aberta com o banco SQLite local (abrindo na primeira chamada).
  Future<Database> get database async {
    _db ??= await _abrir();
    return _db!;
  }

  Future<Database> _abrir() async {
    final dir = await getDatabasesPath();
    final caminho = p.join(dir, 'aquisio_mobile.db');
    return openDatabase(
      caminho,
      version: 2,
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
      },
      onCreate: (db, versao) async {
        await criarTabelas(db);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await _adicionarColunaSeAusente(db, 'solicitacao', 'solicitante_id', 'INTEGER');
          await _adicionarColunaSeAusente(db, 'ordem_compra', 'comprador_id', 'INTEGER');
          await _adicionarColunaSeAusente(db, 'notificacao', 'destinatario_id', 'INTEGER');
        }
      },
    );
  }

  static Future<void> _adicionarColunaSeAusente(
    Database db,
    String tabela,
    String coluna,
    String tipo,
  ) async {
    final colunas = await db.rawQuery('PRAGMA table_info($tabela)');
    final existe = colunas.any((c) => c['name']?.toString() == coluna);
    if (!existe) {
      await db.execute('ALTER TABLE $tabela ADD COLUMN $coluna $tipo');
    }
  }

  /// Cria as 9 tabelas locais do AQUISIO Mobile.
  static Future<void> criarTabelas(Database db) async {
    await db.execute('''
      CREATE TABLE categoria (
        id INTEGER PRIMARY KEY,
        nome TEXT NOT NULL,
        status INTEGER NOT NULL DEFAULT 1
      )
    ''');

    await db.execute('''
      CREATE TABLE produto (
        id INTEGER PRIMARY KEY,
        codigo TEXT NOT NULL,
        nome TEXT NOT NULL,
        descricao TEXT,
        categoria_id INTEGER NOT NULL,
        unidade_sigla TEXT,
        status INTEGER NOT NULL DEFAULT 1
      )
    ''');

    await db.execute('''
      CREATE TABLE sessao (
        usuario_id INTEGER PRIMARY KEY,
        nome TEXT NOT NULL,
        email TEXT NOT NULL,
        perfil TEXT NOT NULL,
        permissoes TEXT NOT NULL,
        empresa_id INTEGER,
        departamento_id INTEGER,
        departamento_nome TEXT,
        departamento_codigo TEXT,
        estabelecimento_id INTEGER,
        estabelecimento_nome TEXT,
        ultima_sincronizacao TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE solicitacao (
        id_local INTEGER PRIMARY KEY AUTOINCREMENT,
        id_servidor INTEGER UNIQUE,
        numero INTEGER,
        departamento_id INTEGER NOT NULL,
        solicitante_id INTEGER,
        solicitante_nome TEXT NOT NULL,
        justificativa TEXT NOT NULL,
        status TEXT NOT NULL,
        data_abertura TEXT NOT NULL,
        data_autorizacao TEXT,
        autorizado_por TEXT,
        motivo_cancelamento TEXT,
        situacao_envio TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE solicitacao_item (
        id_local INTEGER PRIMARY KEY AUTOINCREMENT,
        solicitacao_id INTEGER NOT NULL,
        id_servidor INTEGER,
        numero_item INTEGER NOT NULL,
        produto_id INTEGER NOT NULL,
        quantidade REAL NOT NULL,
        observacao TEXT,
        status TEXT NOT NULL,
        FOREIGN KEY (solicitacao_id) REFERENCES solicitacao (id_local) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE fila_sincronizacao (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        operacao TEXT NOT NULL,
        entidade TEXT NOT NULL,
        registro_id INTEGER NOT NULL,
        dados TEXT NOT NULL,
        tentativas INTEGER NOT NULL DEFAULT 0,
        ultimo_erro TEXT,
        criado_em TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE ordem_compra (
        id INTEGER PRIMARY KEY,
        numero INTEGER NOT NULL,
        fornecedor_nome TEXT NOT NULL,
        comprador_id INTEGER,
        comprador_nome TEXT NOT NULL,
        data_emissao TEXT NOT NULL,
        valor_total REAL NOT NULL,
        status TEXT NOT NULL,
        data_autorizacao TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE ordem_compra_item (
        id INTEGER PRIMARY KEY,
        ordem_compra_id INTEGER NOT NULL,
        produto_id INTEGER NOT NULL,
        quantidade REAL NOT NULL,
        preco_unitario REAL NOT NULL,
        condicao_pagamento TEXT,
        prazo_entrega INTEGER,
        subtotal REAL NOT NULL,
        status TEXT NOT NULL,
        FOREIGN KEY (ordem_compra_id) REFERENCES ordem_compra (id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE notificacao (
        id INTEGER PRIMARY KEY,
        assunto TEXT NOT NULL,
        mensagem TEXT NOT NULL,
        categoria TEXT NOT NULL,
        lida INTEGER NOT NULL DEFAULT 0,
        data TEXT NOT NULL,
        data_leitura TEXT,
        referencia_tipo TEXT,
        referencia_id INTEGER,
        destinatario_id INTEGER
      )
    ''');
  }

  /// Permite injetar um banco em memória nos testes automatizados.
  void definirBancoParaTestes(Database? db) {
    _db = db;
  }

  /// Fecha a conexão ativa com o SQLite.
  Future<void> fechar() async {
    final atual = _db;
    _db = null;
    if (atual != null && atual.isOpen) {
      await atual.close();
    }
  }
}
