import 'package:flutter_test/flutter_test.dart';
import 'package:pdf_reader/app.dart';

void main() {
  testWidgets('renders the library by default', (tester) async {
    await tester.pumpWidget(const PdfReaderApp());
    await tester.pumpAndSettle();

    expect(find.text('Library'), findsWidgets);
    expect(find.text('Choose folder'), findsOneWidget);
  });
}
