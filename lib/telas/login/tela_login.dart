import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../data/auth_api_client.dart';
import '../../model/sessao.dart';
import '../../repository/auth_repository.dart';
import '../estabelecimento/tela_selecao_estabelecimento.dart';
import '../inicio/tela_inicio.dart';
import '../recuperacao_senha/tela_esqueci_senha.dart';
import '../tema/cores.dart';
import '../widgets/fundo_quadriculado.dart';
import '../widgets/marca_aquisio.dart';

/// Tela principal de autenticação corporativa do funcionário e gestor.
class TelaLogin extends StatefulWidget {
  const TelaLogin({
    super.key,
    this.estabelecimentosDisponiveis = const [],
    this.authRepository,
    this.mensagemInicial,
  });

  /// Unidades vinculadas ao usuário para seleção após o login quando houver mais de uma.
  final List<OpcaoEstabelecimento> estabelecimentosDisponiveis;

  /// Repositório de autenticação (permite usar um repositório simulado nos testes).
  final AuthRepository? authRepository;

  /// Mensagem informativa exibida ao redirecionar por sessão expirada.
  final String? mensagemInicial;

  @override
  State<TelaLogin> createState() => _TelaLoginState();
}

/// Estado da tela de login responsável por formulário, autenticação e restauração de sessão.
class _TelaLoginState extends State<TelaLogin> {
  // Chave do formulário e controladores dos campos de entrada.
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _senhaController = TextEditingController();

  // Estados visuais e de erro exibidos durante o login.
  bool _senhaVisivel = false;
  bool _manterConectado = false; // Controla se a sessão permanece salva ao fechar o aplicativo ("Lembrar-me").
  bool _carregando = false; // Mostra indicador de carregamento e evita duplo clique em "Entrar".
  bool _acessoBloqueado = false; // Indica conta bloqueada por excesso de tentativas (HTTP 423).
  bool _erroConexao = false; // Diferencia queda de conexão de credenciais inválidas.
  int? _tentativasRestantes; // Quantidade restante antes do bloqueio temporário.
  String? _mensagemAlerta; // Texto exibido na faixa de erro acima dos campos.

  /// Ativa validação em tempo real apenas após a primeira tentativa com erro.
  AutovalidateMode _modoValidacao = AutovalidateMode.disabled;

  /// Expressão regular simples para validação sintática do e-mail corporativo.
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

