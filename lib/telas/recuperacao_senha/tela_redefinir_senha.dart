import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../data/auth_api_client.dart';
import '../../repository/auth_repository.dart';
import '../tema/cores.dart';
import '../widgets/fundo_quadriculado.dart';
import '../widgets/marca_aquisio.dart';
import '../widgets/requisitos_senha.dart';

/// Cadastro de nova senha a partir do link seguro de recuperação recebido por e-mail.
class TelaRedefinirSenha extends StatefulWidget {
  const TelaRedefinirSenha({
    super.key,
    this.token,
    this.linkValido = true,
    this.motivoInvalido,
  });

  /// Token único contido no link de recuperação.
  final String? token;

  /// Define se o token de redefinição permanece válido no servidor.
  final bool linkValido;

  /// Mensagem exibida quando o link expirou ou foi substituído.
  final String? motivoInvalido;

  @override
  State<TelaRedefinirSenha> createState() => _TelaRedefinirSenhaState();
}

// Etapas possíveis da tela de redefinição de senha por link.
enum _EstadoRedefinicao { formulario, invalido, concluido }

class _TelaRedefinirSenhaState extends State<TelaRedefinirSenha> {
  final _formKey = GlobalKey<FormState>();
  final _novaSenhaController = TextEditingController();
  final _confirmacaoController = TextEditingController();

  // Controla a etapa exibida, visibilidade das senhas, validação ao digitar e erro geral.
  late _EstadoRedefinicao _estado;
  bool _mostrarNovaSenha = false;
  bool _mostrarConfirmacao = false;
  bool _tentouSubmeter = false;
  bool _carregando = false;
  String? _erroGeral;

  static const _estiloCampo = TextStyle(
    fontSize: 15,
    color: CoresAquisio.texto,
  );

  // Define a cor do ícone do campo conforme erro, foco ou estado padrão.
  static final WidgetStateColor _corIcone = WidgetStateColor.resolveWith((
    estados,
  ) {
    if (estados.contains(WidgetState.error)) return CoresAquisio.erro;
    if (estados.contains(WidgetState.focused)) return CoresAquisio.primaria;
    return CoresAquisio.textoSuave;
  });

  /// Define a etapa inicial da tela conforme a validade do link recebido.
  @override
  void initState() {
    super.initState();
    // Se o link já chegou marcado como inválido ou expirado, vai direto para a tela de aviso.
    _estado = widget.linkValido
        ? _EstadoRedefinicao.formulario
        : _EstadoRedefinicao.invalido;
  }

  /// Libera os controladores da nova senha e da confirmação ao sair da tela.
  @override
  void dispose() {
    _novaSenhaController.dispose();
    _confirmacaoController.dispose();
    super.dispose();
  }

  /// Verifica se a nova senha cumpre todos os requisitos mínimos de segurança.
  String? _validarNovaSenha(String? valor) {
    final senha = valor ?? '';
    if (senha.isEmpty) return 'Informe a nova senha.';
    if (!RequisitosSenha.atendeTodas(senha)) {
      return 'A senha ainda não cumpre todos os requisitos mínimos.';
    }
    return null;
  }

  /// Garante que a confirmação coincida exatamente com a nova senha digitada.
  String? _validarConfirmacao(String? valor) {
    final confirmacao = valor ?? '';
    if (confirmacao.isEmpty) return 'Confirme a nova senha.';
    if (confirmacao != _novaSenhaController.text) {
      return 'As senhas precisam ser iguais.';
    }
    return null;
  }

