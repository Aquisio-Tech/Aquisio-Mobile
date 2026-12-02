import '../data/codigo_padrao.dart';
import 'sessao.dart';
import 'solicitacao_item.dart';

/// Dados principais da solicitação de produtos na tabela `solicitacao`.
///
/// Permite registro sem conexão usando `idLocal` e `situacaoEnvio`, recebendo
/// `idServidor` e `numero` definitivos quando confirmada pela API.
class Solicitacao {
  final int? idLocal;
  final int? idServidor;

  /// Número oficial gerado pelo servidor após o envio (`null` enquanto aguarda sincronização).
  final int? numero;
  final int? exercicio;
  final int departamentoId;
  final int? solicitanteId;
  final String solicitanteNome;
  final String justificativa;

  /// Status da solicitação (`aberto`, `autorizado`, `em_cotacao`, `concluido`, `cancelado`).
  final String status;
  final DateTime dataAbertura;
  final DateTime? dataAutorizacao;
  final String? autorizadoPor;
  final String? motivoCancelamento;

  /// Estado da sincronização com o servidor (`aguardando_envio`, `sincronizado`, `erro`).
  final String situacaoEnvio;

  /// Itens vinculados à solicitação carregados em memória (`1:N`).
  final List<SolicitacaoItem> itens;

  const Solicitacao({
    this.idLocal,
    this.idServidor,
    this.numero,
    this.exercicio,
    required this.departamentoId,
    this.solicitanteId,
    required this.solicitanteNome,
    required this.justificativa,
    this.status = 'aberto',
    required this.dataAbertura,
    this.dataAutorizacao,
    this.autorizadoPor,
    this.motivoCancelamento,
    this.situacaoEnvio = 'aguardando_envio',
    this.itens = const [],
  });

  /// Código oficial formatado no padrão do servidor (ex.: `SOL20260001`),
  /// ou `null` enquanto aguarda sincronização.
  String? get codigoFormatado => numero != null
      ? CodigoPadrao.documento(
          'SOL',
          numero!,
          exercicio: exercicio,
          dataReferencia: dataAbertura,
        )
      : null;

  /// Enquanto aberta, o solicitante pode editar justificativa e itens.
  bool get podeEditar => status == 'aberto';

  /// Verifica se a solicitação pertence ao usuário autenticado em [sessao].
  bool pertenceAoSolicitante(Sessao sessao) {
    if (solicitanteId != null) { // Prioriza comparação por ID e usa o nome apenas em registros antigos sem ID.
      return solicitanteId == sessao.usuarioId;
    }
    final nomeSol = solicitanteNome.trim().toLowerCase();
    final nomeSessao = sessao.nome.trim().toLowerCase();
    return nomeSol.isNotEmpty && nomeSol == nomeSessao;
  }

  /// Indica se a solicitação aguarda envio ou falhou na última sincronização.
  bool get pendenteSincronizacao => situacaoEnvio != 'sincronizado';

  /// Exige justificativa preenchida, ao menos um item e quantidade maior que zero em todos.
  bool get validaParaSalvar =>
      justificativa.trim().isNotEmpty &&
      itens.isNotEmpty &&
      itens.every((item) => item.quantidade > 0);

  /// Converte para o formato da tabela `solicitacao` no SQLite.
  Map<String, dynamic> toMap() {
    return {
      'id_local': idLocal,
      'id_servidor': idServidor,
      'numero': numero,
      'departamento_id': departamentoId,
      'solicitante_id': solicitanteId,
      'solicitante_nome': solicitanteNome,
      'justificativa': justificativa,
      'status': status,
      'data_abertura': dataAbertura.toIso8601String(),
      'data_autorizacao': dataAutorizacao?.toIso8601String(),
      'autorizado_por': autorizadoPor,
      'motivo_cancelamento': motivoCancelamento,
      'situacao_envio': situacaoEnvio,
    };
  }

