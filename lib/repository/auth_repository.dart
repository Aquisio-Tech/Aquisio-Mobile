import 'dart:io';

import '../data/auth_api_client.dart';
import '../data/notificacao_sistema_service.dart';
import '../data/token_storage.dart';
import '../model/sessao.dart';
import '../data/catalogo_produtos_padrao.dart';
import '../data/opcao_estabelecimento.dart';
import 'aquisio_repository.dart';
import 'sessao_repository.dart';

/// Resultado completo do login com a sessão autenticada e as unidades disponíveis.
class ResultadoAutenticacao {
  final Sessao sessao;
  final List<OpcaoEstabelecimento> estabelecimentos;
  final String? token;

  const ResultadoAutenticacao({
    required this.sessao,
    required this.estabelecimentos,
    this.token,
  });
}

/// Repositório responsável pela autenticação, contexto de estabelecimento e senhas.
class AuthRepository {
  AuthRepository({
    AuthApiClient? apiClient,
    TokenStorage? tokenStorage,
    SessaoRepository? sessaoRepository,
    bool? modoTesteOffline,
    this.montarSessaoOffline,
  }) : _api = apiClient ?? AuthApiClient(),
       _storage = tokenStorage ?? TokenStorage.instance,
       _sessaoRepository =
           sessaoRepository ??
           (Platform.environment.containsKey('FLUTTER_TEST')
               ? null
               : SessaoRepository()),
       _modoTesteOffline =
           modoTesteOffline ??
           (apiClient == null &&
               Platform.environment.containsKey('FLUTTER_TEST'));

  static AuthRepository instance = AuthRepository();

  final AuthApiClient _api;
  final TokenStorage _storage;
  final SessaoRepository? _sessaoRepository;
  final bool _modoTesteOffline;

  /// Fábrica de sessão simulada, usada apenas pelos testes automatizados
  /// (o app real sempre autentica na API).
  final Sessao Function(String email)? montarSessaoOffline;

  /// Autentica o usuário na API (`POST /api/auth/login`) e carrega seus estabelecimentos (`GET /api/auth/contextos`).
  Future<ResultadoAutenticacao> login({
    required String email,
    required String senha,
    bool manterConectado = false,
    List<OpcaoEstabelecimento> estabelecimentosPadrao = const [],
  }) async {
    final emailNormalizado = email.trim().toLowerCase();

    if (_modoTesteOffline) {
      final construtor = montarSessaoOffline;
      if (construtor == null) {
        throw StateError(
          'Modo de teste offline exige a fábrica montarSessaoOffline.',
        );
      }
      await Future<void>.delayed(const Duration(milliseconds: 500));
      final sessaoSimulada = construtor(emailNormalizado);
      await _storage.salvar(
        token: 'test-token',
        sessao: sessaoSimulada,
        manterConectado: manterConectado,
      );
      return ResultadoAutenticacao(
        sessao: sessaoSimulada,
        estabelecimentos: estabelecimentosPadrao,
        token: 'test-token',
      );
    }

    final respostaLogin = await _api.post(
      '/auth/login', // Autentica usuário e senha e retorna o token de acesso e o perfil
      body: {
        'email': emailNormalizado,
        'senha': senha,
      },
    );

    final token = respostaLogin['token']?.toString();
    var sessaoBase = Sessao.fromMap({
      ...respostaLogin,
      'ultima_sincronizacao': DateTime.now().toIso8601String(),
    });

    var estabelecimentos = <OpcaoEstabelecimento>[];
    int? empresaIdContexto = sessaoBase.empresaId;
    int? estabIdContexto = sessaoBase.estabelecimentoId;
    String? estabNomeContexto = sessaoBase.estabelecimentoNome;

    if (token != null && token.isNotEmpty) {
      try {
        final respostaContextos = await _api.get(
          '/auth/contextos', // Carrega empresas e estabelecimentos disponíveis
          token: token,
        );
        final extraido = _extrairContextos(
          respostaContextos,
          empresaIdPreferencial: sessaoBase.empresaId,
        );
        estabelecimentos = extraido.estabelecimentos;
        empresaIdContexto = extraido.empresaId ?? empresaIdContexto;
        estabIdContexto = extraido.estabelecimentoId ?? estabIdContexto;
        estabNomeContexto = extraido.estabelecimentoNome ?? estabNomeContexto;
      } catch (_) {
        // Caso o usuário ainda não possua unidade configurada, segue com a sessão base.
      }
    }

    // Quando o usuário possui apenas uma unidade, define-a automaticamente como inicial.
    if (estabelecimentos.length == 1) {
      final unico = estabelecimentos.first;
      estabIdContexto = unico.id;
      estabNomeContexto = unico.nomeFormatado;
    }

    final sessaoFinal = Sessao(
      usuarioId: sessaoBase.usuarioId,
      nome: sessaoBase.nome,
      email: sessaoBase.email,
      perfil: sessaoBase.perfil,
      permissoes: sessaoBase.permissoes,
      empresaId: empresaIdContexto,
      departamentoId: sessaoBase.departamentoId,
      departamentoNome: sessaoBase.departamentoNome,
      departamentoCodigo: sessaoBase.departamentoCodigo,
      estabelecimentoId: estabIdContexto,
      estabelecimentoNome: estabNomeContexto,
      ultimaSincronizacao: sessaoBase.ultimaSincronizacao ?? DateTime.now(),
    );

    // Salva o token em memória/disco (se "Lembrar-me") e grava cópia na tabela sessao do SQLite.
    await _storage.salvar(
      token: token,
      sessao: sessaoFinal,
      manterConectado: manterConectado,
    );
    await _persistirSessaoLocal(sessaoFinal);

    return ResultadoAutenticacao(
      sessao: sessaoFinal,
      estabelecimentos: estabelecimentos,
      token: token,
    );
  }

