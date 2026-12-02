import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../data/opcao_estabelecimento.dart';
import '../../model/sessao.dart';
import '../../repository/aquisio_repository.dart';
import '../../repository/auth_repository.dart';
import '../inicio/tela_inicio.dart';
import '../login/tela_login.dart';
import '../tema/cores.dart';
import '../widgets/fundo_quadriculado.dart';
import '../widgets/marca_aquisio.dart';

export '../../data/opcao_estabelecimento.dart';

/// Seleção do estabelecimento ativo logo após o login ou a partir do perfil.
///
/// Suporta dois fluxos distintos controlados por [modoTroca]:
/// - Pós-login (`modoTroca == false`): grava a unidade escolhida na sessão e navega para [TelaInicio].
/// - Troca rápida pelo Perfil (`modoTroca == true`): devolve a unidade escolhida para a tela anterior.
class TelaSelecaoEstabelecimento extends StatefulWidget {
  const TelaSelecaoEstabelecimento({
    super.key,
    required this.sessao,
    this.estabelecimentos = const [],
    this.modoTroca = false,
  });

  final Sessao sessao;
  final List<OpcaoEstabelecimento> estabelecimentos;

  /// Quando verdadeiro, exibe barra de retorno e devolve a unidade escolhida à tela anterior.
  final bool modoTroca;

  @override
  State<TelaSelecaoEstabelecimento> createState() =>
      _TelaSelecaoEstabelecimentoState();
}

