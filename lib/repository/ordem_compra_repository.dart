import '../data/auth_api_client.dart';
import '../data/dao/ordem_compra_dao.dart';
import '../model/ordem_compra.dart';
import 'ordem_compra_item_repository.dart';

/// Repository da tabela `ordem_compra` (consulta, cache SQLite e autorização pelo gerente de compras).
class OrdemCompraRepository {
  final OrdemCompraDAO _dao = OrdemCompraDAO();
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
    await limpar();
    for (final ordem in ordens) {
      await salvar(ordem);
    }
  }

  /// Sincroniza as ordens de compra da API (`GET /api/ordens-compra?per_page=all`) com fallback no SQLite.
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
            ordens.add(OrdemCompra.fromMap(item));
          }
        }
      }
      if (usarBancoLocal) {
        try {
          await salvarLista(ordens);
        } catch (_) {}
      }
      return ordens;
    } on AuthApiException catch (e) {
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
    final json = await api.put(
      '/ordens-compra/${ordem.id}',
      body: {
        'status': novoStatus,
        'aprovador_id': ?aprovadorId,
        'data_autorizacao': agora?.toIso8601String(),
      },
    );
    final data = json['data'];
    final atualizada = data is Map<String, dynamic>
        ? OrdemCompra.fromMap(data)
        : OrdemCompra(
            id: ordem.id,
            numero: ordem.numero,
            fornecedorNome: ordem.fornecedorNome,
            compradorNome: ordem.compradorNome,
            dataEmissao: ordem.dataEmissao,
            valorTotal: ordem.valorTotal,
            status: novoStatus,
            dataAutorizacao: agora,
            itens: ordem.itens,
          );

    if (usarBancoLocal) {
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

  Future<List<OrdemCompra>> _anexarItens(List<OrdemCompra> capas) async {
    final resultado = <OrdemCompra>[];
    for (final capa in capas) {
      final itens = await _itemRepository.listarPorOrdem(capa.id);
      resultado.add(_copiarComItens(capa, itens));
    }
    return resultado;
  }

  OrdemCompra _copiarComItens(OrdemCompra c, List<dynamic> itens) {
    return OrdemCompra(
      id: c.id,
      numero: c.numero,
      fornecedorNome: c.fornecedorNome,
      compradorNome: c.compradorNome,
      dataEmissao: c.dataEmissao,
      valorTotal: c.valorTotal,
      status: c.status,
      dataAutorizacao: c.dataAutorizacao,
      itens: itens.cast(),
    );
  }
}