  /// Registra o estabelecimento ativo na API (`POST /api/auth/contexto`) e atualiza a sessão local.
  Future<Sessao> selecionarEstabelecimento({ // Atualiza a unidade ativa na API e na sessão local
    required Sessao sessao,
    required OpcaoEstabelecimento estabelecimento,
  }) async {
    if (_modoTesteOffline) {
      await Future<void>.delayed(const Duration(milliseconds: 350));
    } else if (_storage.token != null &&
        _storage.token!.isNotEmpty &&
        sessao.empresaId != null) {
      try {
        await _api.post(
          '/auth/contexto',
          empresaId: sessao.empresaId,
          estabelecimentoId: estabelecimento.id,
          body: {
            'empresa_id': sessao.empresaId,
            'estabelecimento_id': estabelecimento.id,
          },
        );
      } catch (_) {
        // Os cabeçalhos X-Empresa-Id e X-Estabelecimento-Id continuam garantindo a unidade em cada requisição.
      }
    }

    final atualizada = Sessao(
      usuarioId: sessao.usuarioId,
      nome: sessao.nome,
      email: sessao.email,
      perfil: sessao.perfil,
      permissoes: sessao.permissoes,
      empresaId: sessao.empresaId,
      departamentoId: sessao.departamentoId,
      departamentoNome: sessao.departamentoNome,
      departamentoCodigo: sessao.departamentoCodigo,
      estabelecimentoId: estabelecimento.id,
      estabelecimentoNome: estabelecimento.nomeFormatado,
      ultimaSincronizacao: DateTime.now(),
    );

    await _storage.atualizarSessao(atualizada);
    await _persistirSessaoLocal(atualizada);
    return atualizada;
  }

  /// Solicita envio do e-mail de recuperação de senha (`POST /api/auth/esqueci-senha`).
  Future<void> solicitarRecuperacaoSenha(String email) async {
    if (_modoTesteOffline) {
      await Future<void>.delayed(const Duration(milliseconds: 500));
      return;
    }

    await _api.post(
      '/auth/esqueci-senha',
      body: {'email': email.trim().toLowerCase()},
    );
  }

  /// Redefine a senha utilizando o token recebido por e-mail (`POST /api/auth/redefinir-senha`).
  Future<void> redefinirSenha({
    required String token,
    required String novaSenha,
    required String confirmacao,
  }) async {
    if (_modoTesteOffline) {
      await Future<void>.delayed(const Duration(milliseconds: 600));
      return;
    }

    await _api.post(
      '/auth/redefinir-senha',
      body: {
        'token': token.trim(),
        'senha': novaSenha,
        'senha_confirmacao': confirmacao,
      },
    );
  }

  /// Altera a senha do usuário autenticado (`POST /api/auth/alterar-senha`).
  Future<void> alterarSenha({
    required String senhaAtual,
    required String novaSenha,
    required String confirmacao,
  }) async {
    if (_modoTesteOffline) {
      await Future<void>.delayed(const Duration(milliseconds: 600));
      return;
    }

    await _api.post(
      '/auth/alterar-senha',
      body: {
        'senha_atual': senhaAtual,
        'nova_senha': novaSenha,
        'nova_senha_confirmacao': confirmacao,
      },
    );
  }

  /// Restaura a sessão ativa apenas se houver token de acesso válido salvo no aparelho.
  Future<Sessao?> restaurarSessaoAtiva() async {
    return _storage.restaurarSessaoSalva();
  }

  /// Limpa apenas as credenciais expiradas mantendo rascunhos e fila offline no SQLite.
  Future<void> invalidarSessaoExpirada() async {
    await _storage.limpar();
    try {
      await _sessaoRepository?.limpar();
    } catch (_) {}
  }