  /// Envia o token e a nova senha ao servidor e muda a tela para concluído, inválido ou erro.
  Future<void> _redefinirSenha() async {
    FocusScope.of(context).unfocus();
    // Ativa validação contínua ao digitar e limpa erro anterior antes de validar.
    setState(() {
      _tentouSubmeter = true;
      _erroGeral = null;
    });

    if (!_formKey.currentState!.validate()) return;

    setState(() => _carregando = true);
    try {
      await AuthRepository.instance.redefinirSenha(
        token: widget.token ?? '',
        novaSenha: _novaSenhaController.text,
        confirmacao: _confirmacaoController.text,
      );
      if (!mounted) return;

      // Troca o cartão para a confirmação final após o servidor aceitar a nova senha.
      setState(() {
        _carregando = false;
        _estado = _EstadoRedefinicao.concluido;
      });
    } on AuthApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _carregando = false;
        // Códigos 400, 404 ou 410 indicam link expirado, já usado ou substituído.
        if (e.statusCode == 400 || e.statusCode == 404 || e.statusCode == 410) {
          _estado = _EstadoRedefinicao.invalido;
        } else {
          _erroGeral = e.message;
        }
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _carregando = false;
        _erroGeral = 'Não foi possível redefinir a senha no momento.';
      });
    }
  }

  /// Fecha as telas intermediárias da recuperação e volta para a tela de login.
  void _voltarParaLogin() {
    Navigator.of(context).popUntil((rota) => rota.isFirst);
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
                          _construirCartao(),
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

  /// Seleciona o conteúdo do cartão conforme a etapa atual (formulário, inválido ou concluído).
  Widget _construirCartao() {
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
      child: switch (_estado) {
        _EstadoRedefinicao.formulario => _conteudoFormulario(),
        _EstadoRedefinicao.invalido => _conteudoLinkInvalido(),
        _EstadoRedefinicao.concluido => _conteudoConcluido(),
      },
    );
  }

  /// Formulário de cadastro da nova senha com validação em tempo real dos requisitos.
  Widget _conteudoFormulario() {
    return Form(
      key: _formKey,
      autovalidateMode: _tentouSubmeter
          ? AutovalidateMode.onUserInteraction
          : AutovalidateMode.disabled,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'Nova Senha',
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
            'Crie uma nova senha segura para continuar acessando sua conta corporativa.',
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
          const SizedBox(height: 20),
          _rotulo('Nova senha'),
          const SizedBox(height: 8),
          TextFormField(
            controller: _novaSenhaController,
            obscureText: !_mostrarNovaSenha,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.newPassword],
            autocorrect: false,
            enableSuggestions: false,
            style: _estiloCampo,
            onChanged: (_) => setState(() {}),
            decoration: _decoracaoSenha(
              dica: 'Mínimo de 12 caracteres',
              visivel: _mostrarNovaSenha,
              aoAlternar: () =>
                  setState(() => _mostrarNovaSenha = !_mostrarNovaSenha),
            ),
            validator: _validarNovaSenha,
          ),
          const SizedBox(height: 12),
          // Lista visual das regras de segurança; destaca pendências após tentativa de envio.
          RequisitosSenha(
            senha: _novaSenhaController.text,
            destacarPendencias: _tentouSubmeter,
          ),
          const SizedBox(height: 18),
          _rotulo('Confirmar nova senha'),
          const SizedBox(height: 8),
          TextFormField(
            controller: _confirmacaoController,
            obscureText: !_mostrarConfirmacao,
            textInputAction: TextInputAction.done,
            autofillHints: const [AutofillHints.newPassword],
            autocorrect: false,
            enableSuggestions: false,
            style: _estiloCampo,
            onChanged: (_) {
              if (_tentouSubmeter) setState(() {});
            },
            decoration: _decoracaoSenha(
              dica: 'Repita a nova senha',
              visivel: _mostrarConfirmacao,
              aoAlternar: () =>
                  setState(() => _mostrarConfirmacao = !_mostrarConfirmacao),
            ),
            validator: _validarConfirmacao,
            onFieldSubmitted: (_) => _redefinirSenha(),
          ),
          const SizedBox(height: 24),
          _botaoPrimario(
            rotulo: 'Redefinir senha',
            acao: _carregando ? null : _redefinirSenha,
          ),
          const SizedBox(height: 12),
          Center(
            child: TextButton(
              onPressed: _carregando ? null : _voltarParaLogin,
              style: TextButton.styleFrom(
                foregroundColor: CoresAquisio.textoSecundario,
              ),
              child: const Text(
                'Cancelar e voltar para o login',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Mensagem exibida quando o link de recuperação expirou ou é inválido.
  Widget _conteudoLinkInvalido() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 48,
          height: 48,
          alignment: Alignment.centerLeft,
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: CoresAquisio.erroFundo,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: CoresAquisio.erroBorda),
            ),
            child: const Icon(
              Icons.link_off_rounded,
              color: CoresAquisio.erro,
              size: 24,
            ),
          ),
        ),
        const SizedBox(height: 16),
        const Text(
          'Link Indisponível',
          style: TextStyle(
            fontFamily: 'Montserrat',
            fontSize: 21,
            fontWeight: FontWeight.w700,
            color: CoresAquisio.texto,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          widget.motivoInvalido ??
              'Este link expirou ou foi substituído por uma solicitação mais recente.',
          style: const TextStyle(
            fontSize: 14,
            height: 1.5,
            color: CoresAquisio.textoSecundario,
          ),
        ),
        const SizedBox(height: 24),
        // Volta para a tela anterior (solicitação de recuperação) para gerar um novo link.
        _botaoPrimario(
          rotulo: 'Solicitar novo link',
          acao: () => Navigator.of(context).pop(),
        ),
        const SizedBox(height: 10),
        Center(
          child: TextButton(
            onPressed: _voltarParaLogin,
            child: const Text(
              'Voltar para o login',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
          ),
        ),
      ],
    );
  }

  /// Confirmação exibida após concluir a redefinição de senha com sucesso.
  Widget _conteudoConcluido() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: CoresAquisio.sucessoFundo,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: CoresAquisio.sucessoBorda),
            ),
            child: const Icon(
              Icons.check_circle_outline_rounded,
              color: CoresAquisio.sucesso,
              size: 24,
            ),
          ),
        ),
        const SizedBox(height: 16),
        const Text(
          'Senha Redefinida',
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
        const SizedBox(height: 14),
        const Text(
          'Sua senha foi redefinida com sucesso. Agora você já pode acessar sua conta corporativa com a nova senha.',
          style: TextStyle(
            fontSize: 14,
            height: 1.5,
            color: CoresAquisio.textoSecundario,
          ),
        ),
        const SizedBox(height: 24),
        _botaoPrimario(rotulo: 'Ir para o login', acao: _voltarParaLogin),
      ],
    );
  }

  /// Caixa de alerta exibida quando ocorre erro no servidor ou de conexão.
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

  /// Botão principal com indicador de carregamento durante o envio.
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
                style: const TextStyle(
                  fontFamily: 'Montserrat',
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.3,
                ),
              ),
      ),
    );
  }

  /// Rótulo padronizado exibido acima dos campos de senha.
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

  /// Decoração padronizada dos campos de senha com alternância de visibilidade.
  InputDecoration _decoracaoSenha({
    required String dica,
    required bool visivel,
    required VoidCallback aoAlternar,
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
              'assets/icones/iconeSenha.svg',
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
      suffixIcon: IconButton(
        onPressed: aoAlternar,
        tooltip: visivel ? 'Ocultar senha' : 'Mostrar senha',
        splashRadius: 20,
        icon: SvgPicture.asset(
          visivel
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

  /// Rodapé institucional exibido na base da tela.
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