  /// Exibe alerta inicial e tenta restaurar a sessão salva ("Lembrar-me") após a tela montar.
  @override
  void initState() {
    super.initState();
    _mensagemAlerta = widget.mensagemInicial; // Exibe o motivo quando redirecionado por sessão expirada.
    if (widget.authRepository == null && widget.mensagemInicial == null) {
      // Aguarda a tela montar antes de navegar caso exista uma sessão salva.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _tentarRestaurarSessaoSalva();
      });
    }
  }

  /// Restaura a sessão persistida ("Lembrar-me") e redireciona direto para a tela inicial.
  Future<void> _tentarRestaurarSessaoSalva() async {
    final repositorio = widget.authRepository ?? AuthRepository.instance; // Permite usar um repositório simulado nos testes.
    final sessaoSalva = await repositorio.restaurarSessaoAtiva(); // Lê a sessão salva e valida com o servidor ou banco local.
    if (sessaoSalva == null || !mounted) return;

    Navigator.of(context).pushReplacement( // Substitui a tela de login pela inicial para não voltar com o botão Voltar.
      MaterialPageRoute<void>(
        builder: (_) => TelaInicio(
          sessao: sessaoSalva,
          estabelecimentos: widget.estabelecimentosDisponiveis,
        ),
      ),
    );
  }

  /// Libera os controladores dos campos de e-mail e senha ao sair do login.
  @override
  void dispose() {
    _emailController.dispose();
    _senhaController.dispose();
    super.dispose();
  }

  /// Valida o preenchimento e o formato do e-mail corporativo.
  String? _validarEmail(String? valor) {
    final email = valor?.trim() ?? '';
    if (email.isEmpty) return 'Informe seu e-mail corporativo.';
    if (!_padraoEmail.hasMatch(email)) {
      return 'Digite um e-mail corporativo válido.';
    }
    return null;
  }

  /// Valida se a senha foi informada.
  String? _validarSenha(String? valor) {
    if (valor == null || valor.isEmpty) return 'Informe sua senha.';
    return null;
  }

  /// Autentica na API, seleciona a unidade quando única e navega para a tela inicial ou seleção de estabelecimento.
  Future<void> _entrar() async {
    // 1. Fecha o teclado e valida todos os campos; ativa validação ao digitar se falhar.
    FocusScope.of(context).unfocus();

    if (!_formKey.currentState!.validate()) { // Passa a validar enquanto digita após a primeira falha.
      setState(() => _modoValidacao = AutovalidateMode.onUserInteraction);
      return;
    }

    // 2. Estado de carregamento: desabilita botão Entrar e limpa alertas anteriores.
    setState(() {
      _carregando = true;
      _mensagemAlerta = null;
      _acessoBloqueado = false;
      _erroConexao = false;
      _tentativasRestantes = null;
    });

    final repositorio = widget.authRepository ?? AuthRepository.instance;
    final email = _emailController.text.trim();
    final senha = _senhaController.text;

    // 3. Autentica o usuário e busca os estabelecimentos vinculados.
    try {
      final resultado = await repositorio.login( // Valida credenciais, grava tokens e baixa unidades vinculadas.
        email: email,
        senha: senha,
        manterConectado: _manterConectado,
        estabelecimentosPadrao: widget.estabelecimentosDisponiveis,
      );

      if (!mounted) return;
      setState(() => _carregando = false);

      final sessaoBase = resultado.sessao;
      final unidades = resultado.estabelecimentos;

      // Quando há múltiplas unidades, exige escolha antes de carregar os dados da tela inicial.
      if (unidades.length > 1) { // Direciona para a escolha de estabelecimento se o usuário atua em mais de uma unidade.
        Navigator.of(context).pushReplacement(
          MaterialPageRoute<void>(
            builder: (_) => TelaSelecaoEstabelecimento(
              sessao: sessaoBase,
              estabelecimentos: unidades,
            ),
          ),
        );
        return;
      }

      // 4. Com unidade única (ou nenhuma), segue direto para TelaInicio substituindo o login.
      final unica = unidades.firstOrNull; // Preenche automaticamente o estabelecimento único na sessão.
      final sessaoFinal = Sessao(
        usuarioId: sessaoBase.usuarioId,
        nome: sessaoBase.nome,
        email: sessaoBase.email,
        perfil: sessaoBase.perfil,
        permissoes: sessaoBase.permissoes,
        empresaId: sessaoBase.empresaId,
        departamentoId: sessaoBase.departamentoId,
        departamentoNome: sessaoBase.departamentoNome,
        departamentoCodigo: sessaoBase.departamentoCodigo,
        estabelecimentoId: sessaoBase.estabelecimentoId ?? unica?.id,
        estabelecimentoNome:
            sessaoBase.estabelecimentoNome ?? unica?.nomeFormatado,
        ultimaSincronizacao: sessaoBase.ultimaSincronizacao,
      );

      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => TelaInicio(
            sessao: sessaoFinal,
            estabelecimentos: unidades,
          ),
        ),
      );
    // 5. Estado de erro: exibe alerta com motivo (credenciais, bloqueio 423 ou sem conexão).
    } on AuthApiException catch (e) { // Trata senha incorreta, bloqueio (423) ou falha de conexão mantendo os campos preenchidos.
      if (!mounted) return;
      setState(() {
        _carregando = false;
        _acessoBloqueado = e.bloqueado;
        _erroConexao = e.semConexao;
        _tentativasRestantes = e.tentativasRestantes;
        _mensagemAlerta = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _carregando = false;
        _acessoBloqueado = false;
        _erroConexao = true;
        _mensagemAlerta =
            'Ocorreu um erro inesperado ao comunicar com o servidor. Tente novamente.';
      });
    }
  }

  /// Abre a tela de recuperação de senha levando o e-mail já digitado no login.
  void _esqueciSenha() {
    FocusScope.of(context).unfocus();
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            TelaEsqueciSenha(emailInicial: _emailController.text.trim()),
      ),
    );
  }

  /// Monta o layout responsivo de autenticação com marca, cartão de login e rodapé.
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
                        mainAxisAlignment: MainAxisAlignment.spaceBetween, // Mantém marca, cartão e rodapé distribuídos verticalmente.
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
              );
            },
          ),
        ),
      ),
    );
  }

  /// Cabeçalho com logotipo oficial do AQUISIO.
  Widget _blocoCabecalho() {
    return const Center(child: MarcaAquisio(alturaLogo: 46, tamanhoNome: 30));
  }

  /// Cartão principal com formulário de e-mail, senha, opções e botão de entrada.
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
                  if (_mensagemAlerta != null) ...[ // Só ocupa espaço na tela quando há erro ativo.
                    const SizedBox(height: 18),
                    _blocoAlertaAutenticacao(),
                  ],
                  const SizedBox(height: 24),
                  _rotulo('E-mail corporativo'),
                  const SizedBox(height: 8),
                  TextFormField( // Habilita o preenchimento automático do sistema operacional.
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
                    onChanged: (_) { // Limpa a faixa de erro assim que o usuário corrige o e-mail.
                      if (_mensagemAlerta != null) {
                        setState(() => _mensagemAlerta = null);
                      }
                    },
                    decoration: _decoracao(
                      dica: 'nome@empresa.com.br',
                      icone: 'assets/icones/iconeEmail.svg',
                    ),
                    validator: _validarEmail,
                  ),
                  const SizedBox(height: 18),
                  _rotulo('Senha'),
                  const SizedBox(height: 8),
                  TextFormField( // Envia o formulário ao tocar em Concluir ou Enter no teclado.
                    controller: _senhaController,
                    obscureText: !_senhaVisivel,
                    textInputAction: TextInputAction.done,
                    autofillHints: const [AutofillHints.password],
                    autocorrect: false,
                    enableSuggestions: false,
                    style: _estiloCampo,
                    onChanged: (_) {
                      if (_mensagemAlerta != null) {
                        setState(() => _mensagemAlerta = null);
                      }
                    },
                    decoration: _decoracao(
                      dica: 'Digite sua senha',
                      icone: 'assets/icones/iconeSenha.svg',
                      sufixo: IconButton( // Alterna a visibilidade da senha sem perder o foco do campo.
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

  /// Caixa de alerta exibida em falhas de login, bloqueio ou queda de rede.
  Widget _blocoAlertaAutenticacao() {
    final titulo = _acessoBloqueado
        ? 'Acesso temporariamente bloqueado'
        : _erroConexao
        ? 'Falha de comunicação'
        : 'Credenciais inválidas';
    final complementoTentativas =
        !_acessoBloqueado &&
            _tentativasRestantes != null &&
            _tentativasRestantes! > 0
        ? ' Restam $_tentativasRestantes tentativa(s).'
        : '';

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
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  titulo,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: CoresAquisio.erroTexto,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${_mensagemAlerta!}$complementoTentativas',
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: CoresAquisio.erroTexto,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Linha com checkbox "Lembrar-me" e atalho para recuperação de senha.
  Widget _linhaOpcoesSenha() {
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      runSpacing: 4,
      children: [
        InkWell(
          onTap: () => setState(() => _manterConectado = !_manterConectado),
          borderRadius: BorderRadius.circular(8),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 20,
                    height: 20,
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
        ),
        // Leva para a recuperação de senha mantendo o e-mail já preenchido.
        TextButton(
          onPressed: _esqueciSenha,
          style: TextButton.styleFrom(
            foregroundColor: CoresAquisio.primaria,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            minimumSize: const Size(48, 44),
            tapTargetSize: MaterialTapTargetSize.padded,
          ),
          child: const Text(
            'Esqueceu a senha?',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }

  /// Botão principal de entrada com sombra sutil e indicador de carregamento durante o envio.
  Widget _botaoEntrar() {
    // Container usado para aplicar sombra projetada azul ao botão principal.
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
        // Bloqueia novos toques enquanto a entrada estiver em andamento.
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
        // Mostra indicador de carregamento branco durante a autenticação.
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

  /// Rótulo padronizado exibido acima dos campos do formulário.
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

  /// Decoração padronizada dos campos de texto com ícone e bordas por estado.
  InputDecoration _decoracao({
    required String dica,
    required String icone,
    Widget? sufixo,
  }) {
    // Função auxiliar local para manter o raio 12px consistente entre todos os estados da borda.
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
      // O ícone acompanha automaticamente a cor de foco ou erro do campo.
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
      // Diferencia visualmente campo normal, focado e com erro.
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

  /// Selo discreto exibido na base da tela de login.
  Widget _rodape() {
    // Cadeado e texto indicando ambiente corporativo seguro.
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