/// Estado que gerencia a lista de unidades disponíveis e a unidade selecionada.
class _TelaSelecaoEstabelecimentoState
    extends State<TelaSelecaoEstabelecimento> {
  // Lista atual de unidades (recebida na abertura da tela e atualizada em segundo plano).
  late List<OpcaoEstabelecimento> _estabelecimentos;

  late int _idSelecionado;

  // Evita toques repetidos no botão principal enquanto salva a unidade escolhida.
  bool _confirmando = false;

  /// Define a unidade inicial selecionada e busca a lista atualizada na API.
  @override
  void initState() {
    super.initState();
    _estabelecimentos = List<OpcaoEstabelecimento>.from(widget.estabelecimentos);
    // Seleciona primeiro a unidade ativa na sessão; se não houver, usa a Matriz ou a primeira da lista.
    final inicial = widget.sessao.estabelecimentoId;
    final existe = _estabelecimentos.any((e) => e.id == inicial);
    _idSelecionado = existe
        ? inicial!
        : (_estabelecimentos
                  .where((e) => e.matriz)
                  .firstOrNull
                  ?.id ??
              _estabelecimentos.first.id);

    // Atualiza a lista de unidades em segundo plano apenas quando conectado ao servidor.
    if (!AquisioRepository.instance.modoTesteOffline) {
      _carregarEstabelecimentosDaApi();
    }
  }

  /// Busca a lista atualizada de estabelecimentos em segundo plano.
  ///
  /// Falhas silenciosas são ignoradas porque a tela já começa com a lista recebida no login ou perfil.
  Future<void> _carregarEstabelecimentosDaApi() async {
    try {
      final remotos = await AquisioRepository.instance.listarEstabelecimentos();
      if (!mounted || remotos.isEmpty) return;
      setState(() {
        _estabelecimentos = remotos;
        final inicial = widget.sessao.estabelecimentoId ?? _idSelecionado;
        final existe = _estabelecimentos.any((e) => e.id == inicial);
        _idSelecionado = existe
            ? inicial
            : (_estabelecimentos.where((e) => e.matriz).firstOrNull?.id ??
                  _estabelecimentos.first.id);
      });
    } catch (_) {}
  }

  /// Confirma a unidade escolhida: devolve ao Perfil no modo troca ou grava na sessão e abre [TelaInicio].
  Future<void> _confirmarEscolha() async {
    final escolhido = _estabelecimentos.firstWhere(
      (item) => item.id == _idSelecionado,
      orElse: () => _estabelecimentos.first,
    );

    // No modo troca (aberto pelo Perfil), apenas retorna a unidade escolhida à tela anterior.
    if (widget.modoTroca) {
      Navigator.of(context).pop(escolhido);
      return;
    }

    // Fluxo pós-login: registra o estabelecimento ativo na sessão antes de entrar no aplicativo.
    setState(() => _confirmando = true);
    final sessaoAtualizada = await AuthRepository.instance
        .selecionarEstabelecimento(
          sessao: widget.sessao,
          estabelecimento: escolhido,
        );
    if (!mounted) return;

    // Substitui esta tela pela inicial para não voltar ao passo de seleção com o botão Voltar.
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => TelaInicio(
          sessao: sessaoAtualizada,
          estabelecimentos: _estabelecimentos,
        ),
      ),
    );
  }

  /// Encerra a sessão atual e limpa as telas anteriores para voltar a [TelaLogin].
  Future<void> _sairParaLogin() async {
    await AuthRepository.instance.logout();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute<void>(builder: (_) => const TelaLogin()),
      (_) => false,
    );
  }

  /// Constrói a tela de escolha de unidade ou troca de estabelecimento pelo Perfil.
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: CoresAquisio.fundo,
      // Exibe barra superior com botão de retorno apenas quando aberta em modo troca pelo Perfil.
      appBar: widget.modoTroca
          ? AppBar(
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
                'Trocar Estabelecimento',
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
            )
          : null,
      body: FundoQuadriculado(
        child: SafeArea(
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(
              parent: BouncingScrollPhysics(),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Exibe a marca no topo apenas no fluxo pós-login; no modo troca a barra superior ocupa esse espaço.
                    if (!widget.modoTroca) ...[
                      const SizedBox(height: 8),
                      const Center(
                        child: MarcaAquisio(alturaLogo: 44, tamanhoNome: 28),
                      ),
                      const SizedBox(height: 24),
                    ],
                    _cartaoSelecao(),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Cartão central com a lista de unidades disponíveis, botão confirmar e ação de sair.
  Widget _cartaoSelecao() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 26),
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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            widget.modoTroca
                ? 'Unidade de Trabalho Ativa'
                : 'Escolha o Estabelecimento',
            style: const TextStyle(
              fontFamily: 'Montserrat',
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: CoresAquisio.texto,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Olá, ${widget.sessao.nome}. Selecione em qual estabelecimento deseja visualizar e registrar solicitações.',
            style: const TextStyle(
              fontSize: 13.5,
              height: 1.45,
              color: CoresAquisio.textoSuave,
            ),
          ),
          const SizedBox(height: 20),
          for (int i = 0; i < _estabelecimentos.length; i++) ...[
            if (i > 0) const SizedBox(height: 12),
            _itemEstabelecimento(_estabelecimentos[i]),
          ],
          const SizedBox(height: 24),
          Container(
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
              onPressed: _confirmando ? null : _confirmarEscolha,
              style: FilledButton.styleFrom(
                backgroundColor: CoresAquisio.primaria,
                foregroundColor: Colors.white,
                minimumSize: const Size.fromHeight(52),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: _confirmando
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.4,
                        valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                      ),
                    )
                  : Text(
                      widget.modoTroca ? 'Confirmar troca' : 'Continuar',
                      style: const TextStyle(
                        fontFamily: 'Montserrat',
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
            ),
          ),
          // Opção de sair disponível apenas no fluxo inicial pós-login para trocar de usuário.
          if (!widget.modoTroca) ...[
            const SizedBox(height: 12),
            Center(
              child: TextButton.icon(
                onPressed: _confirmando ? null : _sairParaLogin,
                icon: SvgPicture.asset(
                  'assets/icones/iconeSair.svg',
                  width: 16,
                  height: 16,
                  fit: BoxFit.contain,
                  colorFilter: const ColorFilter.mode(
                    CoresAquisio.textoSecundario,
                    BlendMode.srcIn,
                  ),
                ),
                label: const Text(
                  'Entrar com outra conta',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
                style: TextButton.styleFrom(
                  foregroundColor: CoresAquisio.textoSecundario,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// Cartão selecionável exibindo código, nome, CNPJ, cidade/UF e selo de Matriz ou Filial.
  Widget _itemEstabelecimento(OpcaoEstabelecimento unidade) {
    final selecionado = unidade.id == _idSelecionado;

    return InkWell(
      onTap: () => setState(() => _idSelecionado = unidade.id),
      borderRadius: BorderRadius.circular(14),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: selecionado
              ? CoresAquisio.primariaClara
              : CoresAquisio.superficieCampo,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selecionado ? CoresAquisio.primaria : CoresAquisio.borda,
            width: selecionado ? 1.6 : 1.0,
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: selecionado
                    ? CoresAquisio.primaria.withValues(alpha: 0.12)
                    : CoresAquisio.superficie,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: selecionado
                      ? CoresAquisio.infoBorda
                      : CoresAquisio.borda,
                ),
              ),
              child: SvgPicture.asset(
                'assets/icones/iconeEmpresa.svg',
                width: 20,
                height: 20,
                fit: BoxFit.contain,
                colorFilter: ColorFilter.mode(
                  selecionado
                      ? CoresAquisio.primaria
                      : CoresAquisio.textoSuave,
                  BlendMode.srcIn,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        unidade.nomeFormatado,
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          color: CoresAquisio.texto,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: unidade.matriz
                              ? CoresAquisio.primariaClara
                              : CoresAquisio.superficieSuave,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: unidade.matriz
                                ? CoresAquisio.infoBorda
                                : CoresAquisio.borda,
                          ),
                        ),
                        child: Text(
                          unidade.matriz ? 'Matriz' : 'Filial',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: unidade.matriz
                                ? CoresAquisio.primaria
                                : CoresAquisio.textoSecundario,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'CNPJ ${unidade.cnpj} • ${unidade.cidadeUf}',
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: CoresAquisio.textoSuave,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Icon(
              selecionado
                  ? Icons.check_circle_rounded
                  : Icons.radio_button_unchecked_rounded,
              size: 22,
              color: selecionado ? CoresAquisio.primaria : CoresAquisio.dica,
            ),
          ],
        ),
      ),
    );
  }
}

