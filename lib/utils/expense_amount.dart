/// Supported currencies use two decimal places. Grouping separators and
/// scientific notation are intentionally rejected to avoid ambiguous amounts.
double? parseExpenseAmount(String text) {
  final value = text.trim();
  if (!RegExp(r'^\d+(?:[.,]\d{1,2})?$').hasMatch(value)) return null;
  final amount = double.tryParse(value.replaceAll(',', '.'));
  return amount != null && amount.isFinite && amount > 0 ? amount : null;
}
