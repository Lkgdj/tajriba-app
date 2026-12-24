import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tajriba_app/main.dart';

void main() {
  testWidgets('JordyDropApp renders countdown and navigates all 4 tabs', (tester) async {
    await tester.pumpWidget(const JordyDropApp());
    await tester.pump();

    // Countdown tab is shown first with Saudi drop time
    expect(find.text('عدّاد النزول'), findsWidgets);
    expect(find.textContaining('2:00 ظهراً'), findsWidgets);

    // Toggle celebration preview
    await tester.ensureVisible(find.text('معاينة شكل لحظة النزول'));
    await tester.tap(find.text('معاينة شكل لحظة النزول'));
    await tester.pump();
    expect(find.textContaining('معاينة لحظة النزول'), findsOneWidget);

    // Switch to Timeline tab
    await tester.tap(find.text('الجدول'));
    await tester.pump();
    expect(find.text('الجدول الزمني'), findsOneWidget);
    expect(find.text('إعلان الموعد الرسمي'), findsOneWidget);

    // Switch to Reminders & Shortcuts tab
    await tester.tap(find.text('التذكير'));
    await tester.pump();
    expect(find.text('التذكير والاختصارات'), findsOneWidget);
    expect(find.text('تنبيهات الآيفون التلقائية'), findsOneWidget);
    expect(find.text('إضافة اختصار في تطبيق "الاختصارات"'), findsOneWidget);

    // Switch to Ideas & Prep tab
    await tester.tap(find.text('الأفكار'));
    await tester.pump();
    expect(find.text('الأفكار والتجهيز'), findsOneWidget);
    expect(find.text('قائمة التجهيز قبل النزول'), findsOneWidget);
    expect(find.byType(CheckboxListTile), findsWidgets);
  });
}
