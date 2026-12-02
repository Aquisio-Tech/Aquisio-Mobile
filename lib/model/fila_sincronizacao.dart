import 'dart:convert';

/// Operação feita sem internet aguardando envio na tabela `fila_sincronizacao`.
///
/// Processada em ordem de criação (FIFO) assim que a conexão volta, antes de
/// atualizar os dados locais com os do servidor.
class FilaSincronizacao {
  final int? id;

  /// Tipo da operação pendente (`criar`, `atualizar`, `cancelar`, `marcar_lida`, `marcar_todas_lidas`).
  final String operacao;

  /// Entidade alvo da operação (`solicitacao` ou `notificacao`).
  final String entidade;

  /// Identificador do registro afetado (`id_local` em solicitações ou `id` em notificações).
  final int registroId;

  /// Dados em JSON que serão enviados à API na sincronização.
  final Map<String, dynamic> dados;
  final int tentativas;
  final String? ultimoErro;
  final DateTime criadoEm;

  const FilaSincronizacao({
    this.id,
    required this.operacao,
    required this.entidade,
    required this.registroId,
    this.dados = const {},
    this.tentativas = 0,
    this.ultimoErro,
    required this.criadoEm,
  });

  /// Converte para o formato da tabela `fila_sincronizacao` no SQLite.
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'operacao': operacao,
      'entidade': entidade,
      'registro_id': registroId,
      // Serializa os dados da operação como JSON na coluna `dados`.
      'dados': jsonEncode(dados),
      'tentativas': tentativas,
      'ultimo_erro': ultimoErro,
      'criado_em': criadoEm.toIso8601String(),
    };
  }

  /// Reconstrói o registro da fila a partir da tabela `fila_sincronizacao` no SQLite.
  factory FilaSincronizacao.fromMap(Map<String, dynamic> map) {
    // Aceita `dados` já decodificados em memória ou texto JSON salvo no SQLite.
    Map<String, dynamic> payload = const {};
    final rawDados = map['dados'];
    if (rawDados is Map<String, dynamic>) {
      payload = rawDados;
    } else if (rawDados is String && rawDados.trim().isNotEmpty) {
      final decodificado = jsonDecode(rawDados);
      if (decodificado is Map<String, dynamic>) {
        payload = decodificado;
      }
    }

    return FilaSincronizacao(
      id: map['id'] != null ? int.tryParse(map['id'].toString()) : null,
      operacao: (map['operacao'] ?? 'criar').toString(),
      entidade: (map['entidade'] ?? 'solicitacao').toString(),
      registroId: int.parse(map['registro_id'].toString()),
      dados: payload,
      tentativas: map['tentativas'] != null
          ? int.parse(map['tentativas'].toString())
          : 0,
      ultimoErro: map['ultimo_erro']?.toString(),
      criadoEm: DateTime.parse(map['criado_em'].toString()),
    );
  }
}
