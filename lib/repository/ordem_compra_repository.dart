import 'package:sqflite/sqflite.dart';

import '../data/app_database.dart';
import '../data/auth_api_client.dart';
import '../data/dao/ordem_compra_dao.dart';
import '../data/dao/produto_dao.dart';
import '../model/ordem_compra.dart';
import '../model/ordem_compra_item.dart';
import '../model/produto.dart';
import 'ordem_compra_item_repository.dart';

/// Repositório da tabela `ordem_compra` (consulta, cache SQLite e autorização pelo gerente de compras).
class OrdemCompraRepository {
  final OrdemCompraDAO _dao = OrdemCompraDAO();
  final ProdutoDAO _produtoDao = ProdutoDAO();
  final OrdemCompraItemRepository _itemRepository = OrdemCompraItemRepository();

  /// Lista ordens de compra locais com seus respectivos itens.
  Future<List<OrdemCompra>> listar({String? status}) async {
    final capas = await _dao.listar(status: status);
    return _anexarItens(capas);
  }

  /// Lista ordens em aberto aguardando autorização do gerente de compras.
  Future<List<OrdemCompra>> listarAbertasParaAutorizacao() async {
    final capas = await _dao.listarAbertasParaAutorizacao();
    return _anexarItens(capas);
  }

  /// Busca uma ordem de compra pelo `id` com seus itens.
  Future<OrdemCompra?> buscarPorId(int id) async {
    final capa = await _dao.buscarPorId(id);
    if (capa == null) return null;
    final itens = await _itemRepository.listarPorOrdem(id);
    return _copiarComItens(capa, itens);
  }

  /// Salva uma ordem de compra e seus itens no SQLite.
  Future<void> salvar(OrdemCompra ordem) async {
    await _dao.salvarCapa(ordem);
    await _itemRepository.substituirPorOrdem(ordem.id, ordem.itens);
  }

  /// Substitui a lista de ordens de compra no cache local.
  Future<void> salvarLista(List<OrdemCompra> ordens) async {
    final db = await AppDatabase.instance.database;
    await db.transaction((txn) async {
      final batch = txn.batch();
      batch.delete('ordem_compra_item');
      batch.delete('ordem_compra');
      for (final ordem in ordens) {
        batch.insert(
          'ordem_compra',
          ordem.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace, // Grava dados principais da ordem no lote
        );
        for (final item in ordem.itens) {
          batch.insert(
            'ordem_compra_item',
            OrdemCompraItem(
              id: item.id,
              ordemCompraId: ordem.id,
              produtoId: item.produtoId,
              quantidade: item.quantidade,
              precoUnitario: item.precoUnitario,
              condicaoPagamento: item.condicaoPagamento,
              prazoEntrega: item.prazoEntrega,
              subtotal: item.subtotal,
              status: item.status,
              produto: item.produto,
            ).toMap(),
            conflictAlgorithm: ConflictAlgorithm.replace, // Grava item vinculado da ordem no lote
          );
        }
      }
      await batch.commit(noResult: true);
    });
  }

  /// Sincroniza as ordens de compra da API (`GET /api/ordens-compra?per_page=all`) usando o SQLite quando não há conexão.
  Future<List<OrdemCompra>> sincronizar({
    required AuthApiClient api,
    required bool usarBancoLocal,
    required bool modoTesteOffline,
  }) async {
    if (modoTesteOffline) return const [];

    try {
      final json = await api.get(
        '/ordens-compra',
        queryParameters: const {'per_page': 'all'},
      );
      final rawList = json['data'];
      final ordens = <OrdemCompra>[];
      if (rawList is List) {
        for (final item in rawList) {
          if (item is Map<String, dynamic>) {
            ordens.add(OrdemCompra.fromMap(item)); // Converte cada ordem recebida da API
          }
        }
      }
      if (usarBancoLocal) {
        try {
          await salvarLista(ordens); // Atualiza cache local de ordens
        } catch (_) {}
      }
      return ordens;
    } on AuthApiException catch (e) {
      // Sem conexão, devolve as ordens salvas no banco local.
      if (e.semConexao && usarBancoLocal) {
        return listar();
      }
      rethrow;
    }
  }

  /// Autoriza ou retira a autorização de uma ordem de compra na API e atualiza o SQLite.
  Future<OrdemCompra> atualizarStatus({
    required AuthApiClient api,
    required bool usarBancoLocal,
    required OrdemCompra ordem,
    required String novoStatus,
    int? aprovadorId,
  }) async {
    final agora = novoStatus == 'autorizado' ? DateTime.now() : null;
    // Usa `ordem.id` (chave do servidor) na rota; decisões de ordem de compra exigem conexão e não entram na fila offline.
    final json = await api.put(
      '/ordens-compra/${ordem.id}',
      body: {
        'status': novoStatus,
        'aprovador_id': ?aprovadorId,
        'data_autorizacao': agora?.toIso8601String(),
      },
    );
    // Quando a API responde sem o campo `data`, monta a cópia local atualizada com o novo status.
    final data = json['data'];
    final atualizada = data is Map<String, dynamic>
        ? OrdemCompra.fromMap(data)
        : OrdemCompra(
            id: ordem.id,
            numero: ordem.numero,
            fornecedorNome: ordem.fornecedorNome,
            compradorId: ordem.compradorId,
            compradorNome: ordem.compradorNome,
            dataEmissao: ordem.dataEmissao,
            valorTotal: ordem.valorTotal,
            status: novoStatus,
            dataAutorizacao: agora,
            itens: ordem.itens,
          );

    if (usarBancoLocal) {
      // Atualiza a autorização no banco local para manter a listagem offline em dia.
      try {
        await _dao.atualizarAutorizacao(
          ordem.id,
          status: atualizada.status,
          dataAutorizacao: atualizada.dataAutorizacao,
        );
      } catch (_) {}
    }
    return atualizada;
  }

  /// Limpa ordens e itens salvos localmente.
  Future<void> limpar() async {
    await _itemRepository.limpar();
    await _dao.limpar();
  }

  // Carrega o catálogo de produtos uma única vez (incluindo inativos) para completar os itens das ordens.
  Future<List<OrdemCompra>> _anexarItens(List<OrdemCompra> capas) async {
    if (capas.isEmpty) return const [];
    final produtos = await _produtoDao.pesquisar(apenasAtivos: false);
    final Map<int, Produto> produtosPorId = {for (final p in produtos) p.id: p};

    final resultado = <OrdemCompra>[];
    for (final capa in capas) {
      final itens = await _itemRepository.listarPorOrdem(
        capa.id,
        produtosPorId: produtosPorId,
      );
      resultado.add(_copiarComItens(capa, itens));
    }
    return resultado;
  }

  // Cria cópia da ordem de compra associando a lista de itens completos.
  OrdemCompra _copiarComItens(OrdemCompra c, List<dynamic> itens) {
    return OrdemCompra(
      id: c.id,
      numero: c.numero,
      fornecedorNome: c.fornecedorNome,
      compradorId: c.compradorId,
      compradorNome: c.compradorNome,
      dataEmissao: c.dataEmissao,
      valorTotal: c.valorTotal,
      status: c.status,
      dataAutorizacao: c.dataAutorizacao,
      itens: itens.cast(),
    );
  }
}
