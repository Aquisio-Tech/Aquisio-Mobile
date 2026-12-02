import 'dart:convert';

/// Usuário autenticado e contexto de trabalho ativo na tabela `sessao`.
///
/// O token de acesso não fica nesta tabela: é mantido em arquivo privado do app (`TokenStorage`).
class Sessao {
  final int usuarioId;
  final String nome;
  final String email;

  /// Perfil de acesso (`usuario`, `gerente`, `comprador`, `cadastrador`, `contabilidade`, `administrador`, `superadmin`).
  final String perfil;

  /// Permissões ativas do perfil (gravadas como JSON na coluna `permissoes`).
  final List<String> permissoes;

  /// Contexto da empresa e do estabelecimento ativos enviado nos cabeçalhos da API.
  final int? empresaId;
  final int? departamentoId;
  final String? departamentoNome;
  final String? departamentoCodigo;
  final int? estabelecimentoId;
  final String? estabelecimentoNome;
  final DateTime? ultimaSincronizacao;

  const Sessao({
    required this.usuarioId,
    required this.nome,
    required this.email,
    required this.perfil,
    this.permissoes = const [],
    this.empresaId,
    this.departamentoId,
    this.departamentoNome,
    this.departamentoCodigo,
    this.estabelecimentoId,
    this.estabelecimentoNome,
    this.ultimaSincronizacao,
  });

  /// Verifica se a sessão contém determinada permissão.
  bool temPermissao(String permissao) => permissoes.contains(permissao);

  /// Libera a autorização de solicitações para gerentes de departamento e administradores.
  bool get podeAutorizarSolicitacoes =>
      temPermissao('solicitacoes.authorize') ||
      perfil == 'gerente' ||
      perfil == 'administrador' ||
      perfil == 'superadmin';

  /// Libera a autorização de ordens de compra para gerentes de compras e administradores.
  bool get podeAutorizarOrdensCompra {
    if (perfil == 'administrador' || perfil == 'superadmin') return true;
    final codigo = departamentoCodigo?.trim().toLowerCase();
    final nomeDepto = departamentoNome?.trim().toLowerCase();
    // Quando o usuário não possui departamento vinculado, assume contexto compatível com Compras.
    final ehCompras =
        codigo == 'compras' ||
        codigo == 'com' ||
        (nomeDepto != null && nomeDepto.contains('compras')) ||
        (codigo == null && nomeDepto == null);
    return (temPermissao('ordens.authorize') || perfil == 'gerente') &&
        ehCompras;
  }

  /// Compradores, gerentes de compras, administradores e superadmin visualizam ordens de compra.
  bool get visualizaOrdensCompra {
    if (podeAutorizarOrdensCompra) return true;
    if (perfil == 'comprador') return true;
    final codigo = departamentoCodigo?.trim().toLowerCase();
    final nomeDepto = departamentoNome?.trim().toLowerCase();
    return codigo == 'compras' || codigo == 'com' || nomeDepto == 'compras';
  }

  /// Compradores, administradores e o setor de compras visualizam solicitações de todos os departamentos.
  bool get visualizaTodasSolicitacoes {
    if (perfil == 'administrador' ||
        perfil == 'superadmin' ||
        perfil == 'comprador') {
      return true;
    }
    // Setores transversais (Compras e TI) também enxergam solicitações de outros departamentos.
    final codigo = departamentoCodigo?.trim().toLowerCase();
    final nomeDepto = departamentoNome?.trim().toLowerCase();
    return codigo == 'compras' ||
        codigo == 'com' ||
        codigo == 'ti' ||
        nomeDepto == 'compras';
  }

  /// Converte para o formato da tabela `sessao` no SQLite.
  Map<String, dynamic> toMap() {
    return {
      'usuario_id': usuarioId,
      'nome': nome,
      'email': email,
      'perfil': perfil,
      // Lista de permissões é salva como texto JSON para evitar criar tabela auxiliar.
      'permissoes': jsonEncode(permissoes),
      'empresa_id': empresaId,
      'departamento_id': departamentoId,
      'departamento_nome': departamentoNome,
      'departamento_codigo': departamentoCodigo,
      'estabelecimento_id': estabelecimentoId,
      'estabelecimento_nome': estabelecimentoNome,
      'ultima_sincronizacao': ultimaSincronizacao?.toIso8601String(),
    };
  }

  /// Reconstrói a sessão a partir do SQLite ou do JSON de autenticação da API.
  factory Sessao.fromMap(Map<String, dynamic> map) {
    // A API pode aninhar os dados dentro de `usuario` e `departamento`; no SQLite vêm diretos na raiz.
    final rawUsuario = map['usuario'];
    final dadosUsuario = rawUsuario is Map<String, dynamic> ? rawUsuario : map;
    final rawDepto = dadosUsuario['departamento'];
    final depto = rawDepto is Map<String, dynamic> ? rawDepto : null;

    return Sessao(
      usuarioId: int.parse(
        (dadosUsuario['usuario_id'] ?? dadosUsuario['id']).toString(),
      ),
      nome: (dadosUsuario['nome'] ?? '').toString(),
      email: (dadosUsuario['email'] ?? '').toString(),
      perfil: (dadosUsuario['perfil'] ?? 'usuario').toString(),
      // Aceita três chaves possíveis conforme a origem (SQLite, API v1 ou lista de permissões efetivas).
      permissoes: _lerPermissoes(
        map['permissoes'] ??
            map['permissions'] ??
            dadosUsuario['permissoes_efetivas'],
      ),
      empresaId: _lerIntOpcional(dadosUsuario['empresa_id']),
      departamentoId: _lerIntOpcional(
        dadosUsuario['departamento_id'] ?? depto?['id'],
      ),
      departamentoNome:
          (dadosUsuario['departamento_nome'] ?? depto?['nome'])?.toString(),
      departamentoCodigo:
          (dadosUsuario['departamento_codigo'] ?? depto?['codigo'])?.toString(),
      estabelecimentoId: _lerIntOpcional(
        map['estabelecimento_id'] ?? dadosUsuario['estabelecimento_id'],
      ),
      estabelecimentoNome: (map['estabelecimento_nome'] ??
              dadosUsuario['estabelecimento_nome'])
          ?.toString(),
      ultimaSincronizacao: map['ultima_sincronizacao'] != null
          ? DateTime.tryParse(map['ultima_sincronizacao'].toString())
          : null,
    );
  }

  /// Converte inteiros opcionais vindos como `int` ou texto do JSON ou do SQLite.
  static int? _lerIntOpcional(Object? valor) {
    if (valor == null) return null;
    return int.tryParse(valor.toString());
  }

  /// Converte permissões vindas como lista da API ou texto JSON salvo no SQLite.
  static List<String> _lerPermissoes(Object? raw) {
    if (raw is List) {
      return raw.map((item) => item.toString()).toList();
    }
    if (raw is String && raw.trim().isNotEmpty) {
      final decodificado = jsonDecode(raw);
      if (decodificado is List) {
        return decodificado.map((item) => item.toString()).toList();
      }
    }
    return const [];
  }
}
