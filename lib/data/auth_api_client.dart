import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'api_config.dart';
import 'token_storage.dart';

/// Exceção lançada nas respostas de erro ou falha de conexão com a API.
class AuthApiException implements Exception {
  final int? statusCode;
  final String message;
  final bool bloqueado;
  final int? tentativasRestantes;
  final Map<String, List<String>> errors;
  final bool semConexao;

  /// `true` quando o servidor foi alcançado mas demorou demais para responder
  /// (lentidão do servidor, e não falta de internet).
  final bool porTimeout;

  const AuthApiException({
    required this.message,
    this.statusCode,
    this.bloqueado = false,
    this.tentativasRestantes,
    this.errors = const {},
    this.semConexao = false,
    this.porTimeout = false,
  });

  String? erroCampo(String campo) {
    final lista = errors[campo];
    if (lista != null && lista.isNotEmpty) {
      return lista.first;
    }
    return null;
  }

  @override
  String toString() => message;
}

/// Resposta HTTP decodificada da API.
class ApiResponse {
  final int statusCode;
  final Map<String, dynamic> body;

  const ApiResponse({
    required this.statusCode,
    required this.body,
  });
}

/// Assinatura para interceptar requisições HTTP em testes automatizados.
typedef HttpTransport = Future<ApiResponse> Function(
  String method,
  Uri uri,
  Map<String, String> headers,
  Map<String, dynamic>? body,
);

/// Cliente HTTP central do aplicativo para conversar com a API Laravel.
///
/// - Envia automaticamente a chave de acesso (`Authorization: Bearer ...`) e
///   os cabeçalhos da empresa e do estabelecimento ativos (`X-Empresa-Id`,
///   `X-Estabelecimento-Id`).
/// - Reaproveita a mesma conexão HTTP para deixar as telas mais rápidas.
/// - Se a API não responder na primeira URL local, tenta as URLs alternativas.
/// - Dispara [aoExpirarSessao] automaticamente se o servidor responder HTTP 401.
class AuthApiClient {
  AuthApiClient({
    List<String>? candidateBaseUrls,
    this._transport,
    this.timeout = const Duration(seconds: 150),
    this.connectionTimeout = const Duration(seconds: 4),
  }) : _candidateBaseUrls = candidateBaseUrls ?? ApiConfig.urlsCandidatas;

  final List<String> _candidateBaseUrls;
  final HttpTransport? _transport;
  final Duration timeout;
  final Duration connectionTimeout;

  /// Callback opcional acionado quando uma rota autenticada retorna HTTP 401.
  static void Function(String mensagem)? aoExpirarSessao;

  String? _activeBaseUrl;
  HttpClient? _httpClient;

  /// Endereço base atualmente ativo (ou a primeira URL candidata se ainda não conectou).
  String get activeBaseUrl => _activeBaseUrl ?? _candidateBaseUrls.first;

  HttpClient _obterHttpClient() {
    return _httpClient ??= HttpClient()
      ..connectionTimeout = connectionTimeout
      ..idleTimeout = const Duration(seconds: 15);
  }

  /// Envia uma requisição `POST` em JSON para a API (ex.: login, criação e ações).
  Future<Map<String, dynamic>> post(
    String path, {
    Map<String, dynamic>? body,
    String? token,
    int? empresaId,
    int? estabelecimentoId,
  }) async {
    final response = await _request(
      'POST',
      path,
      body: body,
      token: token,
      empresaId: empresaId,
      estabelecimentoId: estabelecimentoId,
    );
    return response.body;
  }

  /// Envia uma requisição `PUT` em JSON para atualizar um recurso completo na API.
  Future<Map<String, dynamic>> put(
    String path, {
    Map<String, dynamic>? body,
    String? token,
    int? empresaId,
    int? estabelecimentoId,
  }) async {
    final response = await _request(
      'PUT',
      path,
      body: body,
      token: token,
      empresaId: empresaId,
      estabelecimentoId: estabelecimentoId,
    );
    return response.body;
  }