  /// Monta os dados principais e os itens em JSON para envio à API.
  Map<String, dynamic> toApiMap({int? usuarioSolicitanteId}) {
    return {
      'departamento_solicitante_id': departamentoId,
      'usuario_solicitante_id': ?usuarioSolicitanteId,
      'justificativa': justificativa.trim(),
      'itens': itens.map((item) => item.toApiMap()).toList(),
    };
  }

  /// Reconstrói a solicitação a partir do SQLite ou do JSON retornado pela API.
  factory Solicitacao.fromMap(
    Map<String, dynamic> map, {
    List<SolicitacaoItem>? itens,
  }) {
    final statusCapa = (map['status'] ?? 'aberto').toString();
    // Aceita objetos aninhados da API (`usuario_solicitante`, `departamento_solicitante`) e colunas diretas do SQLite.
    final rawSolicitante = map['usuario_solicitante'];
    final rawGerente = map['gerente_responsavel'];
    final rawDepartamento = map['departamento_solicitante'] ?? map['departamento'];
    final rawDepartamentoId = map['departamento_id'] ??
        map['departamento_solicitante_id'] ??
        (rawDepartamento is Map<String, dynamic> ? rawDepartamento['id'] : null);
    final rawDataAbertura =
        map['data_abertura'] ?? map['criado_em'] ?? map['created_at'];

    // Ao reconstruir da API, itens sem status próprio herdam o status dos dados principais da solicitação.
    List<SolicitacaoItem> itensCarregados = itens ?? const [];
    if (itens == null && map['itens'] is List) {
      final listaRaw = map['itens'] as List;
      itensCarregados = [
        for (var i = 0; i < listaRaw.length; i++)
          if (listaRaw[i] is Map<String, dynamic>)
            SolicitacaoItem.fromMap(
              listaRaw[i] as Map<String, dynamic>,
              ordemPadrao: i + 1,
              statusPadrao: statusCapa,
            ),
      ];
    }

    // Diferencia o JSON recebido da API (possui `id` sem `id_local`) do registro local do SQLite.
    final veioDaApi = map['id_local'] == null && map['id'] != null;
    final idServidorExtraido = map['id_servidor'] ?? (veioDaApi ? map['id'] : null);
    final rawSolicitanteId =
        map['solicitante_id'] ??
        map['usuario_solicitante_id'] ??
        (rawSolicitante is Map<String, dynamic> ? rawSolicitante['id'] : null);

    return Solicitacao(
      idLocal: map['id_local'] != null
          ? int.tryParse(map['id_local'].toString())
          : null,
      idServidor: idServidorExtraido != null
          ? int.tryParse(idServidorExtraido.toString())
          : null,
      numero: map['numero'] != null
          ? int.tryParse(map['numero'].toString())
          : null,
      exercicio: map['exercicio'] != null
          ? int.tryParse(map['exercicio'].toString())
          : null,
      departamentoId: int.tryParse((rawDepartamentoId ?? 0).toString()) ?? 0,
      solicitanteId: rawSolicitanteId != null
          ? int.tryParse(rawSolicitanteId.toString())
          : null,
      solicitanteNome: (map['solicitante_nome'] ??
              (rawSolicitante is Map<String, dynamic>
                  ? rawSolicitante['nome']
                  : ''))
          .toString(),
      justificativa: (map['justificativa'] ?? '').toString(),
      status: statusCapa,
      dataAbertura: rawDataAbertura != null
          ? (DateTime.tryParse(rawDataAbertura.toString()) ?? DateTime.now())
          : DateTime.now(),
      dataAutorizacao: map['data_autorizacao'] != null
          ? DateTime.tryParse(map['data_autorizacao'].toString())
          : null,
      autorizadoPor: (map['autorizado_por'] ??
              (rawGerente is Map<String, dynamic> ? rawGerente['nome'] : null))
          ?.toString(),
      motivoCancelamento: map['motivo_cancelamento']?.toString(),
      situacaoEnvio: (map['situacao_envio'] ??
              (veioDaApi ? 'sincronizado' : 'aguardando_envio'))
          .toString(),
      itens: itensCarregados,
    );
  }
}
