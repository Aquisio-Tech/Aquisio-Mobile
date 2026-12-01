 import 'package:flutter/material.dart';

import '../tema/cores.dart';

/// Fundo quadriculado da tela de login com visual tech corporativo e sutil.
class FundoQuadriculado extends StatelessWidget {
  const FundoQuadriculado({super.key, required this.child});

  final Widget child;

  /// Envolve o conteúdo filho no CustomPaint quadriculado isolado em RepaintBoundary.
  @override
  Widget build(BuildContext context) {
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

class _GradePainter extends CustomPainter {
  static const double _espaco = 34;

  /// Desenha o fundo, o brilho radial superior e as linhas da grade.
  @override
  void paint(Canvas canvas, Size size) {
    // Fundo limpo
    final paintFundo = Paint()..color = CoresAquisio.fundo;
    canvas.drawRect(Offset.zero & size, paintFundo);

    // Brilho radial suave no topo (onde fica a logo)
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

    // Linhas elegantes da grade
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
