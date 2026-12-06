class DateFormatter {
  DateFormatter._();

  static const List<String> _shortMonthsId = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'Mei',
    'Jun',
    'Jul',
    'Agu',
    'Sep',
    'Okt',
    'Nov',
    'Des',
  ];

  static String formatShortDate(DateTime date) {
    final local = date.toLocal();
    final month = _shortMonthsId[local.month - 1];
    return '${local.day} $month ${local.year}';
  }
}
