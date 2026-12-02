import 'categoria.dart';

/// Produto do catálogo local na tabela `produto`, usado na busca sem internet e nas solicitações.
class Produto {
  final int id;

  /// Código de identificação do produto (ex.: `P-0001`).
  final String codigo;
  final String nome;
  final String? descricao;
  final int categoriaId;

  /// Sigla salva localmente da unidade principal (ex.: `UN`, `CX`, `KG`).
  final String? unidadeSigla;

  /// Apenas produtos ativos (`true`) ficam disponíveis para novos pedidos.
  final bool status;

  /// Categoria carregada em memória quando consultada por `JOIN` ou pela API.
  final Categoria? categoria;

  const Produto({
    required this.id,
    required this.codigo,
    required this.nome,
    this.descricao,
    required this.categoriaId,
    this.unidadeSigla,
    this.status = true,
    this.categoria,
  });

  /// Converte para o formato da tabela `produto` no SQLite (`1` = ativo, `0` = inativo).
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'codigo': codigo,
      'nome': nome,
      'descricao': descricao,
      'categoria_id': categoriaId,
      'unidade_sigla': unidadeSigla,
      'status': status ? 1 : 0,
    };
  }

  /// Reconstrói o produto a partir do SQLite ou do JSON retornado pela API.
  factory Produto.fromMap(Map<String, dynamic> map) {
    // Aceita objeto `categoria` aninhado (API) ou `categoria_nome` direto (`JOIN` no SQLite).
    Categoria? categoriaRelacionada;
    final rawCategoria = map['categoria'];
    if (rawCategoria is Map<String, dynamic>) {
      categoriaRelacionada = Categoria.fromMap(rawCategoria);
    } else if (map['categoria_nome'] != null) {
      categoriaRelacionada = Categoria(
        id: int.tryParse((map['categoria_id'] ?? 0).toString()) ?? 0,
        nome: map['categoria_nome'].toString(),
      );
    }

    final sigla = map['unidade_sigla']?.toString() ??
        _extrairSiglaUnidadePrincipal(map['unidades']);

    return Produto(
      id: int.tryParse((map['id'] ?? 0).toString()) ?? 0,
      codigo: (map['codigo'] ?? '').toString(),
      nome: (map['nome'] ?? '').toString(),
      descricao: map['descricao']?.toString(),
      categoriaId: int.tryParse(
            (map['categoria_id'] ?? categoriaRelacionada?.id ?? 0).toString(),
          ) ??
          0,
      unidadeSigla: sigla,
      status: map['status'] == null || map['status'] == 1 || map['status'] == true,
      categoria: categoriaRelacionada,
    );
  }

  /// Extrai a sigla da unidade principal (ou da primeira disponível) da lista da API.
  static String? _extrairSiglaUnidadePrincipal(Object? rawUnidades) {
    if (rawUnidades is! List || rawUnidades.isEmpty) return null;

    // Prioriza a unidade marcada como principal; se nenhuma estiver, usa a primeira da lista.
    Map<String, dynamic>? escolhida;
    for (final item in rawUnidades) {
      if (item is Map<String, dynamic>) {
        escolhida ??= item;
        if (item['principal'] == true || item['principal'] == 1) {
          escolhida = item;
          break;
        }
      }
    }

    // A API pode enviar a sigla em `unidade_medida` (snake_case) ou `unidadeMedida` (camelCase).
    final unidadeMedida =
        escolhida?['unidade_medida'] ?? escolhida?['unidadeMedida'];
    if (unidadeMedida is Map<String, dynamic>) {
      return unidadeMedida['sigla']?.toString();
    }
    return escolhida?['sigla']?.toString();
  }
}
