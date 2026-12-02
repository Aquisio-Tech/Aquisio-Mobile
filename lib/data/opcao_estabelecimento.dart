/// Unidade empresarial (matriz ou filial) vinculada ao usuário autenticado.
class OpcaoEstabelecimento {
  /// Identificador da unidade no servidor.
  final int id;

  /// Código interno da unidade (ex.: `001`).
  final String codigo;

  /// Razão social ou nome fantasia da unidade.
  final String nome;

  /// CNPJ formatado para exibição.
  final String cnpj;

  /// Cidade e UF formatadas ou rótulo padrão (`Unidade Matriz` / `Unidade Filial`).
  final String cidadeUf;

  /// Indica se esta unidade é a matriz da empresa.
  final bool matriz;

  const OpcaoEstabelecimento({
    required this.id,
    required this.codigo,
    required this.nome,
    required this.cnpj,
    required this.cidadeUf,
    this.matriz = false,
  });

  /// Nome formatado com código da unidade (ex.: `001 — Matriz`).
  String get nomeFormatado => '$codigo — $nome';

  /// Constrói a unidade a partir do JSON retornado por `/api/auth/contextos` ou `/api/estabelecimentos`.
  factory OpcaoEstabelecimento.fromMap(Map<String, dynamic> map) {
    final id = int.tryParse((map['id'] ?? '0').toString()) ?? 0;
    final codigo = (map['codigo'] ?? id.toString().padLeft(3, '0')).toString();
    final nome = (map['nome'] ?? 'Não informado').toString();
    final matriz = map['matriz'] == true || map['matriz'] == 1;
    final cnpjFormatado = _formatarCnpj((map['cnpj'] ?? '').toString());

    // Cidade e UF podem vir aninhadas em `endereco` ou diretamente na raiz do JSON.
    final rawEndereco = map['endereco'];
    final endereco = rawEndereco is Map<String, dynamic> ? rawEndereco : null;
    final cidade = (endereco?['cidade'] ?? map['cidade'] ?? '')
        .toString()
        .trim();
    final estado = (endereco?['estado'] ?? map['estado'] ?? '')
        .toString()
        .trim();

    String cidadeUf;
    if (cidade.isNotEmpty && estado.isNotEmpty) {
      cidadeUf = '$cidade - $estado';
    } else if (cidade.isNotEmpty) {
      cidadeUf = cidade;
    } else if (estado.isNotEmpty) {
      cidadeUf = estado;
    } else {
      cidadeUf = matriz ? 'Unidade Matriz' : 'Unidade Filial';
    }

    return OpcaoEstabelecimento(
      id: id,
      codigo: codigo,
      nome: nome,
      cnpj: cnpjFormatado,
      cidadeUf: cidadeUf,
      matriz: matriz,
    );
  }

  /// Formata o CNPJ com pontuação padrão ou usa valor padrão quando inválido.
  static String _formatarCnpj(String valor) {
    final digitos = valor.replaceAll(RegExp(r'\D'), '');
    if (digitos.length != 14) {
      return valor.isEmpty ? '00.000.000/0001-91' : valor;
    }
    return '${digitos.substring(0, 2)}.${digitos.substring(2, 5)}.${digitos.substring(5, 8)}/${digitos.substring(8, 12)}-${digitos.substring(12, 14)}';
  }
}
