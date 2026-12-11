import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as timezone_data;
import 'package:timezone/timezone.dart' as tz;

import 'package:app_studymate_mobile/notification_service.dart';

void main() {
  setUpAll(() {
    timezone_data.initializeTimeZones();
    tz.setLocalLocation(tz.getLocation('Asia/Jakarta'));
  });

  test('class reminder is scheduled 15 minutes before the next class', () {
    final now = tz.TZDateTime(tz.local, 2026, 1, 5, 10);

    final reminder = nextClassReminderTime(
      now: now,
      day: 'Senin',
      startTime: '10:20',
      minutesBefore: 15,
    );

    expect(reminder, tz.TZDateTime(tz.local, 2026, 1, 5, 10, 5));
  });

  test('class reminder rolls to next week when this one has passed', () {
    final now = tz.TZDateTime(tz.local, 2026, 1, 5, 10);

    final reminder = nextClassReminderTime(
      now: now,
      day: 'Senin',
      startTime: '10:10',
      minutesBefore: 15,
    );

    expect(reminder, tz.TZDateTime(tz.local, 2026, 1, 12, 9, 55));
  });

  test('task deadline reminder is the previous day at 18:00', () {
    final now = tz.TZDateTime(tz.local, 2026, 1, 5, 17);

    final reminder = taskDeadlineReminderTime(
      now: now,
      deadline: '2026-01-06',
    );

    expect(reminder, tz.TZDateTime(tz.local, 2026, 1, 5, 18));
  });

  test('task reminder keeps the deadline calendar date across timezones', () {
    final location = tz.getLocation('America/Los_Angeles');
    final now = tz.TZDateTime(location, 2026, 1, 5, 17);

    final reminder = taskDeadlineReminderTime(
      now: now,
      deadline: '2026-01-06T00:00:00.000Z',
    );

    expect(reminder, tz.TZDateTime(location, 2026, 1, 5, 18));
  });

  test('does not schedule invalid or already-passed task reminders', () {
    final now = tz.TZDateTime(tz.local, 2026, 1, 5, 18);

    expect(
      taskDeadlineReminderTime(now: now, deadline: 'not-a-date'),
      isNull,
    );
    expect(
      taskDeadlineReminderTime(now: now, deadline: '2026-01-06'),
      isNull,
    );
  });

  test(
      'task deadline reminders default to enabled and retain the saved setting',
      () async {
    SharedPreferences.setMockInitialValues({});

    expect(await areTaskDeadlineRemindersEnabled(), isTrue);
    await setTaskDeadlineRemindersEnabled(false);
    expect(await areTaskDeadlineRemindersEnabled(), isFalse);
  });
}
