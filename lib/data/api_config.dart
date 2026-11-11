import 'dart:io';

/// Configuração de endereço base da API do AQUISIO / SCOPI.
///
/// Pode ser sobrescrita em tempo de execução via:
/// `flutter run --dart-define=API_URL=http://192.168.0.10:8090/api`
class ApiConfig {
  ApiConfig._();

  static const String _urlDefinida = String.fromEnvironment('API_URL');

  /// Endereço principal configurado para a plataforma atual.
  static String get baseUrl {
    if (_urlDefinida.trim().isNotEmpty) {
      return _normalizar(_urlDefinida);
    }
    if (Platform.isAndroid) {
      return 'http://10.0.2.2:8090/api';
    }
    return 'http://localhost:8090/api';
  }

  /// Lista de URLs candidatas para tentativa automática em ambiente local.
  static List<String> get urlsCandidatas {
    if (_urlDefinida.trim().isNotEmpty) {
      return [_normalizar(_urlDefinida)];
    }
    if (Platform.isAndroid) {
      return const [
        'http://10.0.2.2:8090/api',
        'http://127.0.0.1:8090/api',
        'http://localhost:8090/api',
      ];
    }
    return const [
      'http://127.0.0.1:8090/api',
      'http://localhost:8090/api',
    ];
  }

  static String _normalizar(String url) {
    var limpa = url.trim();
    while (limpa.endsWith('/')) {
      limpa = limpa.substring(0, limpa.length - 1);
    }
    return limpa;
  }
}

