const _days = ['Senin', 'Selasa', 'Rabu', 'Kamis', 'Jumat', 'Sabtu', 'Minggu'];
const _months = ['Januari', 'Februari', 'Maret', 'April', 'Mei', 'Juni', 'Juli', 'Agustus', 'September', 'Oktober', 'November', 'Desember'];

String dayName(DateTime d) => _days[d.weekday - 1];
String shortDay(DateTime d) => dayName(d).substring(0, 3);
String shortMonth(DateTime d) => _months[d.month - 1].substring(0, 3);
String longDate(DateTime d) => '${d.day} ${_months[d.month - 1]} ${d.year}';
String clock(DateTime d) => '${two(d.hour)}.${two(d.minute)}';
String two(int n) => '$n'.padLeft(2, '0');
String isoDate(DateTime d) => '${d.year}-${two(d.month)}-${two(d.day)}';

DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

/// Geser hari kalender, jam tetap (aman terhadap perubahan jam musim panas).
DateTime addDays(DateTime d, int n) => DateTime(d.year, d.month, d.day + n, d.hour, d.minute, d.second, d.millisecond);

int dayCount(DateTime from, DateTime to) => DateTime.utc(to.year, to.month, to.day).difference(DateTime.utc(from.year, from.month, from.day)).inDays + 1;

/// "20 sampai 26 Desember 2026", bulan/tahun awal hanya ditulis bila berbeda.
String rangeText(DateTime a, DateTime b) {
  if (isoDate(a) == isoDate(b)) return longDate(a);
  if (a.year != b.year) return '${longDate(a)} sampai ${longDate(b)}';
  return '${a.day}${a.month == b.month ? '' : ' ${_months[a.month - 1]}'} sampai ${longDate(b)}';
}
