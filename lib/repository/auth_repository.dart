import 'dart:io';

import '../data/auth_api_client.dart';
import '../data/token_storage.dart';
import '../model/sessao.dart';
import '../telas/estabelecimento/tela_selecao_estabelecimento.dart';
import '../telas/produtos/tela_busca_produtos.dart';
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

  /// Autentica o usuário na API (`POST /api/auth/login`) e carrega seus estabelecimentos (`GET /api/auth/contextos`).
  Future<ResultadoAutenticacao> login({
    required String email,
    required String senha,
    bool manterConectado = false,
    List<OpcaoEstabelecimento> estabelecimentosPadrao =
        OpcaoEstabelecimento.padrao,
  }) async {
    final emailNormalizado = email.trim().toLowerCase();

    if (_modoTesteOffline) {
      await Future<void>.delayed(const Duration(milliseconds: 500));
      final sessaoSimulada = _montarSessaoOffline(emailNormalizado);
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
      '/auth/login',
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
          '/auth/contextos',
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
        // Caso o usuário ainda não possua contexto configurado, segue com a sessão base.
      }
    }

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
  Future<Sessao> selecionarEstabelecimento({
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
        // Os cabeçalhos X-Empresa-Id e X-Estabelecimento-Id continuam garantindo o escopo por requisição.
      }
    }

    final atualizada = Sessao(
      usuarioId: sessao.usuarioId,
      nome: sessao.nome,
      email: sessao.email,
      perfil: sessao.perfil,
      permissoes: sessao.permissoes,
      empresaId: sessao.empresaId ?? 1,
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

  /// Restaura a sessão ativa salva no aparelho (TokenStorage ou SQLite) para reabrir sem login.
  Future<Sessao?> restaurarSessaoAtiva() async {
    final salvaStorage = await _storage.restaurarSessaoSalva();
    if (salvaStorage != null) return salvaStorage;
    if (_modoTesteOffline) return null;
    try {
      final salvaSqlite = await _sessaoRepository?.obterAtiva();
      if (salvaSqlite != null) {
        await _storage.atualizarSessao(salvaSqlite);
      }
      return salvaSqlite;
    } catch (_) {
      return null;
    }
  }

  /// Revoga o token ativo no servidor (`POST /api/auth/logout`) e limpa os dados locais.
  Future<void> logout() async {
    if (!_modoTesteOffline &&
        _storage.token != null &&
        _storage.token!.isNotEmpty) {
      try {
        await _api.post('/auth/logout');
      } catch (_) {}
    }
    CatalogoProdutosPadrao.limparCache();
    await _storage.limpar();
    try {
      await _sessaoRepository?.limpar();
    } catch (_) {}
    try {
      await AquisioRepository.instance.limparDadosLocais();
    } catch (_) {}
  }

  Future<void> _persistirSessaoLocal(Sessao sessao) async {
    try {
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

  static _ContextoExtraido _extrairContextos(
    Map<String, dynamic> json, {
    int? empresaIdPreferencial,
  }) {
    final empresasRaw = json['data'];
    final contextoRaw = json['contexto'];
    final contexto = contextoRaw is Map<String, dynamic> ? contextoRaw : null;

    int? empresaId = _lerInt(contexto?['empresa_id']) ?? empresaIdPreferencial;
    final estabContexto = contexto?['estabelecimento'];
    int? estabId = _lerInt(contexto?['estabelecimento_id']);
    String? estabNome;

    if (estabContexto is Map<String, dynamic>) {
      final op = OpcaoEstabelecimento.fromMap(estabContexto);
      estabId ??= op.id;
      estabNome = op.nomeFormatado;
    }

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
          empresaEscolhida ??= item;
        }
      }

      if (empresaEscolhida != null) {
        empresaId ??= _lerInt(empresaEscolhida['id']);
        final rawEstabs = empresaEscolhida['estabelecimentos'];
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

  static int? _lerInt(Object? valor) {
    if (valor == null) return null;
    return int.tryParse(valor.toString());
  }

  Sessao _montarSessaoOffline(String email) {
    final prefixo = email.split('@').first;
    final partes = prefixo
        .split(RegExp(r'[._-]+'))
        .where((p) => p.isNotEmpty)
        .toList();
    final nomeFormatado = partes.isEmpty
        ? 'Usuário AQUISIO'
        : partes
              .map(
                (p) => '${p[0].toUpperCase()}${p.substring(1).toLowerCase()}',
              )
              .join(' ');

    final ehGerenteCompras =
        email.contains('compras') || email.contains('diretor');
    final ehGerente = ehGerenteCompras || email.contains('gerente');

    final permissoes = <String>[
      'solicitacoes.view',
      'solicitacoes.create',
      if (ehGerente) 'solicitacoes.authorize',
      if (ehGerenteCompras) 'ordens.authorize',
    ];

    return Sessao(
      usuarioId: 1,
      nome: nomeFormatado,
      email: email,
      perfil: ehGerente ? 'gerente' : 'funcionario',
      permissoes: permissoes,
      empresaId: 1,
      departamentoId: ehGerenteCompras ? 10 : 1,
      departamentoNome: ehGerenteCompras ? 'Compras & Suprimentos' : 'TI',
      departamentoCodigo: ehGerenteCompras ? 'compras' : 'ti',
      ultimaSincronizacao: DateTime.now(),
    );
  }
}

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
