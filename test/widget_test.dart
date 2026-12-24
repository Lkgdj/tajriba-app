import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tajriba_app/main.dart';

void main() {
  testWidgets('Tasbih increments and switches tabs smoothly', (tester) async {
    await tester.pumpWidget(const TajribaApp());

    // Initial state on Tasbih tab
    expect(find.text('السبحة الذكية'), findsOneWidget);
    expect(find.text('0'), findsOneWidget);

    // Tap the Tasbih button twice
    await tester.tap(find.byKey(const Key('tasbih_tap_button')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('tasbih_tap_button')));
    await tester.pumpAndSettle();

    expect(find.text('2'), findsOneWidget);
    expect(find.text('2 تسبيحة'), findsOneWidget);

    // Switch to Tasks tab and add a task
    await tester.tap(find.text('المهام'));
    await tester.pumpAndSettle();
    expect(find.text('مهامي اليومية'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('task_input_field')),
      'مهمة اختبارية',
    );
    await tester.tap(find.byKey(const Key('add_task_button')));
    await tester.pumpAndSettle();
    expect(find.text('مهمة اختبارية'), findsOneWidget);

    // Switch to Bill Splitter tab and verify split math
    await tester.tap(find.text('الفاتورة'));
    await tester.pumpAndSettle();
    expect(find.text('تقسيم الفاتورة'), findsOneWidget);
    expect(find.text('60.00 ر.س'), findsOneWidget); // 120 / 2

    await tester.tap(find.byKey(const Key('increment_people_button')));
    await tester.pumpAndSettle();
    expect(find.text('40.00 ر.س'), findsOneWidget); // 120 / 3
  });
}
