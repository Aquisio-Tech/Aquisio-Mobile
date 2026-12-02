/// Registro da central de notificações do usuário na tabela `notificacao`.
///
/// Permite abrir diretamente a solicitação ou a ordem de compra relacionada
/// a partir do detalhe do aviso.
class Notificacao {
  // Expressões regulares usadas quando a API não envia `referencia_id` explícito.
  static final RegExp _padraoNumero = RegExp(r'#(\d+)');
  static final RegExp _padraoCodigoDoc = RegExp(
    r'(?:SOL|OC)(?:-\d{4}-|\d{4}|\s*)(\d+)',
    caseSensitive: false,
  );

  final int id;
  final String assunto;
  final String mensagem;

  /// Categoria do aviso (`solicitacao`, `cotacao`, `ordem`, `nota`, `alerta`, `sistema`).
  final String categoria;
  final bool lida;
  final DateTime data;
  final DateTime? dataLeitura;

  /// Tipo do documento vinculado para navegação direta (`solicitacao` ou `ordem_compra`).
  final String? referenciaTipo;

  /// Identificador do documento vinculado, quando informado.
  final int? referenciaId;

  /// Identificador do usuário destinatário da notificação, quando informado.
  final int? destinatarioId;

  const Notificacao({
    required this.id,
    required this.assunto,
    required this.mensagem,
    this.categoria = 'sistema',
    this.lida = false,
    required this.data,
    this.dataLeitura,
    this.referenciaTipo,
    this.referenciaId,
    this.destinatarioId,
  });

  /// Extrai o número do documento mencionado no texto (ex.: `#24` ou `OC-2026-002`).
  int? get numeroDocumentoNoTexto {
    final match =
        _padraoNumero.firstMatch(assunto) ??
        _padraoNumero.firstMatch(mensagem) ??
        _padraoCodigoDoc.firstMatch(assunto) ??
        _padraoCodigoDoc.firstMatch(mensagem);
    return match != null ? int.tryParse(match.group(1)!) : null;
  }

  /// Converte para o formato da tabela `notificacao` no SQLite (`1` = lida, `0` = não lida).
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'assunto': assunto,
      'mensagem': mensagem,
      'categoria': categoria,
      'lida': lida ? 1 : 0,
      'data': data.toIso8601String(),
      'data_leitura': dataLeitura?.toIso8601String(),
      'referencia_tipo': referenciaTipo,
      'referencia_id': referenciaId,
      'destinatario_id': destinatarioId,
    };
  }

  /// Reconstrói a notificação a partir do SQLite ou do JSON retornado pela API.
  factory Notificacao.fromMap(Map<String, dynamic> map) {
    final cat = (map['categoria'] ?? 'sistema').toString();
    // Deduz o tipo de navegação pela categoria quando `referencia_tipo` não vier explícito.
    final refExplicita = map['referencia_tipo']?.toString();
    final refTipo = refExplicita ??
        (cat == 'solicitacao'
            ? 'solicitacao'
            : (cat == 'ordem' ? 'ordem_compra' : null));

    // Aceita campos em português (SQLite e API local) ou inglês (`read`, `title`, `body`, `user_id`).
    final rawLida = map['lida'] ?? map['read'];

    return Notificacao(
      id: int.parse(map['id'].toString()),
      assunto: (map['assunto'] ?? map['title'] ?? '').toString(),
      mensagem: (map['mensagem'] ?? map['body'] ?? '').toString(),
      categoria: cat,
      lida: rawLida == 1 || rawLida == true,
      data: map['data'] != null || map['criado_em'] != null
          ? DateTime.parse((map['data'] ?? map['criado_em']).toString())
          : DateTime.now(),
      dataLeitura: map['data_leitura'] != null
          ? DateTime.tryParse(map['data_leitura'].toString())
          : null,
      referenciaTipo: refTipo,
      referenciaId: map['referencia_id'] != null
          ? int.tryParse(map['referencia_id'].toString())
          : null,
      destinatarioId: (map['destinatario_id'] ??
                  map['usuario_id'] ??
                  map['user_id']) !=
              null
          ? int.tryParse(
              (map['destinatario_id'] ??
                      map['usuario_id'] ??
                      map['user_id'])
                  .toString(),
            )
          : null,
    );
  }
}
