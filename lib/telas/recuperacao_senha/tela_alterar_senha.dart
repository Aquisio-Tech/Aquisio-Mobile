import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../data/auth_api_client.dart';
import '../../repository/auth_repository.dart';
import '../tema/cores.dart';
import '../widgets/fundo_quadriculado.dart';
import '../widgets/requisitos_senha.dart';

/// Tela de alteração de senha da conta corporativa a partir do perfil autenticado.
///
/// Valida requisitos mínimos de segurança ([RequisitosSenha]), impede reutilização
/// da senha atual e envia a troca para `POST /api/auth/alterar-senha`.
class TelaAlterarSenha extends StatefulWidget {
  const TelaAlterarSenha({super.key});

  @override
  State<TelaAlterarSenha> createState() => _TelaAlterarSenhaState();
}

/// Estado da tela de alteração de senha com validação da política de complexidade.
class _TelaAlterarSenhaState extends State<TelaAlterarSenha> {
  final _formKey = GlobalKey<FormState>();
  final _senhaAtualController = TextEditingController();
  final _novaSenhaController = TextEditingController();
  final _confirmacaoController = TextEditingController();

  // Controla visibilidade das senhas, destaque de pendências e envio em andamento.
  bool _mostrarAtual = false;
  bool _mostrarNova = false;
  bool _mostrarConfirmacao = false;
  bool _tentouSubmeter = false;
  bool _carregando = false;

  static const _estiloCampo = TextStyle(
    fontSize: 15,
    color: CoresAquisio.texto,
  );

  // Adapta a cor do ícone do campo conforme erro, foco ou estado padrão.
  static final WidgetStateColor _corIcone = WidgetStateColor.resolveWith((
    estados,
  ) {
    if (estados.contains(WidgetState.error)) return CoresAquisio.erro;
    if (estados.contains(WidgetState.focused)) return CoresAquisio.primaria;
    return CoresAquisio.textoSuave;
  });

  /// Libera os controladores das senhas ao sair da tela.
  @override
  void dispose() {
    _senhaAtualController.dispose();
    _novaSenhaController.dispose();
    _confirmacaoController.dispose();
    super.dispose();
  }

  /// Garante que a senha atual tenha sido informada antes do envio.
  String? _validarSenhaAtual(String? valor) {
    if (valor == null || valor.isEmpty) return 'Informe sua senha atual.';
    return null;
  }

  /// Aplica a política de complexidade ([RequisitosSenha]) e impede reutilizar a senha atual.
  String? _validarNovaSenha(String? valor) {
    final senha = valor ?? '';
    if (senha.isEmpty) return 'Informe a nova senha.';
    if (!RequisitosSenha.atendeTodas(senha)) {
      return 'A nova senha deve atender a todos os requisitos mínimos.';
    }
    if (senha == _senhaAtualController.text && senha.isNotEmpty) {
      return 'A nova senha deve ser diferente da senha atual.';
    }
    return null;
  }

  /// Confere se a confirmação digitada coincide exatamente com a nova senha.
  String? _validarConfirmacao(String? valor) {
    final confirmacao = valor ?? '';
    if (confirmacao.isEmpty) return 'Confirme a nova senha.';
    if (confirmacao != _novaSenhaController.text) {
      return 'A confirmação da nova senha não confere.';
    }
    return null;
  }

