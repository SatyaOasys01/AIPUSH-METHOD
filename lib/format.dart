// Dates, words and colours of states, the same wording as the website.

const List<String> _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
const Duration _ist = Duration(hours: 5, minutes: 30);

/// The moment as an Indian wall clock, whatever time zone the phone is in.
DateTime? toIst(Object? value) {
  if (value is! String || value.isEmpty) return null;
  final parsed = DateTime.tryParse(value);
  if (parsed == null) return null;
  if (value.length == 10) return DateTime.utc(parsed.year, parsed.month, parsed.day);
  return parsed.toUtc().add(_ist);
}

String when(Object? value, {bool time = true, String none = 'Not stated'}) {
  final d = toIst(value);
  if (d == null) return none;
  final date = '${d.day} ${_months[d.month - 1]} ${d.year}';
  if (!time || (value as String).length == 10) return date;
  final hour = d.hour % 12 == 0 ? 12 : d.hour % 12;
  return '$date, $hour:${d.minute.toString().padLeft(2, '0')} ${d.hour < 12 ? 'am' : 'pm'}';
}

/// Calendar days in India until the date. Null when there is no date.
int? daysLeft(Object? value, {DateTime? now}) {
  final d = toIst(value);
  if (d == null) return null;
  final n = (now ?? DateTime.now()).toUtc().add(_ist);
  return DateTime.utc(d.year, d.month, d.day).difference(DateTime.utc(n.year, n.month, n.day)).inDays;
}

bool isPast(Object? value, {DateTime? now}) {
  final parsed = value is String ? DateTime.tryParse(value) : null;
  return parsed != null && parsed.isBefore(now ?? DateTime.now());
}

String closing(Object? value, {DateTime? now}) {
  final days = daysLeft(value, now: now);
  if (days == null) return 'No closing date';
  if (isPast(value, now: now)) return 'Closed';
  if (days <= 0) return 'Closes today';
  return days == 1 ? 'Closes tomorrow' : '$days days left';
}

String pct(Object? value) => value is num ? '${(value * 100).round()}%' : '–';

String plural(int count, String word) => '$count $word${count == 1 ? '' : 's'}';

enum Tone { good, warn, bad, plain }

const Map<String, (String, Tone)> _words = {
  'ACTIVE': ('Active', Tone.good),
  'PENDING_VERIFICATION': ('Pending verification', Tone.warn),
  'MANUAL_REVIEW': ('Manual review', Tone.plain),
  'CONNECTOR_UNAVAILABLE': ('No authorised feed', Tone.plain),
  'FAILED': ('Failed', Tone.bad),
  'DISABLED': ('Disabled', Tone.plain),
  'MATCH': ('Match', Tone.good),
  'PARTIAL': ('Partial', Tone.warn),
  'NOT_MET': ('Not met', Tone.bad),
  'UNKNOWN': ('Unknown', Tone.plain),
  'NOT_APPLICABLE': ('Not applicable', Tone.plain),
  'CLAIMED_UNVERIFIED': ('Claimed, no evidence', Tone.warn),
  'EVIDENCE_PENDING': ('Evidence waiting', Tone.warn),
  'VERIFIED': ('Verified', Tone.good),
  'EXPIRED': ('Expired', Tone.bad),
  'NOT_AVAILABLE': ('Not available', Tone.bad),
  'PENDING': ('Pending', Tone.warn),
  'REJECTED': ('Rejected', Tone.bad),
  'SUPERSEDED': ('Superseded', Tone.plain),
  'NOT_ELIGIBLE': ('Mandatory condition not met', Tone.bad),
  'NEEDS_VERIFICATION': ('Needs verification', Tone.warn),
  'CRITERIA_MET': ('Conditions met', Tone.good),
  'NOT_ASSESSED': ('Not assessed', Tone.plain),
  'DRAFT': ('Draft', Tone.warn),
  'APPROVED': ('Approved', Tone.good),
  'SUBMITTED': ('Submitted', Tone.good),
  'RESPONDED': ('Reply received', Tone.good),
  'WITHDRAWN': ('Withdrawn', Tone.plain),
  'SENT': ('Sent', Tone.good),
  'SENDING': ('Sending', Tone.warn),
  'UNCONFIRMED': ('Unconfirmed', Tone.bad),
  'SUPPRESSED': ('Not sent', Tone.plain),
  'SUCCESS': ('Success', Tone.good),
  'NOT_MODIFIED': ('No change', Tone.plain),
  'ERROR': ('Error', Tone.bad),
  'RESTRICTED': ('Access restricted', Tone.bad),
  'OPEN': ('Open', Tone.good),
  'CLOSED': ('Closed', Tone.plain),
  'CANCELLED': ('Cancelled', Tone.plain),
  'BID': ('Bid', Tone.good),
  'NO_BID': ('No bid', Tone.plain),
  'HIGH': ('High', Tone.good),
  'MEDIUM': ('Medium', Tone.plain),
  'LOW': ('Low', Tone.plain),
};

String word(Object? value) {
  final key = '${value ?? ''}';
  final known = _words[key];
  if (known != null) return known.$1;
  if (key.isEmpty) return '';
  final text = key.replaceAll('_', ' ').toLowerCase();
  return text[0].toUpperCase() + text.substring(1);
}

Tone toneOf(Object? value) => _words['$value']?.$2 ?? Tone.plain;

const Map<String, String> groups = {
  'SOFTWARE': 'Software',
  'HARDWARE': 'Hardware',
  'AI_ML': 'AI / ML',
  'SURVEILLANCE': 'Surveillance',
  'OTHER': 'Other',
};
