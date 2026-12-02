import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../model/sessao.dart';

/// Guarda a chave de acesso (token) e os dados do usuário logado.
///
/// Funciona como uma "carteira" da sessão:
/// - Durante o uso normal, mantém o token na memória RAM para o app não
///   precisar pedir login a cada chamada para a API.
/// - Se o usuário marcar "Lembrar-me", também grava um arquivo JSON no aparelho
///   para reabrir o app já logado na próxima vez.
class TokenStorage {
  TokenStorage._();

  /// Instância única (Singleton) compartilhada por todo o aplicativo.
  static final TokenStorage instance = TokenStorage._();

  /// Token Bearer atual em memória RAM.
  String? _token;

  /// Sessão do usuário autenticado em memória RAM.
  Sessao? _sessao;

  /// Define se o token/sessão deve ser persistido em arquivo ("Lembrar-me").
  bool _persistirEmDisco = false;

  /// Chave de acesso atual enviada para a API no cabeçalho `Authorization: Bearer ...`.
  String? get token => _token;

  /// Dados do usuário logado (nome, perfil, permissões, empresa, departamento e unidade).
  Sessao? get sessao => _sessao;

  /// Guarda o token e a sessão na memória e, se `manterConectado` for `true`,
  /// salva uma cópia em arquivo no aparelho para lembrar o login.
  Future<void> salvar({
    required String? token,
    required Sessao sessao,
    bool manterConectado = false,
  }) async {
    _token = token;
    _sessao = sessao;
    _persistirEmDisco = manterConectado;

    if (!manterConectado || Platform.environment.containsKey('FLUTTER_TEST')) { // Não grava arquivo em testes ou sem "Lembrar-me".
      return;
    }

    try {
      final arquivo = await _arquivoSessao();
      await arquivo.writeAsString(
        jsonEncode({ // Grava token e sessão imediatamente no disco para sobreviver a fechamento abrupto.
          'token': token,
          'sessao': sessao.toMap(),
        }),
        flush: true,
      );
    } catch (_) {
      // Ignora erro caso o sistema restrinja a gravação de arquivos.
    }
  }

  /// Atualiza os dados da sessão ativa (ex.: troca de estabelecimento ou sincronização).
  // Mantém o arquivo em disco atualizado quando "Lembrar-me" está ativo.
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

  /// Restaura a sessão salva em disco caso exista token Bearer válido.
  // Exige token não vazio além da sessão para evitar restaurar login sem credencial válida.
  Future<Sessao?> restaurarSessaoSalva() async {
    if (_sessao != null && _token != null && _token!.trim().isNotEmpty) {
      return _sessao;
    }
    if (Platform.environment.containsKey('FLUTTER_TEST')) return null;

    try {
      final arquivo = await _arquivoSessao();
      if (!await arquivo.exists()) return null;
      final conteudo = await arquivo.readAsString();
      final dados = jsonDecode(conteudo);
      if (dados is Map<String, dynamic>) {
        final tokenSalvo = dados['token']?.toString().trim();
        final rawSessao = dados['sessao'];
        if (tokenSalvo != null &&
            tokenSalvo.isNotEmpty &&
            rawSessao is Map<String, dynamic>) {
          _token = tokenSalvo;
          _sessao = Sessao.fromMap(rawSessao);
          _persistirEmDisco = true;
          return _sessao;
        }
      }
    } catch (_) {
      // Ignora arquivo corrompido ou ilegível e força um novo login.
    }
    return null;
  }

  /// Apaga o token e os dados da sessão da memória e remove o arquivo salvo
  /// no aparelho (chamado ao sair da conta ou quando a sessão expira).
  // Limpa memória, arquivo principal e possível arquivo temporário legado.
  Future<void> limpar() async {
    _token = null;
    _sessao = null;
    _persistirEmDisco = false;

    if (Platform.environment.containsKey('FLUTTER_TEST')) return;

    try {
      final arquivo = await _arquivoSessao();
      if (await arquivo.exists()) {
        await arquivo.delete();
      }
      final legado = _arquivoSessaoTemporario();
      if (await legado.exists()) {
        await legado.delete();
      }
    } catch (_) {}
  }

  /// Retorna o caminho do arquivo JSON onde a sessão lembrada é gravada no aparelho.
  // Usa diretório temporário do sistema caso `getDatabasesPath()` falhe.
  Future<File> _arquivoSessao() async {
    try {
      final dir = await getDatabasesPath();
      if (dir.trim().isNotEmpty) {
        return File(p.join(dir, 'aquisio_mobile_session.json'));
      }
    } catch (_) {}
    return _arquivoSessaoTemporario();
  }

  File _arquivoSessaoTemporario() {
    return File(
      '${Directory.systemTemp.path}${Platform.pathSeparator}aquisio_mobile_session.json',
    );
  }
}

