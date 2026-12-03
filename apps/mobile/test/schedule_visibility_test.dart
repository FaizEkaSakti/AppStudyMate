import 'package:flutter_test/flutter_test.dart';

import 'package:app_studymate_mobile/schedule_visibility.dart';

void main() {
  final now = DateTime(2026, 12, 3, 10, 30);

  test('hides a schedule when its end time is reached today', () {
    expect(
      isScheduleVisible(
        {'Day': 'Kamis', 'EndTime': '10:30'},
        now,
      ),
      isFalse,
    );
    expect(
      isScheduleVisible(
        {'Day': 'Kamis', 'EndTime': '10:00'},
        now,
      ),
      isFalse,
    );
  });

  test('keeps later schedules and schedules on other days visible', () {
    expect(
      isScheduleVisible(
        {'Day': 'Kamis', 'EndTime': '11:00'},
        now,
      ),
      isTrue,
    );
    expect(
      isScheduleVisible(
        {'Day': 'Jumat', 'EndTime': '09:00'},
        now,
      ),
      isTrue,
    );
  });

  test('keeps schedules with invalid end times visible', () {
    expect(
      isScheduleVisible(
        {'Day': 'Kamis', 'EndTime': 'not-a-time'},
        now,
      ),
      isTrue,
    );
  });
}
