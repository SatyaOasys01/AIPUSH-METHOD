import 'package:btms_mobile/format.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('times are shown in India, whatever the phone says', () {
    expect(when('2027-01-20T09:30:00+00:00'), '20 Jan 2027, 3:00 pm');
    expect(when('2027-01-20T20:00:00+00:00'), '21 Jan 2027, 1:30 am');
    expect(when('2027-01-20T09:30:00+00:00', time: false), '20 Jan 2027');
    expect(when('2026-12-09'), '9 Dec 2026');
    expect(when(null), 'Not stated');
  });

  test('closing counts calendar days in India', () {
    final now = DateTime.utc(2027, 1, 18, 5);
    expect(closing('2027-01-20T09:30:00+00:00', now: now), '2 days left');
    expect(closing('2027-01-19T09:30:00+00:00', now: now), 'Closes tomorrow');
    expect(closing('2027-01-18T09:30:00+00:00', now: now), 'Closes today');
    expect(closing('2027-01-18T04:00:00+00:00', now: now), 'Closed');
    expect(closing(null, now: now), 'No closing date');
  });

  test('words match the website and unknown codes stay readable', () {
    expect(word('NOT_ELIGIBLE'), 'Mandatory condition not met');
    expect(word('SOME_NEW_STATE'), 'Some new state');
    expect(word(null), '');
    expect(pct(0.9318), '93%');
    expect(pct(null), '–');
  });
}
