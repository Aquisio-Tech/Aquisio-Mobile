import 'package:flutter/material.dart';

import 'data/notificacao_sistema_service.dart';
import 'telas/estabelecimento/tela_selecao_estabelecimento.dart';
import 'telas/login/tela_login.dart';
import 'telas/tema/tema.dart';

/// Ponto de entrada do AQUISIO Mobile.
///
/// Inicializa o binding do Flutter, prepara o serviço de notificações push
/// (Firebase FCM no tópico padrão `aquisio-default`) em segundo plano e sobe
/// a árvore principal [AquisioApp].
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  NotificacaoSistemaService.instance.inicializarFirebasePadrao().ignore();
  runApp(const AquisioApp());
}

/// Widget raiz da aplicação com o tema institucional [temaAquisio] e
/// redirecionamento inicial para [TelaLogin] (ou restauração de sessão salva).
class AquisioApp extends StatelessWidget {
  const AquisioApp({super.key, this.estabelecimentosDisponiveis = const []});

  /// Unidades pré-carregadas (usado apenas em testes); no app real vêm da API.
  final List<OpcaoEstabelecimento> estabelecimentosDisponiveis;

  /// Monta o MaterialApp principal com o tema institucional e abre a tela inicial de login.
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
