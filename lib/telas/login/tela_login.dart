import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../tema/cores.dart';
import '../widgets/fundo_quadriculado.dart';
import '../widgets/marca_aquisio.dart';

class TelaLogin extends StatefulWidget {
  const TelaLogin({super.key});

  @override
  State<TelaLogin> createState() => _TelaLoginState();
}

class _TelaLoginState extends State<TelaLogin> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _senhaController = TextEditingController();

  bool _senhaVisivel = false;
  bool _manterConectado = false;
  bool _carregando = false;

  AutovalidateMode _modoValidacao = AutovalidateMode.disabled;

  // Validação de formato de e-mail corporativo
  static final _padraoEmail = RegExp(r'^\S+@\S+(\.\S+)?$');

  static const _estiloCampo = TextStyle(
    fontSize: 15,
    color: CoresAquisio.texto,
  );

  static final WidgetStateColor _corIcone = WidgetStateColor.resolveWith((
    estados,
  ) {
    if (estados.contains(WidgetState.error)) return CoresAquisio.erro;
    if (estados.contains(WidgetState.focused)) return CoresAquisio.primaria;
    return CoresAquisio.textoSuave;
  });

  @override
  void dispose() {
    _emailController.dispose();
    _senhaController.dispose();
    super.dispose();
  }

  String? _validarEmail(String? valor) {
    final email = valor?.trim() ?? '';
    if (email.isEmpty) return 'Informe seu e-mail corporativo.';
    if (!_padraoEmail.hasMatch(email)) {
      return 'Digite um e-mail corporativo válido.';
    }
    return null;
  }

  String? _validarSenha(String? valor) {
    if (valor == null || valor.isEmpty) return 'Informe sua senha.';
    return null;
  }

  Future<void> _entrar() async {
    FocusScope.of(context).unfocus(); // fecha o teclado

    if (!_formKey.currentState!.validate()) {
      setState(() => _modoValidacao = AutovalidateMode.onUserInteraction);
      return;
    }

    setState(() => _carregando = true);

    // Simulação rápida para feedback visual premium
    await Future.delayed(const Duration(milliseconds: 600));

    if (!mounted) return;
    setState(() => _carregando = false);

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Acesso autorizado! Carregando dados...'),
        backgroundColor: CoresAquisio.primaria,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _esqueciSenha() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Recuperação de senha por e-mail...'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: CoresAquisio.fundo,
      body: FundoQuadriculado(
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              return SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(
                  parent: BouncingScrollPhysics(),
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 24,
                ),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: constraints.maxHeight - 48,
                  ),
                  child: IntrinsicHeight(
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 440),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const Spacer(flex: 1),
                            _blocoCabecalho(),
                            const SizedBox(height: 24),
                            _cartaoLogin(),
                            const Spacer(flex: 2),
                            _rodape(),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _blocoCabecalho() {
    return const Center(child: MarcaAquisio(alturaLogo: 46, tamanhoNome: 30));
  }

  Widget _cartaoLogin() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
      decoration: BoxDecoration(
        color: CoresAquisio.superficie,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: CoresAquisio.borda),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0A0F172A),
            blurRadius: 24,
            offset: Offset(0, 10),
          ),
          BoxShadow(
            color: Color(0x060F172A),
            blurRadius: 6,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Form(
        key: _formKey,
        autovalidateMode: _modoValidacao,
        child: AutofillGroup(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Acesso Corporativo',
                style: TextStyle(
                  fontFamily: 'Montserrat',
                  fontSize: 21,
                  fontWeight: FontWeight.w700,
                  color: CoresAquisio.texto,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Sistema de Compras e Cotações',
                style: TextStyle(fontSize: 13, color: CoresAquisio.textoSuave),
              ),
              const SizedBox(height: 24),
              _rotulo('E-mail corporativo'),
              const SizedBox(height: 8),
              TextFormField(
                controller: _emailController,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                autofillHints: const [
                  AutofillHints.email,
                  AutofillHints.username,
                ],
                autocorrect: false,
                enableSuggestions: false,
                style: _estiloCampo,
                decoration: _decoracao(
                  dica: 'nome@empresa.com.br',
                  icone: 'assets/icones/iconeEmail.svg',
                ),
                validator: _validarEmail,
              ),
              const SizedBox(height: 18),
              _rotulo('Senha'),
              const SizedBox(height: 8),
              TextFormField(
                controller: _senhaController,
                obscureText: !_senhaVisivel,
                textInputAction: TextInputAction.done,
                autofillHints: const [AutofillHints.password],
                autocorrect: false,
                enableSuggestions: false,
                style: _estiloCampo,
                decoration: _decoracao(
                  dica: 'Digite sua senha',
                  icone: 'assets/icones/iconeSenha.svg',
                  sufixo: IconButton(
                    onPressed: () =>
                        setState(() => _senhaVisivel = !_senhaVisivel),
                    tooltip: _senhaVisivel ? 'Ocultar senha' : 'Mostrar senha',
                    splashRadius: 20,
                    icon: SvgPicture.asset(
                      _senhaVisivel
                          ? 'assets/icones/iconeOcultar.svg'
                          : 'assets/icones/iconeVisualizar.svg',
                      width: 20,
                      height: 20,
                      fit: BoxFit.contain,
                      colorFilter: const ColorFilter.mode(
                        CoresAquisio.textoSuave,
                        BlendMode.srcIn,
                      ),
                    ),
                  ),
                ),
                validator: _validarSenha,
                onFieldSubmitted: (_) => _entrar(),
              ),
              const SizedBox(height: 14),
              _linhaOpcoesSenha(),
              const SizedBox(height: 24),
              _botaoEntrar(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _linhaOpcoesSenha() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        InkWell(
          onTap: () => setState(() => _manterConectado = !_manterConectado),
          borderRadius: BorderRadius.circular(6),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 18,
                  height: 18,
                  child: Checkbox(
                    value: _manterConectado,
                    onChanged: (valor) =>
                        setState(() => _manterConectado = valor ?? false),
                    activeColor: CoresAquisio.primaria,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(4),
                    ),
                    side: const BorderSide(
                      color: CoresAquisio.bordaCampo,
                      width: 1.5,
                    ),
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                ),
                const SizedBox(width: 8),
                const Text(
                  'Lembrar-me',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: CoresAquisio.textoSecundario,
                  ),
                ),
              ],
            ),
          ),
        ),
        TextButton(
          onPressed: _esqueciSenha,
          style: TextButton.styleFrom(
            foregroundColor: CoresAquisio.primaria,
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
            minimumSize: Size.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          child: const Text(
            'Esqueceu a senha?',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }

  Widget _botaoEntrar() {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: CoresAquisio.primaria.withValues(alpha: 0.28),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: FilledButton(
        onPressed: _carregando ? null : _entrar,
        style: FilledButton.styleFrom(
          backgroundColor: CoresAquisio.primaria,
          foregroundColor: Colors.white,
          disabledBackgroundColor: CoresAquisio.primaria.withValues(alpha: 0.6),
          minimumSize: const Size.fromHeight(52),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        child: _carregando
            ? const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2.4,
                  valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                ),
              )
            : const Text(
                'Entrar',
                style: TextStyle(
                  fontFamily: 'Montserrat',
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.3,
                ),
              ),
      ),
    );
  }

  Widget _rotulo(String texto) {
    return Text(
      texto,
      style: const TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: CoresAquisio.textoSecundario,
      ),
    );
  }

  InputDecoration _decoracao({
    required String dica,
    required String icone,
    Widget? sufixo,
  }) {
    OutlineInputBorder borda(Color cor, [double largura = 1.0]) {
      return OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: cor, width: largura),
      );
    }

    return InputDecoration(
      hintText: dica,
      hintStyle: const TextStyle(fontSize: 14, color: CoresAquisio.dica),
      filled: true,
      fillColor: CoresAquisio.superficieCampo,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
      prefixIcon: Builder(
        builder: (context) {
          final cor = IconTheme.of(context).color ?? CoresAquisio.textoSuave;
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: SvgPicture.asset(
              icone,
              width: 20,
              height: 20,
              fit: BoxFit.contain,
              colorFilter: ColorFilter.mode(cor, BlendMode.srcIn),
            ),
          );
        },
      ),
      prefixIconConstraints: const BoxConstraints(minWidth: 46, minHeight: 48),
      prefixIconColor: _corIcone,
      suffixIcon: sufixo,
      enabledBorder: borda(CoresAquisio.bordaCampo),
      focusedBorder: borda(CoresAquisio.primaria, 1.8),
      errorBorder: borda(CoresAquisio.erro, 1.2),
      focusedErrorBorder: borda(CoresAquisio.erro, 1.8),
      errorStyle: const TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w500,
        color: CoresAquisio.erroTexto,
      ),
      errorMaxLines: 2,
    );
  }

  Widget _rodape() {
    return Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: const [
          Icon(
            Icons.lock_outline_rounded,
            size: 14,
            color: CoresAquisio.textoSuave,
          ),
          SizedBox(width: 6),
          Text(
            'Ambiente Corporativo Seguro',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: CoresAquisio.textoSuave,
            ),
          ),
        ],
      ),
    );
  }
}
