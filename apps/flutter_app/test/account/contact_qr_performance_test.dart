import 'package:cht/account/contact_qr_files.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';

void main() {
  test('dense QR preparation reuses one bounded background job', () async {
    final data = 'dense-contact-${'x' * 2700}';
    final first = prepareContactQr(data);
    expect(identical(first, prepareContactQr(data)), isTrue);
    final matrix = await first;
    expect(matrix.moduleCount, greaterThan(100));
    expect(identical(matrix, await prepareContactQr(data)), isTrue);
  });

  testWidgets('dense QR mounts without calculating its matrix in the frame', (
    tester,
  ) async {
    await tester.runAsync(() async {
      await tester.pumpWidget(
        const MaterialApp(home: ContactQrView(card: 'uncached-dense-contact')),
      );
      final qr = find.byType(ContactQrView);
      expect(
        find.descendant(of: qr, matching: find.byType(CustomPaint)),
        findsNothing,
      );
      await prepareContactQr('uncached-dense-contact');
    });
    await tester.pump();
    expect(
      find.descendant(
        of: find.byType(ContactQrView),
        matching: find.byType(CustomPaint),
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });
}