  /// Envia a alteração de senha para o servidor e retorna ao Perfil em caso de sucesso.
  Future<void> _salvarSenha() async {
    FocusScope.of(context).unfocus();
    // Libera a validação contínua enquanto digita após a primeira tentativa de envio.
    setState(() => _tentouSubmeter = true);

    if (!_formKey.currentState!.validate()) return;

    setState(() => _carregando = true);
    try {
      await AuthRepository.instance.alterarSenha(
        senhaAtual: _senhaAtualController.text,
        novaSenha: _novaSenhaController.text,
        confirmacao: _confirmacaoController.text,
      );
      if (!mounted) return;

      setState(() => _carregando = false);
      // Exibe confirmação na tela e sinaliza sucesso para a tela de Perfil.
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Senha alterada com sucesso!'),
          backgroundColor: CoresAquisio.sucesso,
          behavior: SnackBarBehavior.floating,
        ),
      );
      Navigator.of(context).pop(true);
    } on AuthApiException catch (e) {
      if (!mounted) return;
      // Exibe a mensagem de erro retornada pelo servidor (por exemplo, senha atual incorreta).
      setState(() => _carregando = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.message),
          backgroundColor: CoresAquisio.erro,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (_) {
      if (!mounted) return;
      // Mensagem padrão para falhas inesperadas de conexão ou leitura dos dados.
      setState(() => _carregando = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Não foi possível alterar a senha no momento.'),
          backgroundColor: CoresAquisio.erro,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  /// Monta o formulário de troca de senha com validação em tempo real dos requisitos.
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: CoresAquisio.fundo,
      appBar: AppBar(
        backgroundColor: CoresAquisio.superficie,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          onPressed: () => Navigator.of(context).pop(),
          tooltip: 'Voltar',
          icon: const Icon(
            Icons.arrow_back_rounded,
            color: CoresAquisio.texto,
          ),
        ),
        title: const Text(
          'Trocar Senha',
          style: TextStyle(
            fontFamily: 'Montserrat',
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: CoresAquisio.texto,
          ),
        ),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, color: CoresAquisio.borda),
        ),
      ),
      body: FundoQuadriculado(
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 26,
                  ),
                  decoration: BoxDecoration(
                    color: CoresAquisio.superficie,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: CoresAquisio.borda),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x0A0F172A),
                        blurRadius: 24,
                        offset: Offset(0, 10),
                      ),
                    ],
                  ),
                  // Validação automática ao digitar começa apenas após a primeira tentativa de envio.
                  child: Form(
                    key: _formKey,
                    autovalidateMode: _tentouSubmeter
                        ? AutovalidateMode.onUserInteraction
                        : AutovalidateMode.disabled,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text(
                          'Segurança da Conta',
                          style: TextStyle(
                            fontFamily: 'Montserrat',
                            fontSize: 19,
                            fontWeight: FontWeight.w700,
                            color: CoresAquisio.texto,
                          ),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'Informe sua senha atual e defina uma nova senha seguindo a política de segurança corporativa.',
                          style: TextStyle(
                            fontSize: 13.5,
                            height: 1.45,
                            color: CoresAquisio.textoSuave,
                          ),
                        ),
                        const SizedBox(height: 22),
                        _rotulo('Senha atual'),
                        const SizedBox(height: 8),
                        TextFormField(
                          controller: _senhaAtualController,
                          obscureText: !_mostrarAtual,
                          textInputAction: TextInputAction.next,
                          autofillHints: const [AutofillHints.password],
                          autocorrect: false,
                          enableSuggestions: false,
                          style: _estiloCampo,
                          decoration: _decoracaoSenha(
                            dica: 'Informe sua senha atual',
                            visivel: _mostrarAtual,
                            aoAlternar: () => setState(
                              () => _mostrarAtual = !_mostrarAtual,
                            ),
                          ),
                          validator: _validarSenhaAtual,
                        ),
                        const SizedBox(height: 18),
                        // Atualiza a tela ao digitar para manter a lista de requisitos em tempo real.
                        _rotulo('Nova senha'),
                        const SizedBox(height: 8),
                        TextFormField(
                          controller: _novaSenhaController,
                          obscureText: !_mostrarNova,
                          textInputAction: TextInputAction.next,
                          autofillHints: const [AutofillHints.newPassword],
                          autocorrect: false,
                          enableSuggestions: false,
                          style: _estiloCampo,
                          onChanged: (_) => setState(() {}),
                          decoration: _decoracaoSenha(
                            dica: 'Mínimo de 12 caracteres',
                            visivel: _mostrarNova,
                            aoAlternar: () =>
                                setState(() => _mostrarNova = !_mostrarNova),
                          ),
                          validator: _validarNovaSenha,
                        ),
                        const SizedBox(height: 12),
                        // Lista visual dos requisitos mínimos; destaca pendências após tentativa de envio.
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
                          decoration: _decoracaoSenha(
                            dica: 'Repita a nova senha',
                            visivel: _mostrarConfirmacao,
                            aoAlternar: () => setState(
                              () =>
                                  _mostrarConfirmacao = !_mostrarConfirmacao,
                            ),
                          ),
                          validator: _validarConfirmacao,
                          onFieldSubmitted: (_) => _salvarSenha(),
                        ),
                        const SizedBox(height: 24),
                        Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(12),
                            boxShadow: [
                              BoxShadow(
                                color: CoresAquisio.primaria.withValues(
                                  alpha: 0.28,
                                ),
                                blurRadius: 12,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: FilledButton(
                            onPressed: _carregando ? null : _salvarSenha,
                            style: FilledButton.styleFrom(
                              backgroundColor: CoresAquisio.primaria,
                              foregroundColor: Colors.white,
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
                                      valueColor: AlwaysStoppedAnimation<Color>(
                                        Colors.white,
                                      ),
                                    ),
                                  )
                                : const Text(
                                    'Salvar nova senha',
                                    style: TextStyle(
                                      fontFamily: 'Montserrat',
                                      fontSize: 16,
                                      fontWeight: FontWeight.w700,
                                    ),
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

  /// Decoração padronizada dos campos de senha com ícone e alternância de visibilidade.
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
}

