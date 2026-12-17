// This is a basic Flutter widget test.
//
// To perform an interaction with a widget in your test, use the WidgetTester
// utility in the flutter_test package. For example, you can send tap and scroll
// gestures. You can also use WidgetTester to find child widgets in the widget
// tree, read text, and verify that the values of widget properties are correct.

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:app_studymate_mobile/main.dart';

void main() {
  testWidgets('StudyMate app starts in local mode without Firebase config',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const StudyMateApp());
    await tester.pumpAndSettle();

    expect(find.byType(LoginPage), findsOneWidget);
    expect(find.text('Firebase belum siap'), findsNothing);
  });

  testWidgets('add buttons use white foreground for each data type',
      (WidgetTester tester) async {
    final client = ApiClient();
    for (final (type, label) in [
      ('schedules', 'Jadwal'),
      ('tasks', 'Tugas'),
      ('notes', 'Catatan'),
    ]) {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(body: DataList(client: client, type: type)),
      ));
      await tester.pumpAndSettle();

      expect(
        find.byWidgetPredicate((widget) =>
            widget is FloatingActionButton &&
            widget.foregroundColor == Colors.white),
        findsOneWidget,
      );
      expect(find.text(label), findsOneWidget);
    }
  });

  testWidgets('past schedules are hidden while upcoming days remain visible',
      (WidgetTester tester) async {
    const weekdays = [
      'Minggu',
      'Senin',
      'Selasa',
      'Rabu',
      'Kamis',
      'Jumat',
      'Sabtu',
    ];
    final now = DateTime.now();
    final today = weekdays[now.weekday % 7];
    final tomorrow = weekdays[(now.weekday + 1) % 7];
    final client = ApiClient();
    client.localData['schedules']!.addAll([
      {
        'Id': 'past',
        'CourseName': 'Kelas selesai',
        'Day': today,
        'EndTime':
            '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}',
      },
      {
        'Id': 'upcoming',
        'CourseName': 'Kelas besok',
        'Day': tomorrow,
        'EndTime': '09:00',
      },
    ]);

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: DataList(client: client, type: 'schedules')),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Kelas selesai'), findsNothing);
    expect(find.text('Kelas besok'), findsOneWidget);
  });

  testWidgets('login fields remain reachable when the keyboard is open',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);

    await tester.pumpWidget(MaterialApp(
      home: LoginPage(
        onLogin: (_, __, ___, ____, _____) async {},
      ),
    ));
    await tester.showKeyboard(find.byType(TextField).last);
    await tester.pumpAndSettle();

    final passwordBox = tester.getRect(find.byType(TextField).last);
    expect(passwordBox.bottom, lessThanOrEqualTo(500));
  });

  testWidgets('short desktop viewport uses the keyboard-safe login layout',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1000, 800);
    tester.view.devicePixelRatio = 1;
    tester.view.viewInsets = const FakeViewPadding(bottom: 350);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);

    await tester.pumpWidget(MaterialApp(
      home: LoginPage(
        onLogin: (_, __, ___, ____, _____) async {},
      ),
    ));
    await tester.showKeyboard(find.byType(TextField).last);
    await tester.pumpAndSettle();

    final passwordBox = tester.getRect(find.byType(TextField).last);
    expect(passwordBox.bottom, lessThanOrEqualTo(450));
  });

  testWidgets('tapping a task opens its detail popup',
      (WidgetTester tester) async {
    final client = ApiClient();
    client.localData['tasks']!.add({
      'Id': 'task-1',
      'Title': 'Kumpulkan laporan',
      'Description': 'Bab satu dan dua',
      'Deadline': '2026-10-20T00:00:00.000Z',
      'Status': 'IN_PROGRESS',
    });

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: DataList(client: client, type: 'tasks')),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kumpulkan laporan'));
    await tester.pumpAndSettle();

    expect(find.text('Detail tugas'), findsOneWidget);
    expect(find.text('20/10/2026'), findsOneWidget);
    expect(find.text('Belum dikerjakan'), findsOneWidget);
    expect(find.text('Tugas belum dikerjakan'), findsOneWidget);
    expect(find.text('Bab satu dan dua'), findsOneWidget);
  });

  testWidgets('finishing a task marks it done and hides it from the task tab',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final client = ApiClient();
    client.localData['tasks']!.add({
      'Id': 'task-to-finish',
      'Title': 'Tugas selesai',
      'Description': 'Kumpulkan laporan',
      'Deadline': '2026-10-20T00:00:00.000Z',
      'Status': 'TODO',
    });

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: DataList(client: client, type: 'tasks')),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tugas selesai'));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(
      of: find.byType(Dialog),
      matching: find.widgetWithText(FilledButton, 'Selesai'),
    ));
    await tester.pumpAndSettle();

    expect(client.localData['tasks']!.single['Status'], 'DONE');
    expect(find.text('Tugas selesai'), findsNothing);
    expect(find.text('Tugas berhasil diselesaikan.'), findsOneWidget);
  });

  testWidgets('task list has a direct completion button',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final client = ApiClient();
    client.localData['tasks']!.add({
      'Id': 'task-direct-complete',
      'Title': 'Tugas cepat selesai',
      'Description': 'Selesai langsung dari daftar',
      'Deadline': '2026-10-20T00:00:00.000Z',
      'Status': 'TODO',
    });

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: DataList(client: client, type: 'tasks')),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(FilledButton, 'Selesai'));
    await tester.pumpAndSettle();

    expect(client.localData['tasks']!.single['Status'], 'DONE');
    expect(find.text('Tugas cepat selesai'), findsNothing);
  });

  testWidgets('task details explain pending status',
      (WidgetTester tester) async {
    final client = ApiClient();
    client.localData['tasks']!.add({
      'Id': 'pending-task',
      'Title': 'Tugas tertunda',
      'Description': 'Belum mulai',
      'Deadline': '2026-10-21T00:00:00.000Z',
      'Status': 'TODO',
    });

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: DataList(client: client, type: 'tasks')),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Tugas tertunda'));
    await tester.pumpAndSettle();
    expect(find.text('Tugas belum dikerjakan'), findsOneWidget);
  });

  testWidgets('task form requires a deadline before saving',
      (WidgetTester tester) async {
    final client = ApiClient();

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: DataList(client: client, type: 'tasks')),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();

    await tester.enterText(find.widgetWithText(TextField, 'Judul'), 'Laporan');
    await tester.enterText(
        find.widgetWithText(TextField, 'Deskripsi'), 'Bab satu');
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();

    expect(find.text('Pilih tenggat tugas terlebih dahulu.'), findsOneWidget);
  });

  testWidgets(
      'new task deadline picker starts at today and disallows past dates',
      (WidgetTester tester) async {
    final client = ApiClient();

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: DataList(client: client, type: 'tasks')),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pilih tanggal'));
    await tester.pumpAndSettle();

    final picker = tester.widget<CalendarDatePicker>(
      find.byType(CalendarDatePicker),
    );
    final today = DateUtils.dateOnly(DateTime.now());
    expect(DateUtils.dateOnly(picker.firstDate), today);
    final initialDate = picker.initialDate;
    expect(initialDate, isNotNull);
    if (initialDate != null) {
      expect(DateUtils.dateOnly(initialDate), today);
    }
  });

  testWidgets('task list can search and filter completed tasks',
      (WidgetTester tester) async {
    final client = ApiClient();
    client.localData['tasks']!.addAll([
      {
        'Id': 'active-task',
        'Title': 'Matematika diskrit',
        'Description': 'Kerjakan latihan',
        'Deadline': '2026-10-20T00:00:00.000Z',
        'Status': 'TODO',
      },
      {
        'Id': 'done-task',
        'Title': 'Resume sejarah',
        'Description': 'Sudah dikumpulkan',
        'Deadline': '2026-10-19T00:00:00.000Z',
        'Status': 'DONE',
      },
    ]);

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: DataList(client: client, type: 'tasks')),
    ));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, 'matematika');
    await tester.pumpAndSettle();
    expect(find.text('Matematika diskrit'), findsOneWidget);
    expect(find.text('Resume sejarah'), findsNothing);

    await tester.tap(find.byIcon(Icons.clear));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(
      of: find.byType(SegmentedButton<String>),
      matching: find.text('Selesai'),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Matematika diskrit'), findsNothing);
    expect(find.text('Resume sejarah'), findsOneWidget);
  });

  testWidgets('task search, status, and deadline range filters combine',
      (WidgetTester tester) async {
    final today = DateUtils.dateOnly(DateTime.now());
    final tomorrow = today.add(const Duration(days: 1));
    final client = ApiClient();
    client.localData['tasks']!.addAll([
      {
        'Id': 'done-today',
        'Title': 'Matematika diskrit',
        'Description': 'Latihan aljabar',
        'Deadline': today.toIso8601String(),
        'Status': 'DONE',
      },
      {
        'Id': 'active-today',
        'Title': 'Latihan matematika',
        'Description': 'Latihan aljabar',
        'Deadline': today.toIso8601String(),
        'Status': 'TODO',
      },
      {
        'Id': 'done-tomorrow',
        'Title': 'Matematika besok',
        'Description': 'Latihan aljabar',
        'Deadline': tomorrow.toIso8601String(),
        'Status': 'DONE',
      },
      {
        'Id': 'done-unmatched',
        'Title': 'Resume sejarah',
        'Description': 'Perang dunia',
        'Deadline': today.toIso8601String(),
        'Status': 'DONE',
      },
    ]);

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: DataList(client: client, type: 'tasks')),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(
      of: find.byType(SegmentedButton<String>),
      matching: find.text('Selesai'),
    ));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'aljabar');
    await tester.pumpAndSettle();

    Future<void> chooseDate(String buttonLabel) async {
      await tester.tap(find.text(buttonLabel));
      await tester.pumpAndSettle();
      await tester.tap(find.text(today.day.toString()));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
    }

    await chooseDate('Dari tenggat');
    await chooseDate('Sampai tenggat');

    expect(find.text('Matematika diskrit'), findsOneWidget);
    expect(find.text('Latihan matematika'), findsNothing);
    expect(find.text('Matematika besok'), findsNothing);
    expect(find.text('Resume sejarah'), findsNothing);

    await tester.enterText(find.byType(TextField).first, 'tidak ada');
    await tester.pumpAndSettle();
    expect(find.text('Tidak ada data yang cocok dengan pencarian/filter.'),
        findsOneWidget);
    await tester.tap(find.text('Hapus pencarian dan filter'));
    await tester.pumpAndSettle();
    expect(find.text('Latihan matematika'), findsOneWidget);
  });

  testWidgets('schedule popup menu opens schedule details',
      (WidgetTester tester) async {
    final client = ApiClient();
    client.localData['schedules']!.add({
      'Id': 'schedule-1',
      'CourseName': 'Pemrograman',
      'Lecturer': 'Ibu Ani',
      'Day': 'Senin',
      'StartTime': '08:00',
      'EndTime': '09:30',
      'Room': 'Lab 1',
    });

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: DataList(client: client, type: 'schedules')),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lihat detail'));
    await tester.pumpAndSettle();

    expect(find.text('Detail jadwal'), findsOneWidget);
    expect(find.text('Pemrograman'), findsNWidgets(2));
    expect(find.text('Ibu Ani'), findsOneWidget);
    expect(find.text('Senin'), findsOneWidget);
    expect(find.text('08:00 - 09:30'), findsOneWidget);
    expect(find.text('Lab 1'), findsOneWidget);
  });

  testWidgets('tapping a note opens its complete content',
      (WidgetTester tester) async {
    final client = ApiClient();
    client.localData['notes']!.add({
      'Id': 'note-1',
      'Title': 'Materi otomata',
      'Content': 'Isi catatan yang panjang dan lengkap.',
    });

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: DataList(client: client, type: 'notes')),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Materi otomata'));
    await tester.pumpAndSettle();

    expect(find.text('Detail catatan'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(Dialog),
        matching: find.text('Isi catatan yang panjang dan lengkap.'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('schedule form guides day and time entry with validation',
      (WidgetTester tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(body: ItemForm(type: 'schedules')),
    ));

    expect(find.byType(DropdownButtonFormField<String>), findsOneWidget);
    expect(find.text('Pilih jam'), findsNWidgets(2));

    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();

    expect(
        find.text('Lengkapi semua informasi terlebih dahulu.'), findsOneWidget);
  });

  testWidgets('save button is disabled while the save request is pending',
      (WidgetTester tester) async {
    final saveCompleter = Completer<void>();
    var saveCalls = 0;
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => showDialog<void>(
              context: context,
              builder: (_) => ItemForm(
                type: 'notes',
                onSave: (_) async {
                  saveCalls++;
                  await saveCompleter.future;
                },
              ),
            ),
            child: const Text('Buka form'),
          ),
        ),
      ),
    ));

    await tester.tap(find.text('Buka form'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Judul'), 'Catatan');
    await tester.enterText(
        find.widgetWithText(TextField, 'Isi catatan'), 'Isi');
    await tester.tap(find.text('Simpan'));
    await tester.pump();

    final saveButton = tester.widget<FilledButton>(find.byType(FilledButton));
    expect(saveButton.onPressed, isNull);
    expect(find.text('Menyimpan...'), findsOneWidget);
    expect(saveCalls, 1);

    await tester.tap(find.text('Menyimpan...'));
    await tester.pump();
    expect(saveCalls, 1);

    saveCompleter.complete();
    await tester.pumpAndSettle();
    expect(find.text('Buka form'), findsOneWidget);
  });

  testWidgets('saving an edited task refreshes the list synchronously',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final client = ApiClient();
    client.localData['tasks']!.add({
      'Id': 'task-1',
      'Title': 'Tugas lama',
      'Description': 'Deskripsi',
      'Deadline': '2026-10-20T00:00:00.000Z',
      'Status': 'TODO',
    });

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: DataList(client: client, type: 'tasks')),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Tugas baru');
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();

    expect(find.text('Tugas baru'), findsOneWidget);
    expect(find.text('Tugas berhasil diperbarui.'), findsOneWidget);
  });
}
