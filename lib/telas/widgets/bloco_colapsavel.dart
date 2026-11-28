import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../tema/cores.dart';

/// Bloco colapsável reutilizável com o ícone `iconeSeta.svg` para organizar
/// páginas com múltiplas listas ou seções no AQUISIO Mobile.
class BlocoColapsavel extends StatefulWidget {
  const BlocoColapsavel({
    super.key,
    required this.titulo,
    required this.child,
    this.rotuloBadge,
    this.iconeSvg,
    this.acaoCabecalho,
    this.inicialmenteAberto = true,
    this.comMoldura = true,
    this.headerKey,
    this.paddingConteudo = EdgeInsets.zero,
  });

  final String titulo;
  final Widget child;
  final String? rotuloBadge;
  final String? iconeSvg;
  final Widget? acaoCabecalho;
  final bool inicialmenteAberto;
  final bool comMoldura;
  final Key? headerKey;
  final EdgeInsetsGeometry paddingConteudo;

  @override
  State<BlocoColapsavel> createState() => _BlocoColapsavelState();
}

class _BlocoColapsavelState extends State<BlocoColapsavel> {
  late bool _aberto;

  @override
  void initState() {
    super.initState();
    _aberto = widget.inicialmenteAberto;
  }

  void _alternar() {
    setState(() => _aberto = !_aberto);
  }

  Widget _construirCabecalho() {
    return InkWell(
      key: widget.headerKey,
      onTap: _alternar,
      borderRadius: widget.comMoldura ? null : BorderRadius.circular(10),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Padding(
          padding: widget.comMoldura
              ? const EdgeInsets.symmetric(horizontal: 14, vertical: 10)
              : const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
          child: Row(
          children: [
            if (widget.iconeSvg != null) ...[
              SvgPicture.asset(
                'assets/icones/${widget.iconeSvg}',
                width: 16,
                height: 16,
                fit: BoxFit.contain,
                colorFilter: const ColorFilter.mode(
                  CoresAquisio.primaria,
                  BlendMode.srcIn,
                ),
              ),
              const SizedBox(width: 8),
            ],
            Expanded(
              child: Text(
                widget.titulo,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: 'Montserrat',
                  fontSize: widget.comMoldura ? 13 : 14.5,
                  fontWeight: FontWeight.w700,
                  color: CoresAquisio.texto,
                ),
              ),
            ),
            if (widget.rotuloBadge != null) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 2,
                ),
                decoration: BoxDecoration(
                  color: CoresAquisio.primariaClara,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: CoresAquisio.infoBorda),
                ),
                child: Text(
                  widget.rotuloBadge!,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: CoresAquisio.primaria,
                  ),
                ),
              ),
            ],
            if (widget.acaoCabecalho != null) ...[
              const SizedBox(width: 6),
              widget.acaoCabecalho!,
            ],
            const SizedBox(width: 8),
            AnimatedRotation(
              turns: _aberto ? 0.5 : 0.0,
              duration: const Duration(milliseconds: 180),
              child: SvgPicture.asset(
                'assets/icones/iconeSeta.svg',
                width: 16,
                height: 16,
                fit: BoxFit.contain,
                colorFilter: const ColorFilter.mode(
                  CoresAquisio.textoSecundario,
                  BlendMode.srcIn,
                ),
              ),
            ),
          ],
        ),
      ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final conteudoExpansivel = ClipRect(
      child: AnimatedSize(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeInOut,
        alignment: Alignment.topCenter,
        child: _aberto
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (widget.comMoldura)
                    const Divider(height: 1, color: CoresAquisio.borda)
                  else
                    const SizedBox(height: 6),
                  Padding(padding: widget.paddingConteudo, child: widget.child),
                ],
              )
            : const SizedBox(width: double.infinity, height: 0),
      ),
    );

    if (!widget.comMoldura) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [_construirCabecalho(), conteudoExpansivel],
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: CoresAquisio.superficie,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: CoresAquisio.borda),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0A0F172A),
            blurRadius: 8,
            offset: Offset(0, 2),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Material(
            color: CoresAquisio.superficieCampo,
            child: _construirCabecalho(),
          ),
          conteudoExpansivel,
        ],
      ),
    );
  }
}
