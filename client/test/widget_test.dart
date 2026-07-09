import 'package:flutter_test/flutter_test.dart';
import 'package:remotetv/main.dart';

void main() {
  testWidgets('RemoteTV layout: trackpad top, dpad left, buttons right', (
    tester,
  ) async {
    await tester.pumpWidget(const RemoteTvApp());

    expect(find.text('Trackpad'), findsOneWidget);
    expect(find.text('OK'), findsOneWidget);
    expect(find.text('RETURN'), findsOneWidget);
    expect(find.text('EXIT'), findsOneWidget);
    expect(find.text('QUIT'), findsOneWidget);
    expect(find.text('VOL −'), findsOneWidget);
    expect(find.text('VOL +'), findsOneWidget);
    expect(find.text('TẮT MH'), findsOneWidget);
    expect(find.text('TẮT MÁY'), findsOneWidget);
    expect(find.text('1'), findsOneWidget);
    expect(find.text('Click trái'), findsOneWidget);
    expect(find.textContaining('Chuột bay'), findsNothing);
    expect(find.text('Kết nối'), findsNothing);

    // Scroll past the first viewport to reveal connect / air mouse.
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -600));
    await tester.pumpAndSettle();

    expect(find.textContaining('Chuột bay'), findsOneWidget);
    expect(find.text('Kết nối'), findsOneWidget);
    expect(find.byTooltip('Tìm PC'), findsOneWidget);
  });
}
