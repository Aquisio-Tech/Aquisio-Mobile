import 'package:flutter/material.dart';

import 'data/notificacao_sistema_service.dart';
import 'telas/estabelecimento/tela_selecao_estabelecimento.dart';
import 'telas/login/tela_login.dart';
import 'telas/tema/tema.dart';

/// Ponto de entrada do AQUISIO Mobile.
///
/// Inicializa o Flutter, prepara o serviço de notificações push
/// (Firebase FCM no tópico padrão `aquisio-default`) em segundo plano e abre
/// a tela principal [AquisioApp].
void main() {
  // Garante que os canais nativos (SQLite e Firebase) possam ser registrados.
  WidgetsFlutterBinding.ensureInitialized();
  // Inicia o FCM sem travar a abertura do app caso o aparelho esteja sem rede.
  NotificacaoSistemaService.instance.inicializarFirebasePadrao().ignore();
  runApp(const AquisioApp());
}

/// Widget raiz da aplicação com o tema institucional [temaAquisio] e
/// redirecionamento inicial para [TelaLogin] (ou restauração de sessão salva).
class AquisioApp extends StatelessWidget {
  const AquisioApp({super.key, this.estabelecimentosDisponiveis = const []});

  /// Unidades pré-carregadas (usado apenas em testes); no app real vêm da API.
  final List<OpcaoEstabelecimento> estabelecimentosDisponiveis;

  // TelaLogin decide automaticamente entre exibir o formulário ou restaurar a sessão salva.
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'AQUISIO',
      debugShowCheckedModeBanner: false,
      theme: temaAquisio(),
      home: TelaLogin(estabelecimentosDisponiveis: estabelecimentosDisponiveis),
    );
  }
}
