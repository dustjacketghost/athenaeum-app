/// Month and weekday names and the day key the Athenaeum screens share.
const monthNames = [
  'January', 'February', 'March', 'April', 'May', 'June',
  'July', 'August', 'September', 'October', 'November', 'December',
];

/// Monday first, the way [DateTime.weekday] counts from 1.
const weekdayNames = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];

/// The weekday for the server's count, where 0 is Sunday.
String weekdayFromSunday(int index) => weekdayNames[(index + 6) % 7];

/// `YYYY-MM-DD` for a date, the same shape as the server's dates.
String dayKey(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