  /// Envia uma requisição `PATCH` em JSON para atualização parcial na API.
  Future<Map<String, dynamic>> patch(
    String path, {
    Map<String, dynamic>? body,
    String? token,
    int? empresaId,
    int? estabelecimentoId,
  }) async {
    final response = await _request(
      'PATCH',
      path,
      body: body,
      token: token,
      empresaId: empresaId,
      estabelecimentoId: estabelecimentoId,
    );
    return response.body;
  }

  /// Envia uma requisição `DELETE` para remover ou cancelar um recurso na API.
  Future<Map<String, dynamic>> delete(
    String path, {
    String? token,
    int? empresaId,
    int? estabelecimentoId,
  }) async {
    final response = await _request(
      'DELETE',
      path,
      token: token,
      empresaId: empresaId,
      estabelecimentoId: estabelecimentoId,
    );
    return response.body;
  }

  /// Envia uma requisição `GET` para consultar dados ou listagens da API.
  Future<Map<String, dynamic>> get(
    String path, {
    Map<String, String>? queryParameters,
    String? token,
    int? empresaId,
    int? estabelecimentoId,
    Duration? connectionTimeoutOverride,
    Duration? timeoutOverride,
  }) async {
    final response = await _request(
      'GET',
      path,
      queryParameters: queryParameters,
      token: token,
      empresaId: empresaId,
      estabelecimentoId: estabelecimentoId,
      connectionTimeoutOverride: connectionTimeoutOverride,
      timeoutOverride: timeoutOverride,
    );
    return response.body;
  }

  Future<ApiResponse> _request(
    String method,
    String path, {
    Map<String, dynamic>? body,
    Map<String, String>? queryParameters,
    String? token,
    int? empresaId,
    int? estabelecimentoId,
    Duration? connectionTimeoutOverride,
    Duration? timeoutOverride,
  }) async {
    final cleanPath = path.startsWith('/') ? path : '/$path';
    final effectiveToken = token ?? TokenStorage.instance.token;
    final sessao = TokenStorage.instance.sessao;
    final effectiveEmpresaId = empresaId ?? sessao?.empresaId;
    final effectiveEstabId = estabelecimentoId ?? sessao?.estabelecimentoId;

    final headers = <String, String>{
      'Accept': 'application/json',
      'Content-Type': 'application/json',
      'X-Aquisio-Auth': 'token',
      if (effectiveToken != null && effectiveToken.isNotEmpty)
        'Authorization': 'Bearer $effectiveToken',
      if (effectiveEmpresaId != null)
        'X-Empresa-Id': effectiveEmpresaId.toString(),
      if (effectiveEstabId != null)
        'X-Estabelecimento-Id': effectiveEstabId.toString(),
    };

    final urls = <String>[
      ?_activeBaseUrl,
      ..._candidateBaseUrls.where((u) => u != _activeBaseUrl),
    ];

    Object? ultimoErroRede;
    String? urlComTimeout;

    for (final baseUrl in urls) {
      var uri = Uri.parse('$baseUrl$cleanPath');
      if (queryParameters != null && queryParameters.isNotEmpty) {
        uri = uri.replace(
          queryParameters: {
            ...uri.queryParameters,
            ...queryParameters,
          },
        );
      }
      try {
        final response = _transport != null
            ? await _transport(method, uri, headers, body)
            : await _executarHttpNativo(
                method,
                uri,
                headers,
                body,
                connectionTimeoutOverride:
                    connectionTimeoutOverride ??
                    ((_activeBaseUrl == null && urls.length > 1)
                        ? const Duration(seconds: 3)
                        : null),
                timeoutOverride: timeoutOverride,
              );

        _activeBaseUrl = baseUrl;
        _validarStatus(response, cleanPath);
        return response;
      } on AuthApiException {
        rethrow;
      } on SocketException catch (e) {
        ultimoErroRede = e;
      } on TimeoutException catch (e) {
        ultimoErroRede = e;
        urlComTimeout ??= baseUrl;
      } on HandshakeException catch (e) {
        ultimoErroRede = e;
      } on HttpException catch (e) {
        ultimoErroRede = e;
      }
    }

    final mensagemErro = urlComTimeout != null
        ? 'O servidor ($urlComTimeout) demorou para responder. Verifique se a API está sobrecarregada e tente novamente.'
        : 'Não foi possível conectar ao servidor (${urls.first}). Verifique sua conexão ou se a API está em execução.';

    throw AuthApiException(
      message: mensagemErro,
      semConexao: true,
      porTimeout: urlComTimeout != null,
      errors: ultimoErroRede != null
          ? {'rede': [ultimoErroRede.toString()]}
          : const {},
    );
  }

