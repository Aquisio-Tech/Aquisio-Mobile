import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../model/sessao.dart';
import '../../repository/aquisio_repository.dart';
import '../../repository/auth_repository.dart';
import '../inicio/tela_inicio.dart';
import '../login/tela_login.dart';
import '../tema/cores.dart';
import '../widgets/fundo_quadriculado.dart';
import '../widgets/marca_aquisio.dart';

/// Unidade empresarial (matriz ou filial) vinculada ao usuário autenticado.
class OpcaoEstabelecimento {
  final int id;
  final String codigo;
  final String nome;
  final String cnpj;
  final String cidadeUf;
  final bool matriz;

  const OpcaoEstabelecimento({
    required this.id,
    required this.codigo,
    required this.nome,
    required this.cnpj,
    required this.cidadeUf,
    this.matriz = false,
  });

  String get nomeFormatado => '$codigo — $nome';

  /// Constrói a unidade a partir do JSON retornado por `/api/auth/contextos` ou `/api/estabelecimentos`.
  factory OpcaoEstabelecimento.fromMap(Map<String, dynamic> map) {
    final id = int.tryParse((map['id'] ?? '1').toString()) ?? 1;
    final codigo = (map['codigo'] ?? id.toString().padLeft(3, '0')).toString();
    final nome = (map['nome'] ?? 'Estabelecimento').toString();
    final matriz = map['matriz'] == true || map['matriz'] == 1;
    final cnpjFormatado = _formatarCnpj((map['cnpj'] ?? '').toString());

    final rawEndereco = map['endereco'];
    final endereco = rawEndereco is Map<String, dynamic> ? rawEndereco : null;
    final cidade = (endereco?['cidade'] ?? map['cidade'] ?? '')
        .toString()
        .trim();
    final estado = (endereco?['estado'] ?? map['estado'] ?? '')
        .toString()
        .trim();

    String cidadeUf;
    if (cidade.isNotEmpty && estado.isNotEmpty) {
      cidadeUf = '$cidade - $estado';
    } else if (cidade.isNotEmpty) {
      cidadeUf = cidade;
    } else if (estado.isNotEmpty) {
      cidadeUf = estado;
    } else {
      cidadeUf = matriz ? 'Unidade Matriz' : 'Unidade Filial';
    }

    return OpcaoEstabelecimento(
      id: id,
      codigo: codigo,
      nome: nome,
      cnpj: cnpjFormatado,
      cidadeUf: cidadeUf,
      matriz: matriz,
    );
  }

  static String _formatarCnpj(String valor) {
    final digitos = valor.replaceAll(RegExp(r'\D'), '');
    if (digitos.length != 14) {
      return valor.isEmpty ? '00.000.000/0001-91' : valor;
    }
    return '${digitos.substring(0, 2)}.${digitos.substring(2, 5)}.${digitos.substring(5, 8)}/${digitos.substring(8, 12)}-${digitos.substring(12, 14)}';
  }

  /// Unidades padrão utilizadas enquanto a listagem remota de contextos não está conectada.
  static const List<OpcaoEstabelecimento> padrao = [
    OpcaoEstabelecimento(
      id: 1,
      codigo: '001',
      nome: 'Matriz Administrativa',
      cnpj: '12.345.678/0001-90',
      cidadeUf: 'São Paulo - SP',
      matriz: true,
    ),
    OpcaoEstabelecimento(
      id: 2,
      codigo: '002',
      nome: 'Filial Operacional Sul',
      cnpj: '12.345.678/0002-71',
      cidadeUf: 'Curitiba - PR',
    ),
    OpcaoEstabelecimento(
      id: 3,
      codigo: '003',
      nome: 'Centro de Distribuição Interior',
      cnpj: '12.345.678/0003-52',
      cidadeUf: 'Campinas - SP',
    ),
  ];
}

/// Seleção do estabelecimento ativo logo após o login ou a partir do perfil.
class TelaSelecaoEstabelecimento extends StatefulWidget {
  const TelaSelecaoEstabelecimento({
    super.key,
    required this.sessao,
    this.estabelecimentos = OpcaoEstabelecimento.padrao,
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

class _TelaSelecaoEstabelecimentoState
    extends State<TelaSelecaoEstabelecimento> {
  late List<OpcaoEstabelecimento> _estabelecimentos;
  late int _idSelecionado;
  bool _confirmando = false;

  @override
  void initState() {
    super.initState();
    _estabelecimentos = List<OpcaoEstabelecimento>.from(widget.estabelecimentos);
    final inicial = widget.sessao.estabelecimentoId;
    final existe = _estabelecimentos.any((e) => e.id == inicial);
    _idSelecionado = existe
        ? inicial!
        : (_estabelecimentos
                  .where((e) => e.matriz)
                  .firstOrNull
                  ?.id ??
              _estabelecimentos.first.id);

    if (!AquisioRepository.instance.modoTesteOffline) {
      _carregarEstabelecimentosDaApi();
    }
  }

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

  Future<void> _confirmarEscolha() async {
    final escolhido = _estabelecimentos.firstWhere(
      (item) => item.id == _idSelecionado,
      orElse: () => _estabelecimentos.first,
    );

    if (widget.modoTroca) {
      Navigator.of(context).pop(escolhido);
      return;
    }

    setState(() => _confirmando = true);
    final sessaoAtualizada = await AuthRepository.instance
        .selecionarEstabelecimento(
          sessao: widget.sessao,
          estabelecimento: escolhido,
        );
    if (!mounted) return;

    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => TelaInicio(
          sessao: sessaoAtualizada,
          estabelecimentos: _estabelecimentos,
        ),
      ),
    );
  }

  Future<void> _sairParaLogin() async {
    await AuthRepository.instance.logout();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute<void>(builder: (_) => const TelaLogin()),
      (_) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: CoresAquisio.fundo,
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
                  fontSize: 17,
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

