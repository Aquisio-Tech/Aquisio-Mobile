import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../tema/cores.dart';

/// Abas principais disponíveis no menu inferior do AQUISIO Mobile.
enum AbaMenuAquisio {
  inicio,
  produtos,
  solicitacoes,
  autorizacoes,
  perfil,
}

/// Barra inferior de navegação principal do aplicativo.
///
/// Exibe as abas de acordo com as permissões da sessão autenticada
/// (ocultando a aba de Autorizações para perfis sem alçada de aprovação)
/// e aplica a identidade visual do menu de navegação do AQUISIO.
class MenuNavegacao extends StatelessWidget {
  const MenuNavegacao({
    super.key,
    required this.indiceSelecionado,
    required this.aoSelecionar,
    this.exibirAutorizacoes = false,
    this.pendenciasAutorizacao = 0,
  });

  /// Índice da aba atualmente ativa.
  final int indiceSelecionado;

  /// Callback acionado quando o usuário toca em uma das abas.
  final ValueChanged<int> aoSelecionar;

  /// Define se a aba de Autorizações deve ser exibida para o perfil logado.
  final bool exibirAutorizacoes;

  /// Total de solicitações ou ordens pendentes de autorização para exibir no selo.
  final int pendenciasAutorizacao;

  /// Retorna a lista de abas visíveis conforme as permissões do usuário.
  static List<AbaMenuAquisio> abasVisiveis({
    required bool exibirAutorizacoes,
  }) {
    return [
      AbaMenuAquisio.inicio,
      AbaMenuAquisio.produtos,
      AbaMenuAquisio.solicitacoes,
      if (exibirAutorizacoes) AbaMenuAquisio.autorizacoes, // Oculta para quem não possui permissão de aprovar.
      AbaMenuAquisio.perfil,
    ];
  }

  /// Renderiza um ícone SVG do menu com tamanho padronizado e cor do estado.
  Widget _iconeSvg(String nomeArquivo, Color cor) {
    return SvgPicture.asset(
      'assets/icones/$nomeArquivo',
      width: 20,
      height: 20,
      fit: BoxFit.contain,
      colorFilter: ColorFilter.mode(cor, BlendMode.srcIn),
    );
  }

  /// Monta um item da barra inferior exibindo um selo numérico quando houver pendências.
  NavigationDestination _construirDestino({
    required String icone,
    required String rotulo,
    int contador = 0,
  }) {
    Widget envolverComSelo(Widget filho) {
      if (contador <= 0) return filho;
      return Badge(
        label: Text(
          '$contador',
          style: const TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w700,
            color: CoresAquisio.primaria,
          ),
        ),
        backgroundColor: CoresAquisio.primariaClara,
        child: filho,
      );
    }

    return NavigationDestination(
      icon: envolverComSelo(_iconeSvg(icone, CoresAquisio.textoSuave)),
      selectedIcon: envolverComSelo(_iconeSvg(icone, CoresAquisio.primaria)),
      label: rotulo,
    );
  }

  @override
  Widget build(BuildContext context) {
    // Monta as 4 ou 5 abas conforme as permissões do usuário.
    final destinos = <NavigationDestination>[
      _construirDestino(icone: 'iconeHouse.svg', rotulo: 'Início'),
      _construirDestino(icone: 'iconeProdutos.svg', rotulo: 'Produtos'),
      _construirDestino(
        icone: 'iconeSolicitacoes.svg',
        rotulo: 'Solicitações',
      ),
      // Exibe a aba Autorizações com contador apenas para quem aprova.
      if (exibirAutorizacoes)
        _construirDestino(
          icone: 'iconeAutorizarSol.svg',
          rotulo: 'Autorizações',
          contador: pendenciasAutorizacao,
        ),
      _construirDestino(icone: 'iconeUsuario.svg', rotulo: 'Perfil'),
    ];

    // Garante um índice válido caso a lista de abas mude após trocar de perfil.
    final indiceMaximo = destinos.length - 1;
    final indiceSeguro =
        indiceSelecionado > indiceMaximo || indiceSelecionado < 0
            ? 0
            : indiceSelecionado;

    return Container(
      decoration: const BoxDecoration(
        color: CoresAquisio.superficie,
        border: Border(top: BorderSide(color: CoresAquisio.borda)),
      ),
      child: NavigationBar(
        selectedIndex: indiceSeguro,
        onDestinationSelected: aoSelecionar,
        backgroundColor: CoresAquisio.superficie,
        indicatorColor: CoresAquisio.primariaClara,
        surfaceTintColor: Colors.transparent,
        height: 66,
        destinations: destinos,
      ),
    );
  }
}