  Future<ApiResponse> _executarHttpNativo(
    String method,
    Uri uri,
    Map<String, String> headers,
    Map<String, dynamic>? body, {
    Duration? connectionTimeoutOverride,
    Duration? timeoutOverride,
  }) async {
    final client = _obterHttpClient();
    final connTimeout = connectionTimeoutOverride ?? connectionTimeout;
    final reqTimeout = timeoutOverride ?? timeout;
    final request = await client
        .openUrl(method, uri)
        .timeout(connTimeout);
    headers.forEach(request.headers.set);

    if (body != null) {
      final bytes = utf8.encode(jsonEncode(body));
      request.contentLength = bytes.length;
      request.add(bytes);
    }

    final response = await request.close().timeout(reqTimeout);
    final rawText = await response.transform(utf8.decoder).join().timeout(
      reqTimeout,
    );

    Map<String, dynamic> decoded = const {};
    if (rawText.trim().isNotEmpty) {
      try {
        final jsonVal = jsonDecode(rawText);
        if (jsonVal is Map<String, dynamic>) {
          decoded = jsonVal;
        }
      } catch (_) {
        decoded = {'message': rawText};
      }
    }

    return ApiResponse(statusCode: response.statusCode, body: decoded);
  }

  void _validarStatus(ApiResponse response, String cleanPath) {
    final status = response.statusCode;
    if (status >= 200 && status < 300) {
      return;
    }

    final body = response.body;
    final errors = <String, List<String>>{};
    final rawErrors = body['errors'];
    if (rawErrors is Map) {
      rawErrors.forEach((chave, valor) {
        if (valor is List) {
          errors[chave.toString()] = valor.map((e) => e.toString()).toList();
        } else if (valor != null) {
          errors[chave.toString()] = [valor.toString()];
        }
      });
    }

    String? mensagem = body['message']?.toString() ?? body['motivo']?.toString();
    if ((mensagem == null || mensagem.isEmpty) && errors.isNotEmpty) {
      mensagem = errors.values.first.first;
    }

    final ehRotaLogin = cleanPath == '/auth/login';
    final String mensagemFinal;
    if (status == 401) {
      final textoLower = (mensagem ?? '').trim().toLowerCase();
      if (textoLower.isEmpty ||
          textoLower == 'unauthenticated.' ||
          textoLower == 'unauthenticated') {
        mensagemFinal = ehRotaLogin
            ? 'E-mail ou senha inválidos.'
            : 'Sua sessão expirou. Faça login novamente.';
      } else {
        mensagemFinal = mensagem!;
      }
      if (!ehRotaLogin) {
        aoExpirarSessao?.call(mensagemFinal);
      }
    } else if (status == 423) {
      mensagemFinal = mensagem ??
          'Acesso temporariamente bloqueado por excesso de tentativas. Tente novamente mais tarde.';
    } else if (status == 429) {
      mensagemFinal = mensagem ??
          'Muitas tentativas seguidas. Aguarde um minuto antes de tentar novamente.';
    } else {
      mensagemFinal =
          mensagem ?? 'Não foi possível concluir a operação (HTTP $status).';
    }

    final bloqueado = body['bloqueado'] == true || status == 423;
    final tentativas = body['tentativas_restantes'] is int
        ? body['tentativas_restantes'] as int
        : int.tryParse(body['tentativas_restantes']?.toString() ?? '');

    throw AuthApiException(
      statusCode: status,
      message: mensagemFinal,
      bloqueado: bloqueado,
      tentativasRestantes: tentativas,
      errors: errors,
    );
  }
}

