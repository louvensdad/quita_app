import 'package:intl/intl.dart';

/// Dinheiro sempre em centavos inteiros. Nunca `double` para saldo.
typedef Cents = int;

final NumberFormat _brl = NumberFormat.currency(locale: 'pt_BR', symbol: r'R$', decimalDigits: 2);
final NumberFormat _brlShort = NumberFormat.compactCurrency(locale: 'pt_BR', symbol: r'R$', decimalDigits: 0);

/// Formata centavos como "R$ 1.234,56" (espaço comum, para leitores de tela e testes).
String brl(Cents cents) => _brl.format(cents / 100).replaceAll(' ', ' ');

/// Formato curto para eixos de gráfico ("R$ 12 mil").
String brlShort(Cents cents) => _brlShort.format(cents / 100).replaceAll(' ', ' ');

/// Converte texto digitado ("1.234,56", "1234,5", "1234.56", "R$ 80") em centavos. Devolve null se inválido ou negativo.
Cents? parseCents(String input) {
  var s = input.trim().replaceAll(RegExp(r'[R$\s ]'), '');
  if (s.isEmpty) return null;
  if (s.contains(',')) {
    s = s.replaceAll('.', '').replaceAll(',', '.');
  } else if (RegExp(r'^\d{1,3}(\.\d{3})+$').hasMatch(s)) {
    s = s.replaceAll('.', '');
  }
  if (!RegExp(r'^\d+(\.\d{1,2})?$').hasMatch(s)) return null;
  final parts = s.split('.');
  final reais = int.parse(parts[0]);
  final frac = parts.length > 1 ? int.parse(parts[1].padRight(2, '0')) : 0;
  return reais * 100 + frac;
}

/// Texto de entrada a partir de centavos ("1234,56"), para preencher campos.
String centsToInput(Cents cents) {
  final r = cents ~/ 100, c = (cents % 100).toString().padLeft(2, '0');
  return c == '00' ? '$r' : '$r,$c';
}

/// Percentual em pt-BR ("12,5%").
String pct(double v, {int digits = 2}) {
  final f = NumberFormat.decimalPatternDigits(locale: 'pt_BR', decimalDigits: digits);
  var t = f.format(v);
  if (t.contains(',')) t = t.replaceAll(RegExp(r',?0+$'), '');
  return '$t%';
}
