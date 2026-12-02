import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// Conexão central do banco de dados SQLite local (`aquisio_mobile.db`).
///
/// Abre o banco e cria as 9 tabelas locais na primeira instalação.
class AppDatabase {
  AppDatabase._();

  /// Instância única compartilhada da conexão com o SQLite.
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
      version: 2, // Versão atual do esquema SQLite local (v1 -> v2)
      onConfigure: (db) async {
        // SQLite inicia com chaves estrangeiras desligadas; ativa para garantir ON DELETE CASCADE.
        await db.execute('PRAGMA foreign_keys = ON');
      },
      onCreate: (db, versao) async {
        // Cria as 9 tabelas locais na primeira instalação do aplicativo.
        await criarTabelas(db);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        // Migração incremental v1 -> v2 preservando dados e fila offline já salvos no aparelho.
        // Adiciona colunas de autoria e destinatário sem recriar as tabelas.
        if (oldVersion < 2) {
          await _adicionarColunaSeAusente(db, 'solicitacao', 'solicitante_id', 'INTEGER');
          await _adicionarColunaSeAusente(db, 'ordem_compra', 'comprador_id', 'INTEGER');
          await _adicionarColunaSeAusente(db, 'notificacao', 'destinatario_id', 'INTEGER');
        }
      },
    );
  }

  /// Adiciona uma coluna na migração apenas se ainda não existir na tabela informada.
  // Consulta PRAGMA table_info para evitar erro caso a migração rode mais de uma vez.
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

  /// Cria as 9 tabelas locais usadas para cache de leitura, operação offline e fila de envio.
  static Future<void> criarTabelas(Database db) async {
    // Catálogo de categorias sincronizado da API (`status = 1` ativa, `0` inativa).
    await db.execute('''
      CREATE TABLE categoria (
        id INTEGER PRIMARY KEY,
        nome TEXT NOT NULL,
        status INTEGER NOT NULL DEFAULT 1
      )
    ''');

    // Catálogo de produtos ativos e inativos (inativos aparecem em históricos e repetições).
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

    // Dados principais das solicitações: id_local gerado no celular e id_servidor (UNIQUE) após sincronizar.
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

    // Itens vinculados à solicitação; ON DELETE CASCADE remove os itens quando a solicitação é apagada.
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

    // Fila em ordem de criação (FIFO) com operações feitas sem internet aguardando envio à API.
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

    // Cópia local das ordens de compra para consulta e autorização.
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

    // Itens das ordens de compra; ON DELETE CASCADE remove os itens junto com a ordem.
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

    // Notificações locais com controle de leitura offline e navegação direta ao documento (`referencia_*`).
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

  /// Permite injetar um banco em memória nos testes automatizados sem gravar arquivos em disco.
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
