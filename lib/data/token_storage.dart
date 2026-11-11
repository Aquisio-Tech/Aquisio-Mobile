import 'dart:convert';
import 'dart:io';

import '../model/sessao.dart';

/// Armazena o token Bearer e a sessão ativa do usuário autenticado.
class TokenStorage {
  TokenStorage._();

  static final TokenStorage instance = TokenStorage._();

  String? _token;
  Sessao? _sessao;
  bool _persistirEmDisco = false;

  String? get token => _token;
  Sessao? get sessao => _sessao;

  Future<void> salvar({
    required String? token,
    required Sessao sessao,
    bool manterConectado = false,
  }) async {
    _token = token;
    _sessao = sessao;
    _persistirEmDisco = manterConectado;

    if (!manterConectado || Platform.environment.containsKey('FLUTTER_TEST')) {
      return;
    }

    try {
      final arquivo = _arquivoSessao();
      await arquivo.writeAsString(
        jsonEncode({
          'token': token,
          'sessao': sessao.toMap(),
        }),
        flush: true,
      );
    } catch (_) {
      // Falha silenciosa caso o diretório temporário do SO restrinja escrita.
    }
  }

  Future<void> atualizarSessao(Sessao novaSessao) async {
    _sessao = novaSessao;
    if (_persistirEmDisco) {
      await salvar(
        token: _token,
        sessao: novaSessao,
        manterConectado: true,
      );
    }
  }

  Future<Sessao?> restaurarSessaoSalva() async {
    if (_sessao != null) return _sessao;
    if (Platform.environment.containsKey('FLUTTER_TEST')) return null;

    try {
      final arquivo = _arquivoSessao();
      if (!await arquivo.exists()) return null;
      final conteudo = await arquivo.readAsString();
      final dados = jsonDecode(conteudo);
      if (dados is Map<String, dynamic>) {
        _token = dados['token']?.toString();
        final rawSessao = dados['sessao'];
        if (rawSessao is Map<String, dynamic>) {
          _sessao = Sessao.fromMap(rawSessao);
          _persistirEmDisco = true;
          return _sessao;
        }
      }
    } catch (_) {
      // Ignora arquivo corrompido ou ilegível.
    }
    return null;
  }

  Future<void> limpar() async {
    _token = null;
    _sessao = null;
    _persistirEmDisco = false;

    if (Platform.environment.containsKey('FLUTTER_TEST')) return;

    try {
      final arquivo = _arquivoSessao();
      if (await arquivo.exists()) {
        await arquivo.delete();
      }
    } catch (_) {}
  }

  File _arquivoSessao() {
    return File(
      '${Directory.systemTemp.path}${Platform.pathSeparator}aquisio_mobile_session.json',
    );
  }
}

