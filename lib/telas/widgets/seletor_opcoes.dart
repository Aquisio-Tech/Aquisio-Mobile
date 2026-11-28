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

  final T valor;
  final String rotulo;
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

  final T valorSelecionado;
  final List<OpcaoSeletor<T>> opcoes;
  final bool aberto;
  final VoidCallback aoAlternarAbertura;
  final ValueChanged<T> aoSelecionar;
  final Key? chaveCampo;

  @override
  State<SeletorOpcoes<T>> createState() => _SeletorOpcoesState<T>();
}

class _SeletorOpcoesState<T> extends State<SeletorOpcoes<T>> {
  final OverlayPortalController _overlayCtrl = OverlayPortalController();
  final LayerLink _layerLink = LayerLink();
  final GlobalKey _chaveAncora = GlobalKey();
  double _larguraCampo = 0;

  @override
  void initState() {
    super.initState();
    if (widget.aberto) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && widget.aberto) {
          _atualizarLargura();
          _overlayCtrl.show();
        }
      });
    }
  }

  @override
  void didUpdateWidget(covariant SeletorOpcoes<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.aberto != oldWidget.aberto) {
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

  void _atualizarLargura() {
    final box =
        _chaveAncora.currentContext?.findRenderObject() as RenderBox?;
    if (box != null && box.hasSize) {
      _larguraCampo = box.size.width;
    }
  }

  @override
  Widget build(BuildContext context) {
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
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: widget.aoAlternarAbertura,
              ),
            ),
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
