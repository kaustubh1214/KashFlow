/// "₹1,23,456.50". Whole rupees are shown without ".00".
String formatRupees(int paise) {
  final digits = (paise.abs() ~/ 100).toString();
  final rest = paise.abs() % 100;

  // Indian grouping: the last three digits, then pairs.
  var grouped = digits;
  if (digits.length > 3) {
    var head = digits.substring(0, digits.length - 3);
    final tail = digits.substring(digits.length - 3);
    final pairs = <String>[];
    while (head.length > 2) {
      pairs.insert(0, head.substring(head.length - 2));
      head = head.substring(0, head.length - 2);
    }
    if (head.isNotEmpty) pairs.insert(0, head);
    grouped = '${pairs.join(',')},$tail';
  }
  final sign = paise < 0 ? '-' : '';
  final decimals = rest == 0 ? '' : '.${rest.toString().padLeft(2, '0')}';
  return '$sign₹$grouped$decimals';
}

const _months = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

String monthName(DateTime d) => _months[d.month - 1];

String dayLabel(DateTime d, DateTime now) {
  final day = DateTime(d.year, d.month, d.day);
  if (day == DateTime(now.year, now.month, now.day)) return 'Today';
  if (day == DateTime(now.year, now.month, now.day - 1)) return 'Yesterday';
  final year = d.year == now.year ? '' : ' ${d.year}';
  return '${d.day} ${monthName(d)}$year';
}

String timeLabel(DateTime d) {
  final hour = d.hour % 12 == 0 ? 12 : d.hour % 12;
  final minute = d.minute.toString().padLeft(2, '0');
  return '$hour:$minute ${d.hour < 12 ? 'am' : 'pm'}';
}
