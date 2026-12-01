import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// Conexão central do banco de dados SQLite local (`aquisio_mobile.db`).
///
/// Abre o banco e executa os `CREATE TABLE` das 9 tabelas do diagrama local.
class AppDatabase {
  AppDatabase._();

  /// Instância única (Singleton) da conexão com o SQLite.
  static final AppDatabase instance = AppDatabase._();

  /// Conexão aberta em cache após a primeira chamada a [database].
  Database? _db;

  /// Retorna a conexão aberta com o banco SQLite local (abrindo na primeira chamada).
  Future<Database> get database async {
    _db ??= await _abrir();
    return _db!;
  }

  /// Abre (ou cria/migra) o arquivo `aquisio_mobile.db` no diretório privado de bancos do app.
  Future<Database> _abrir() async {
    final dir = await getDatabasesPath();
    final caminho = p.join(dir, 'aquisio_mobile.db');
    return openDatabase(
      caminho,
      version: 2,
      onConfigure: (db) async {
        // SQLite inicia com foreign keys desligadas; habilita para garantir ON DELETE CASCADE.
        await db.execute('PRAGMA foreign_keys = ON');
      },
      onCreate: (db, versao) async {
        await criarTabelas(db);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        // Migração incremental v1 -> v2 preservando dados já salvos no aparelho.
        if (oldVersion < 2) {
          await _adicionarColunaSeAusente(db, 'solicitacao', 'solicitante_id', 'INTEGER');
          await _adicionarColunaSeAusente(db, 'ordem_compra', 'comprador_id', 'INTEGER');
          await _adicionarColunaSeAusente(db, 'notificacao', 'destinatario_id', 'INTEGER');
        }
      },
    );
  }

  /// Adiciona uma coluna na migração apenas se ainda não existir na tabela informada.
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
    // Catálogo de categorias sincronizado da API.
    await db.execute('''
      CREATE TABLE categoria (
        id INTEGER PRIMARY KEY,
        nome TEXT NOT NULL,
        status INTEGER NOT NULL DEFAULT 1
      )
    ''');

    // Catálogo de produtos ativos e inativos (para exibição em histórico/repetição).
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

    // Sessão do usuário autenticado (sempre 1 registro ativo no aparelho).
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

    // Capa das solicitações: id_local gerado no celular e id_servidor após sincronizar.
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

    // Itens vinculados à capa; removidos em cascata quando a solicitação é apagada.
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

    // Fila FIFO das operações realizadas offline aguardando envio à API.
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

    // Cache local de ordens de compra para consulta e autorização.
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

    // Itens das ordens de compra com condição de pagamento, prazo e subtotal.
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

    // Central de notificações local com controle de leitura offline.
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
