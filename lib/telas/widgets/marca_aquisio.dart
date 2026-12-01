import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../tema/cores.dart';

/// Logotipo do AQUISIO: o ícone do carrinho com a lupa e o nome ao lado,
/// como no cabeçalho do sistema web.
class MarcaAquisio extends StatelessWidget {
  const MarcaAquisio({super.key, this.alturaLogo = 42, this.tamanhoNome = 30});

  final double alturaLogo;
  final double tamanhoNome;

  /// Renderiza o ícone SVG da marca ao lado do título AQUISIO em Montserrat.
  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SvgPicture.asset(
          'assets/icones/iconeLogo.svg',
          height: alturaLogo,
          colorFilter: const ColorFilter.mode(
            CoresAquisio.primaria,
            BlendMode.srcIn,
          ),
          excludeFromSemantics: true,
        ),
        SizedBox(width: alturaLogo * 0.28),
        Text(
          'AQUISIO',
          style: TextStyle(
            fontFamily: 'Montserrat',
            fontSize: tamanhoNome,
            fontWeight: FontWeight.w800,
            letterSpacing: 1,
            height: 1,
            color: CoresAquisio.primaria,
          ),
        ),
      ],
    );
  }
}
