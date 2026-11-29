// Widget tests for the app-bar wordmark.
//
// The header image is the only native branding the user sees; these tests keep
// it present, accessible, and wired to the debug entry point. No WebView or
// platform channel is involved.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:minimal_instagram/ui/common/app_wordmark.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> pumpWordmark(WidgetTester tester, {VoidCallback? onLongPress}) {
    return tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          appBar: AppBar(title: AppWordmark(onLongPress: onLongPress)),
        ),
      ),
    );
  }

  testWidgets('renders the image with the app name for screen readers', (
    WidgetTester tester,
  ) async {
    final SemanticsHandle handle = tester.ensureSemantics();

    await pumpWordmark(tester);

    expect(find.byType(Image), findsOneWidget);
    expect(find.bySemanticsLabel('Minimal Instagram'), findsOneWidget);

    handle.dispose();
  });

  testWidgets('long press runs the debug handler', (WidgetTester tester) async {
    int presses = 0;
    await pumpWordmark(tester, onLongPress: () => presses++);

    await tester.longPress(find.byType(AppWordmark));
    await tester.pump();

    expect(presses, 1);
  });

  testWidgets('a tap does not trigger the long-press handler', (
    WidgetTester tester,
  ) async {
    int presses = 0;
    await pumpWordmark(tester, onLongPress: () => presses++);

    await tester.tap(find.byType(AppWordmark));
    await tester.pump();

    expect(presses, 0);
  });

  test('the wordmark asset ships and is a PNG', () async {
    final ByteData data = await rootBundle.load(AppWordmark.assetPath);
    final Uint8List bytes = data.buffer.asUint8List(
      data.offsetInBytes,
      data.lengthInBytes,
    );

    expect(bytes, isNotEmpty);
    expect(bytes.take(8).toList(), <int>[
      0x89,
      0x50,
      0x4E,
      0x47,
      0x0D,
      0x0A,
      0x1A,
      0x0A,
    ]);
  });
}
