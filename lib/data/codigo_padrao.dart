/// Padronização de códigos de documentos equivalente a `App\Support\CodigoPadrao` no backend PHP.
///
/// Formato: `<PREFIXO><EXERCICIO_4_DIGITOS><SEQUENCIAL_4_DIGITOS>`
/// Exemplos: `SOL20260001`, `OC20260001`.
class CodigoPadrao {
  CodigoPadrao._();

  /// Formata o código do documento sem hífen (ex.: `SOL20260001`, `OC20260001`).
  static String documento(
    String prefixo,
    int numero, {
    int? exercicio,
    DateTime? dataReferencia,
  }) {
    final prefix = prefixo.trim().replaceAll('-', '').toUpperCase();
    // Valida o exercício entre 1900 e 2100 antes de recorrer ao ano da data de referência ou ao atual.
    final ano = (exercicio != null && exercicio >= 1900 && exercicio <= 2100)
        ? exercicio
        : (dataReferencia?.year ?? DateTime.now().year);

    // Evita duplicar o ano caso receba número legado no formato AAAANNNN (ex.: 20260001).
    if (numero >= 19000000 && numero <= 21009999) {
      final anoEmbutido = numero ~/ 10000;
      final seq = numero % 10000;
      return '$prefix$anoEmbutido${seq.toString().padLeft(4, '0')}';
    }

    final seq = numero < 0 ? 0 : numero;
    return '$prefix$ano${seq.toString().padLeft(4, '0')}';
  }
}
