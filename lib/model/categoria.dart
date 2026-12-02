/// Categoria do catálogo de produtos na tabela `categoria`, usada no filtro da busca.
class Categoria {
  final int id;
  final String nome;

  /// Indica se a categoria está ativa (`true`) ou inativa (`false`).
  final bool status;

  const Categoria({
    required this.id,
    required this.nome,
    this.status = true,
  });

  /// Converte para o formato da tabela `categoria` no SQLite (`1` = ativo, `0` = inativo).
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'nome': nome,
      'status': status ? 1 : 0,
    };
  }

  /// Reconstrói a categoria a partir do SQLite ou do JSON retornado pela API.
  factory Categoria.fromMap(Map<String, dynamic> map) {
    return Categoria(
      id: int.parse(map['id'].toString()),
      nome: (map['nome'] ?? '').toString(),
      // Assume ativa por padrão quando o campo `status` vier ausente no JSON recebido.
      status: map['status'] == null || map['status'] == 1 || map['status'] == true,
    );
  }
}
