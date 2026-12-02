import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../data/auth_api_client.dart';
import '../../repository/auth_repository.dart';
import '../tema/cores.dart';
import '../widgets/fundo_quadriculado.dart';
import '../widgets/marca_aquisio.dart';

/// Solicitação de recuperação de senha por e-mail corporativo.
///
/// Mantém sempre a mesma mensagem de confirmação após o envio, evitando expor
/// se o endereço informado existe ou não no cadastro.
class TelaEsqueciSenha extends StatefulWidget {
  const TelaEsqueciSenha({super.key, this.emailInicial});

  /// E-mail preenchido previamente na tela de login, quando houver.
  final String? emailInicial;

  @override
  State<TelaEsqueciSenha> createState() => _TelaEsqueciSenhaState();
}

/// Estado que controla o formulário de solicitação de recuperação e o cronômetro de reenvio.
class _TelaEsqueciSenhaState extends State<TelaEsqueciSenha> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _emailController;

  // Alterna entre formulário e confirmação, controla a espera de 60s para reenvio e erros do servidor.
  bool _enviado = false;
  bool _carregando = false;
  int _segundosRestantes = 60;
  String _ultimoEmail = '';
  String? _erroGeral;
  AutovalidateMode _modoValidacao = AutovalidateMode.disabled;
  Timer? _cronometro;

  // Expressão básica para validar o formato do e-mail antes de consultar o servidor.
  static final _padraoEmail = RegExp(r'^\S+@\S+(\.\S+)?$');

  static const _estiloCampo = TextStyle(
    fontSize: 15,
    color: CoresAquisio.texto,
  );

  // Define a cor do ícone do campo conforme o estado de erro, foco ou repouso.
  static final WidgetStateColor _corIcone = WidgetStateColor.resolveWith((
    estados,
  ) {
    if (estados.contains(WidgetState.error)) return CoresAquisio.erro;
    if (estados.contains(WidgetState.focused)) return CoresAquisio.primaria;
    return CoresAquisio.textoSuave;
  });

  /// Inicializa o controlador com o e-mail preenchido na tela de login, se houver.
  @override
  void initState() {
    super.initState();
    _emailController = TextEditingController(text: widget.emailInicial ?? '');
  }

  /// Cancela o cronômetro de reenvio e libera o controlador ao sair da tela.
  @override
  void dispose() {
    _cronometro?.cancel();
    _emailController.dispose();
    super.dispose();
  }

  /// Verifica preenchimento e formato básico do e-mail para envio do link.
  String? _validarEmail(String? valor) {
    final email = valor?.trim() ?? '';
    if (email.isEmpty) return 'Informe seu e-mail corporativo.';
    if (!_padraoEmail.hasMatch(email)) {
      return 'Digite um e-mail corporativo válido.';
    }
    return null;
  }

  /// Inicia a contagem regressiva de 60 segundos antes de liberar o reenvio do link.
  void _iniciarContagemReenvio() {
    // Cancela eventual cronômetro anterior para não acumular contagens simultâneas.
    _cronometro?.cancel();
    setState(() => _segundosRestantes = 60);

    _cronometro = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_segundosRestantes <= 1) {
        timer.cancel();
        setState(() => _segundosRestantes = 0);
      } else {
        setState(() => _segundosRestantes -= 1);
      }
    });
  }

  /// Solicita ao servidor o envio do link de redefinição de senha por e-mail.
  Future<void> _solicitarLink() async {
    FocusScope.of(context).unfocus();

    // Mantém validação manual até a primeira tentativa; depois valida a cada digitação.
    if (!_formKey.currentState!.validate()) {
      setState(() => _modoValidacao = AutovalidateMode.onUserInteraction);
      return;
    }

    setState(() {
      _carregando = true;
      _erroGeral = null;
    });

    // Exibe a confirmação neutra e inicia a espera de 60s para reenvio.
    final email = _emailController.text.trim();
    try {
      await AuthRepository.instance.solicitarRecuperacaoSenha(email);
      if (!mounted) return;

      setState(() {
        _carregando = false;
        _ultimoEmail = email;
        _enviado = true;
      });
      _iniciarContagemReenvio();
    } on AuthApiException catch (e) {
      if (!mounted) return;
      // Exibe falha específica retornada pelo servidor (por exemplo, indisponibilidade ou limite).
      setState(() {
        _carregando = false;
        _erroGeral = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _carregando = false;
        _erroGeral = 'Não foi possível solicitar a recuperação de senha.';
      });
    }
  }

  /// Reenvia a solicitação de recuperação após o término da contagem regressiva de 60s.
  Future<void> _reenviarLink() async {
    // Bloqueia reenvio antes do término do tempo de espera ou durante outra chamada.
    if (_segundosRestantes > 0 || _carregando || _ultimoEmail.isEmpty) return;

    setState(() {
      _carregando = true;
      _erroGeral = null;
    });

    try {
      await AuthRepository.instance.solicitarRecuperacaoSenha(_ultimoEmail);
      if (!mounted) return;

      setState(() => _carregando = false);
      _iniciarContagemReenvio();

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Nova solicitação de recuperação enviada.'),
          backgroundColor: CoresAquisio.primaria,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } on AuthApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _carregando = false;
        _erroGeral = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _carregando = false;
        _erroGeral = 'Não foi possível reenviar a solicitação no momento.';
      });
    }
  }

  /// Monta a tela responsiva com fundo quadriculado, marca e cartão central.
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: CoresAquisio.fundo,
      body: FundoQuadriculado(
        child: SafeArea(
          // Centraliza marca, cartão e rodapé verticalmente em telas mais altas.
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
                child: Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: 440,
                      minHeight: (constraints.maxHeight - 48).clamp(
                        0.0,
                        double.infinity,
                      ),
                    ),
                    child: IntrinsicHeight(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Spacer(flex: 1),
                          const Center(
                            child: MarcaAquisio(
                              alturaLogo: 46,
                              tamanhoNome: 30,
                            ),
                          ),
                          const SizedBox(height: 24),
                          _cartaoRecuperacao(),
                          const Spacer(flex: 2),
                          _rodape(),
                        ],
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

  /// Alterna o conteúdo do cartão entre o formulário de solicitação e a confirmação de envio.
  Widget _cartaoRecuperacao() {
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
      child: _enviado ? _conteudoConfirmacao() : _conteudoFormulario(),
    );
  }

  /// Constrói o formulário com campo de e-mail, alerta de erro e botão de envio.
  Widget _conteudoFormulario() {
    return Form(
      key: _formKey,
      autovalidateMode: _modoValidacao,
      child: AutofillGroup(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Recuperar Senha',
              style: TextStyle(
                fontFamily: 'Montserrat',
                fontSize: 21,
                fontWeight: FontWeight.w700,
                color: CoresAquisio.texto,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Acesso Corporativo',
              style: TextStyle(fontSize: 13, color: CoresAquisio.textoSuave),
            ),
            const SizedBox(height: 16),
            const Text(
              'Insira o seu e-mail corporativo cadastrado. Enviaremos um link de segurança com validade de 1 hora para a redefinição da sua senha.',
              style: TextStyle(
                fontSize: 13.5,
                height: 1.45,
                color: CoresAquisio.textoSecundario,
              ),
            ),
            if (_erroGeral != null) ...[
              const SizedBox(height: 16),
              _alertaErro(_erroGeral!),
            ],
            const SizedBox(height: 22),
            const Text(
              'E-mail corporativo',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: CoresAquisio.textoSecundario,
              ),
            ),
            const SizedBox(height: 8),
            TextFormField(
              controller: _emailController,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.done,
              autofillHints: const [AutofillHints.email],
              autocorrect: false,
              enableSuggestions: false,
              style: _estiloCampo,
              decoration: _decoracaoEmail(),
              validator: _validarEmail,
              onFieldSubmitted: (_) => _solicitarLink(),
            ),
            const SizedBox(height: 24),
            _botaoPrimario(
              rotulo: 'Enviar link de recuperação',
              acao: _carregando ? null : _solicitarLink,
            ),
            const SizedBox(height: 12),
            Center(
              child: TextButton.icon(
                onPressed: _carregando
                    ? null
                    : () => Navigator.of(context).pop(),
                icon: const Icon(Icons.arrow_back_rounded, size: 17),
                label: const Text(
                  'Voltar para o login',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
                style: TextButton.styleFrom(
                  foregroundColor: CoresAquisio.primaria,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Exibe a confirmação neutra de envio, o contador de espera e o botão de reenvio.
  Widget _conteudoConfirmacao() {
    // Só libera o reenvio quando a contagem de 60s zera e nenhuma chamada está em andamento.
    final podeReenviar = _segundosRestantes == 0 && !_carregando;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: CoresAquisio.primariaClara,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: CoresAquisio.infoBorda),
            ),
            child: SvgPicture.asset(
              'assets/icones/iconeEmail.svg',
              width: 24,
              height: 24,
              colorFilter: const ColorFilter.mode(
                CoresAquisio.primaria,
                BlendMode.srcIn,
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),
        const Text(
          'Verifique seu E-mail',
          style: TextStyle(
            fontFamily: 'Montserrat',
            fontSize: 21,
            fontWeight: FontWeight.w700,
            color: CoresAquisio.texto,
          ),
        ),
        const SizedBox(height: 4),
        const Text(
          'Acesso Corporativo',
          style: TextStyle(fontSize: 13, color: CoresAquisio.textoSuave),
        ),
        const SizedBox(height: 16),
        // Mensagem propositalmente neutra para não revelar se o e-mail existe no cadastro.
        Text.rich(
          TextSpan(
            style: const TextStyle(
              fontSize: 13.5,
              height: 1.5,
              color: CoresAquisio.textoSecundario,
            ),
            children: [
              const TextSpan(text: 'Se o e-mail '),
              TextSpan(
                text: _ultimoEmail,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  color: CoresAquisio.texto,
                ),
              ),
              const TextSpan(
                text:
                    ' estiver cadastrado, enviamos um link seguro para você redefinir sua senha. Verifique também sua caixa de spam.',
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: CoresAquisio.superficieCampo,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: CoresAquisio.borda),
          ),
          child: Row(
            children: [
              const Icon(
                Icons.schedule_rounded,
                size: 17,
                color: CoresAquisio.textoSuave,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _segundosRestantes > 0
                      ? 'Você poderá solicitar outro link em ${_segundosRestantes}s.'
                      : 'Você já pode solicitar o envio de um novo link.',
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: CoresAquisio.textoSuave,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 22),
        if (podeReenviar)
          _botaoPrimario(rotulo: 'Solicitar novo link', acao: _reenviarLink)
        else
          OutlinedButton(
            onPressed: null,
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(50),
              side: const BorderSide(color: CoresAquisio.borda),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: const Text(
              'Solicitar novo link',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
            ),
          ),
        const SizedBox(height: 10),
        Center(
          child: TextButton.icon(
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.arrow_back_rounded, size: 17),
            label: const Text(
              'Voltar para o login',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
            style: TextButton.styleFrom(
              foregroundColor: CoresAquisio.textoSecundario,
            ),
          ),
        ),
      ],
    );
  }

  /// Exibe a caixa de erro quando a solicitação falha no servidor ou por falta de rede.
  Widget _alertaErro(String mensagem) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: CoresAquisio.erroFundo,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: CoresAquisio.erroBorda),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SvgPicture.asset(
            'assets/icones/iconeAlerta.svg',
            width: 18,
            height: 18,
            fit: BoxFit.contain,
            colorFilter: const ColorFilter.mode(
              CoresAquisio.erro,
              BlendMode.srcIn,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              mensagem,
              style: const TextStyle(
                fontSize: 13,
                color: CoresAquisio.erroTexto,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Botão principal com indicador de carregamento enquanto aguarda resposta do servidor.
  Widget _botaoPrimario({required String rotulo, required VoidCallback? acao}) {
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
        onPressed: acao,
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
            : Text(
                rotulo,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontFamily: 'Montserrat',
                  fontSize: 15.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.2,
                ),
              ),
      ),
    );
  }

  /// Decoração padronizada do campo de e-mail.
  InputDecoration _decoracaoEmail() {
    OutlineInputBorder borda(Color cor, [double largura = 1.0]) {
      return OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: cor, width: largura),
      );
    }

    return InputDecoration(
      hintText: 'nome@empresa.com.br',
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
              'assets/icones/iconeEmail.svg',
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

  /// Rodapé institucional exibido na base da tela de recuperação.
  Widget _rodape() {
    return Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          SvgPicture.asset(
            'assets/icones/iconeSenha.svg',
            width: 14,
            height: 14,
            fit: BoxFit.contain,
            colorFilter: const ColorFilter.mode(
              CoresAquisio.textoSuave,
              BlendMode.srcIn,
            ),
          ),
          const SizedBox(width: 6),
          const Flexible(
            child: Text(
              'Ambiente Corporativo Seguro',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: CoresAquisio.textoSuave,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
