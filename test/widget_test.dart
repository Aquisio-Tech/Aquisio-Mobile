import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aquisio_mobile/main.dart';

Future<void> _tocarEmEntrar(WidgetTester tester) async {
  await tester.ensureVisible(find.text('Entrar'));
  await tester.tap(find.text('Entrar'));
  await tester.pump();
}

void main() {
  testWidgets('tela de login abre com a marca, os campos e o botão Entrar', (tester) async {
    await tester.pumpWidget(const AquisioApp());

    expect(find.text('AQUISIO'), findsOneWidget);
    expect(find.text('Login'), findsOneWidget);
    expect(find.byType(TextFormField), findsNWidgets(2));
    expect(find.text('Manter conectado'), findsOneWidget);
    expect(find.text('Entrar'), findsOneWidget);
  });

  testWidgets('campos vazios mostram as mensagens de validação', (tester) async {
    await tester.pumpWidget(const AquisioApp());

    await _tocarEmEntrar(tester);

    expect(find.text('Informe seu e-mail corporativo.'), findsOneWidget);
    expect(find.text('Informe sua senha.'), findsOneWidget);
  });

  testWidgets('e-mail fora do padrão é recusado', (tester) async {
    await tester.pumpWidget(const AquisioApp());

    await tester.enterText(find.byType(TextFormField).first, 'eleh');
    await tester.enterText(find.byType(TextFormField).last, 'qualquer');
    await _tocarEmEntrar(tester);

    expect(find.text('Digite um e-mail corporativo válido.'), findsOneWidget);
    expect(find.text('Informe sua senha.'), findsNothing);
  });

  testWidgets('dados válidos mostram a confirmação', (tester) async {
    await tester.pumpWidget(const AquisioApp());

    await tester.enterText(find.byType(TextFormField).first, 'eleh@aquisio.com');
    await tester.enterText(find.byType(TextFormField).last, 'qualquer');
    await _tocarEmEntrar(tester);
    await tester.pump(const Duration(milliseconds: 750)); // animação do SnackBar

    expect(find.text('Dados válidos!'), findsOneWidget);
  });

  testWidgets('o olho mostra e esconde a senha', (tester) async {
    await tester.pumpWidget(const AquisioApp());
    TextField campoSenha() => tester.widget<TextField>(find.byType(TextField).last);

    expect(campoSenha().obscureText, isTrue);

    await tester.ensureVisible(find.byTooltip('Mostrar senha'));
    await tester.tap(find.byTooltip('Mostrar senha'));
    await tester.pump();
    expect(campoSenha().obscureText, isFalse);

    await tester.tap(find.byTooltip('Ocultar senha'));
    await tester.pump();
    expect(campoSenha().obscureText, isTrue);
  });

  testWidgets('Manter conectado começa desmarcado e marca ao tocar', (tester) async {
    await tester.pumpWidget(const AquisioApp());
    bool marcado() => tester.widget<CheckboxListTile>(find.byType(CheckboxListTile)).value ?? false;

    expect(marcado(), isFalse);

    await tester.ensureVisible(find.text('Manter conectado'));
    await tester.tap(find.text('Manter conectado'));
    await tester.pump();
    expect(marcado(), isTrue);
  });
}
