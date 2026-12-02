 import 'package:flutter/material.dart';

import '../tema/cores.dart';

/// Fundo quadriculado discreto usado nas telas do aplicativo.
class FundoQuadriculado extends StatelessWidget {
  const FundoQuadriculado({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    // Isola a pintura estática da grade para não redesenhar ao abrir o teclado ou animar campos.
    return RepaintBoundary(
      child: CustomPaint(
        painter: _GradePainter(),
        isComplex: true,
        willChange: false,
        child: SizedBox.expand(child: child),
      ),
    );
  }
}

/// Desenha o fundo, o brilho radial superior e as linhas da grade.
class _GradePainter extends CustomPainter {
  static const double _espaco = 34; // Espaçamento fixo entre as linhas da grade.

  @override
  void paint(Canvas canvas, Size size) {
    final paintFundo = Paint()..color = CoresAquisio.fundo;
    canvas.drawRect(Offset.zero & size, paintFundo);

    // Brilho radial azul sutil no terço superior da tela.
    final glowPaint = Paint()
      ..shader = const RadialGradient(
        center: Alignment(0, -0.65),
        radius: 0.75,
        colors: [
          Color(0x0E1E40AF),
          Colors.transparent,
        ],
      ).createShader(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, glowPaint);

    // Linhas verticais e horizontais da grade.
    final pincel = Paint()
      ..color = CoresAquisio.grade
      ..strokeWidth = 0.8;

    for (double x = 0; x <= size.width; x += _espaco) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), pincel);
    }
    for (double y = 0; y <= size.height; y += _espaco) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), pincel);
    }
  }

  // A grade nunca muda, então não precisa ser redesenhada.
  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
