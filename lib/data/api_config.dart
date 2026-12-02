/// Configuração do endereço base da API do AQUISIO / SCOPI.
///
/// Por padrão aponta para produção (`https://aquisio.com.br/api`), podendo ser
/// sobrescrita em testes locais via `--dart-define=API_URL=...`:
/// `flutter run --dart-define=API_URL=http://10.0.2.2:8090/api`
class ApiConfig {
  ApiConfig._();

  /// URL opcional informada na compilação via `--dart-define=API_URL=...`.
  static const String _urlDefinida = String.fromEnvironment('API_URL');

  static const String _urlPadrao = 'https://aquisio.com.br/api';

  /// Endereço principal ativo da API.
  static String get baseUrl {
    if (_urlDefinida.trim().isNotEmpty) {
      return _normalizar(_urlDefinida);
    }
    return _urlPadrao;
  }

  /// Lista de URLs candidatas usadas pelo cliente HTTP.
  static List<String> get urlsCandidatas {
    if (_urlDefinida.trim().isNotEmpty) {
      return [_normalizar(_urlDefinida)];
    }
    return const [_urlPadrao];
  }

  /// Remove barras finais extras para evitar `//` ao montar as rotas.
  static String _normalizar(String url) {
    var limpa = url.trim();
    while (limpa.endsWith('/')) {
      limpa = limpa.substring(0, limpa.length - 1);
    }
    return limpa;
  }
}