  /// Revoga o token ativo no servidor (`POST /api/auth/logout`) e limpa os dados locais.
  Future<void> logout() async {
    // Tenta invalidar o token no servidor, mas sempre limpa os dados locais mesmo sem rede.
    if (!_modoTesteOffline &&
        _storage.token != null &&
        _storage.token!.isNotEmpty) {
      try {
        await _api.post('/auth/logout');
      } catch (_) {}
    }
    // Limpa o cache em memória, cancela inscrições de notificações push e apaga token e SQLite.
    CatalogoProdutosPadrao.limparCache();
    await NotificacaoSistemaService.instance.encerrarSessaoUsuario();
    // Remove armazenamento seguro, registro da tabela `sessao` e demais dados locais.
    await _storage.limpar();
    try {
      await _sessaoRepository?.limpar();
    } catch (_) {}
    try {
      await AquisioRepository.instance.limparDadosLocais();
    } catch (_) {}
  }

  /// Salva cópia local da sessão na tabela `sessao` do SQLite ignorando falhas em ambiente de teste.
  Future<void> _persistirSessaoLocal(Sessao sessao) async {
    try {
      // Salva cópia local da sessão no banco para restauração e envio nos cabeçalhos HTTP.
      await _sessaoRepository?.salvar(sessao);
    } catch (_) {}
  }

  /// Extrai a lista de estabelecimentos da empresa ativa a partir do JSON
  /// retornado por `GET /api/auth/contextos`.
  static List<OpcaoEstabelecimento> extrairEstabelecimentosDeContextos(
    Map<String, dynamic> json, {
    int? empresaIdPreferencial,
  }) {
    return _extrairContextos(
      json,
      empresaIdPreferencial: empresaIdPreferencial,
    ).estabelecimentos;
  }

  // Resolve a empresa ativa e a lista de estabelecimentos a partir de `/auth/contextos`.
  static _ContextoExtraido _extrairContextos(
    Map<String, dynamic> json, {
    int? empresaIdPreferencial,
  }) {
    // Extrai a lista de empresas autorizadas (`data`) e o bloco `contexto` atual.
    final empresasRaw = json['data'];
    final contextoRaw = json['contexto'];
    final contexto = contextoRaw is Map<String, dynamic> ? contextoRaw : null;

    // Prioriza a empresa devolvida no contexto do servidor; se ausente, usa a preferência local.
    int? empresaId = _lerInt(contexto?['empresa_id']) ?? empresaIdPreferencial;
    final estabContexto = contexto?['estabelecimento'];
    int? estabId = _lerInt(contexto?['estabelecimento_id']);
    String? estabNome;

    // Quando o objeto `estabelecimento` vem preenchido, obtém o ID e o nome formatado.
    if (estabContexto is Map<String, dynamic>) {
      final op = OpcaoEstabelecimento.fromMap(estabContexto);
      estabId ??= op.id;
      estabNome = op.nomeFormatado;
    }

    // Localiza a empresa ativa dentro das empresas acessíveis ao usuário e extrai suas unidades.
    final listaEstab = <OpcaoEstabelecimento>[];
    if (empresasRaw is List && empresasRaw.isNotEmpty) {
      Map<String, dynamic>? empresaEscolhida;
      for (final item in empresasRaw) {
        if (item is Map<String, dynamic>) {
          final id = _lerInt(item['id']);
          if (empresaId != null && id == empresaId) {
            empresaEscolhida = item;
            break;
          }
          // Usa a primeira empresa disponível se `empresaId` ainda não estiver definido.
          empresaEscolhida ??= item;
        }
      }

      if (empresaEscolhida != null) {
        empresaId ??= _lerInt(empresaEscolhida['id']);
        final rawEstabs = empresaEscolhida['estabelecimentos'];
        // Converte cada estabelecimento permitido da empresa em `OpcaoEstabelecimento`.
        if (rawEstabs is List) {
          for (final item in rawEstabs) {
            if (item is Map<String, dynamic>) {
              listaEstab.add(OpcaoEstabelecimento.fromMap(item));
            }
          }
        }
      }
    }

    return _ContextoExtraido(
      empresaId: empresaId,
      estabelecimentoId: estabId,
      estabelecimentoNome: estabNome,
      estabelecimentos: listaEstab,
    );
  }

  /// Converte valores numéricos ou em texto do JSON para `int?`.
  static int? _lerInt(Object? valor) {
    if (valor == null) return null;
    return int.tryParse(valor.toString());
  }
}

/// Resultado interno da leitura de `/auth/contextos` com unidade ativa e estabelecimentos permitidos.
class _ContextoExtraido {
  final int? empresaId;
  final int? estabelecimentoId;
  final String? estabelecimentoNome;
  final List<OpcaoEstabelecimento> estabelecimentos;

  const _ContextoExtraido({
    this.empresaId,
    this.estabelecimentoId,
    this.estabelecimentoNome,
    this.estabelecimentos = const [],
  });
}
