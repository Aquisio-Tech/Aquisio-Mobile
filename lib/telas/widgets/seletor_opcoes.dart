import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../tema/cores.dart';

/// Item exibido pelo componente [SeletorOpcoes].
class OpcaoSeletor<T> {
  const OpcaoSeletor({
    required this.valor,
    required this.rotulo,
    this.subtitulo,
  });

  /// Valor retornado ao selecionar esta opção.
  final T valor;

  /// Texto principal exibido na linha do seletor.
  final String rotulo;

  /// Descrição secundária opcional exibida abaixo do rótulo.
  final String? subtitulo;
}

/// Seletor expansível no padrão visual do AQUISIO Mobile, com bordas
/// arredondadas, destaque azul no item ativo e seta `iconeSeta.svg`.
///
/// A lista de opções é exibida em camada flutuante (`OverlayPortal`) abaixo do
/// campo, evitando que os cartões da tela cresçam ao abrir o seletor.
class SeletorOpcoes<T> extends StatefulWidget {
  const SeletorOpcoes({
    super.key,
    required this.valorSelecionado,
    required this.opcoes,
    required this.aberto,
    required this.aoAlternarAbertura,
    required this.aoSelecionar,
    this.chaveCampo,
  });

  /// Valor atualmente marcado como selecionado.
  final T valorSelecionado;

  /// Lista de opções exibidas ao expandir o seletor.
  final List<OpcaoSeletor<T>> opcoes;

  /// Controla se a camada flutuante de opções está visível.
  final bool aberto;

  /// Callback acionado ao tocar no botão principal do seletor.
  final VoidCallback aoAlternarAbertura;

  /// Callback acionado quando o usuário escolhe uma opção da lista.
  final ValueChanged<T> aoSelecionar;

  /// Chave opcional aplicada ao botão principal (útil em testes).
  final Key? chaveCampo;

  @override
  State<SeletorOpcoes<T>> createState() => _SeletorOpcoesState<T>();
}

/// Estado do [SeletorOpcoes] responsável pelo overlay flutuante ancorado ao campo.
class _SeletorOpcoesState<T> extends State<SeletorOpcoes<T>> {
  /// Controlador que exibe/oculta o menu suspenso em camada flutuante (`OverlayPortal`).
  final OverlayPortalController _overlayCtrl = OverlayPortalController();

  /// Vínculo espacial entre o botão âncora (`CompositedTransformTarget`) e o menu (`Follower`).
  final LayerLink _layerLink = LayerLink();

  /// Chave usada para medir a largura exata do botão âncora antes de abrir o menu.
  final GlobalKey _chaveAncora = GlobalKey();

  /// Largura medida do botão para deixar o menu suspenso do mesmo tamanho.
  double _larguraCampo = 0;

  /// Abre o menu suspenso na inicialização caso o seletor já comece aberto.
  @override
  void initState() {
    super.initState();
    if (widget.aberto) {
      // Aguarda o primeiro frame para medir a largura do campo antes de abrir o menu.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && widget.aberto) {
          _atualizarLargura();
          _overlayCtrl.show();
        }
      });
    }
  }

  /// Sincroniza a exibição do menu flutuante com a propriedade `aberto`.
  @override
  void didUpdateWidget(covariant SeletorOpcoes<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.aberto != oldWidget.aberto) {
      // Agenda a transição após o frame para não alterar o estado durante a renderização.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (widget.aberto) {
          _atualizarLargura();
          if (!_overlayCtrl.isShowing) _overlayCtrl.show();
        } else {
          if (_overlayCtrl.isShowing) _overlayCtrl.hide();
        }
      });
    }
  }

  /// Mede a largura do botão principal para igualar a largura do menu suspenso.
  void _atualizarLargura() {
    final box =
        _chaveAncora.currentContext?.findRenderObject() as RenderBox?;
    if (box != null && box.hasSize) {
      _larguraCampo = box.size.width;
    }
  }

  @override
  Widget build(BuildContext context) {
    // Busca a opção correspondente ao valor ativo ou usa a primeira como padrão.
    final selecionada = widget.opcoes.firstWhere(
      (o) => o.valor == widget.valorSelecionado,
      orElse: () => widget.opcoes.first,
    );

    return OverlayPortal(
      controller: _overlayCtrl,
      overlayChildBuilder: (ctx) {
        final largura = _larguraCampo > 0
            ? _larguraCampo
            : MediaQuery.sizeOf(ctx).width - 64;
        return Stack(
          children: [
            // Camada transparente para fechar o menu ao tocar fora dele.
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: widget.aoAlternarAbertura,
              ),
            ),
            // Menu suspenso ancorado logo abaixo do botão principal.
            CompositedTransformFollower(
              link: _layerLink,
              showWhenUnlinked: false,
              targetAnchor: Alignment.bottomLeft,
              followerAnchor: Alignment.topLeft,
              offset: const Offset(0, 6),
              child: SizedBox(
                width: largura,
                child: Material(
                  color: Colors.transparent,
                  child: Container(
                    decoration: BoxDecoration(
                      color: CoresAquisio.superficie,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: CoresAquisio.borda),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x180F172A),
                          blurRadius: 14,
                          offset: Offset(0, 6),
                        ),
                      ],
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 260),
                      child: SingleChildScrollView(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (var i = 0; i < widget.opcoes.length; i++) ...[
                              if (i > 0)
                                const Divider(
                                  height: 1,
                                  color: CoresAquisio.borda,
                                ),
                              _linhaOpcao(widget.opcoes[i]),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
      child: CompositedTransformTarget(
        link: _layerLink,
        child: Material(
          key: _chaveAncora,
          color: CoresAquisio.superficieCampo,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(
              color: widget.aberto ? CoresAquisio.primaria : CoresAquisio.borda,
              width: widget.aberto ? 1.4 : 1,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            key: widget.chaveCampo,
            onTap: () {
              _atualizarLargura();
              widget.aoAlternarAbertura();
            },
            // Garante altura mínima de 48 dp para facilitar o toque.
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        selecionada.rotulo,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: CoresAquisio.texto,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    AnimatedRotation(
                      turns: widget.aberto ? 0.5 : 0.0,
                      duration: const Duration(milliseconds: 180),
                      child: SvgPicture.asset(
                        'assets/icones/iconeSeta.svg',
                        width: 16,
                        height: 16,
                        fit: BoxFit.contain,
                        colorFilter: ColorFilter.mode(
                          widget.aberto
                              ? CoresAquisio.primaria
                              : CoresAquisio.textoSecundario,
                          BlendMode.srcIn,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Linha clicável de uma opção dentro do menu suspenso.
  Widget _linhaOpcao(OpcaoSeletor<T> opcao) {
    final ativa = opcao.valor == widget.valorSelecionado;
    return Material(
      color: ativa ? CoresAquisio.primariaClara : CoresAquisio.superficie,
      child: InkWell(
        onTap: () => widget.aoSelecionar(opcao.valor),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        opcao.rotulo,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: ativa ? FontWeight.w700 : FontWeight.w500,
                          color: ativa
                              ? CoresAquisio.primaria
                              : CoresAquisio.texto,
                        ),
                      ),
                      if (opcao.subtitulo != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          opcao.subtitulo!,
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: CoresAquisio.textoSuave,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (ativa)
                  const Icon(
                    Icons.check_rounded,
                    size: 18,
                    color: CoresAquisio.primaria,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
