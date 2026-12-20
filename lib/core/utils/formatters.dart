class Formatters {
  static String bytes(int value) {
    if (value < 1024) return '$value Б';
    const units = ['КБ', 'МБ', 'ГБ', 'ТБ'];
    var size = value.toDouble();
    var unit = -1;
    while (size >= 1024 && unit < units.length - 1) {
      size /= 1024;
      unit++;
    }
    final digits = size >= 100 ? 0 : (size >= 10 ? 1 : 2);
    return '${size.toStringAsFixed(digits)} ${units[unit]}';
  }

  static String speed(int bytesPerSecond) {
    if (bytesPerSecond <= 0) return '0 Б/с';
    return '${bytes(bytesPerSecond)}/с';
  }

  static String duration(Duration d) {
    final hours = d.inHours.toString().padLeft(2, '0');
    final minutes = (d.inMinutes % 60).toString().padLeft(2, '0');
    final seconds = (d.inSeconds % 60).toString().padLeft(2, '0');
    return '$hours:$minutes:$seconds';
  }

  static String ping(int? ms) {
    if (ms == null) return '—';
    if (ms < 0) return 'ошибка';
    return '$ms мс';
  }

  static String date(DateTime? value) {
    if (value == null) return '—';
    final d = value.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(d.day)}.${two(d.month)}.${d.year}';
  }

  static String dateTime(DateTime? value) {
    if (value == null) return '—';
    final d = value.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(d.day)}.${two(d.month)}.${d.year} ${two(d.hour)}:${two(d.minute)}';
  }
}
