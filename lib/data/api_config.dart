/// Configuração de endereço base da API do AQUISIO / SCOPI.
///
/// Por padrão aponta para o ambiente de produção (`https://aquisio.com.br/api`).
/// Pode ser sobrescrita em tempo de execução para testes locais via:
/// `flutter run --dart-define=API_URL=http://10.0.2.2:8090/api`
class ApiConfig {
  ApiConfig._();

  /// URL opcional injetada na compilação via `--dart-define=API_URL=...`.
  static const String _urlDefinida = String.fromEnvironment('API_URL');

  /// Endereço padrão de produção da API.
  static const String _urlPadrao = 'https://aquisio.com.br/api';

  /// Endereço principal configurado para a API.
  static String get baseUrl {
    if (_urlDefinida.trim().isNotEmpty) {
      return _normalizar(_urlDefinida);
    }
    return _urlPadrao;
  }

  /// Lista de URLs candidatas utilizadas pelo cliente HTTP.
  static List<String> get urlsCandidatas {
    if (_urlDefinida.trim().isNotEmpty) {
      return [_normalizar(_urlDefinida)];
    }
    return const [_urlPadrao];
  }

  /// Remove barras finais excedentes para evitar `//` ao concatenar rotas.
  static String _normalizar(String url) {
    var limpa = url.trim();
    while (limpa.endsWith('/')) {
      limpa = limpa.substring(0, limpa.length - 1);
    }
    return limpa;
  }
}

