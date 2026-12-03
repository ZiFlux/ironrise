import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ironrise/widgets/honest_play_dialog.dart';

void main() {
  testWidgets('«Принимаю» доступна только через 10 секунд', (tester) async {
    bool? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => result = await showHonestPlayDialog(context),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text(honestPlayTitle), findsOneWidget);

    FilledButton button() =>
        tester.widget<FilledButton>(find.byType(FilledButton));
    expect(button().onPressed, isNull);
    expect(find.text('Принимаю (10)'), findsOneWidget);

    await tester.pump(const Duration(seconds: 9));
    expect(button().onPressed, isNull);
    expect(find.text('Принимаю (1)'), findsOneWidget);

    await tester.pump(const Duration(seconds: 1));
    expect(button().onPressed, isNotNull);
    await tester.tap(find.text('Принимаю'));
    await tester.pumpAndSettle();
    expect(result, isTrue);
  });

  testWidgets('«Назад» — не принял', (tester) async {
    bool? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => result = await showHonestPlayDialog(context),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Назад'));
    await tester.pumpAndSettle();
    expect(result, isFalse);
  });
}
