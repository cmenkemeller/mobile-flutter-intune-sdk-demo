import 'package:flutter_test/flutter_test.dart';

import 'package:sharepoint_viewer/main.dart';

void main() {
  testWidgets('App renders login screen', (WidgetTester tester) async {
    await tester.pumpWidget(const SharePointViewerApp());

    expect(find.text('SharePoint Viewer'), findsOneWidget);
    expect(find.text('Sign in with Microsoft'), findsOneWidget);
  });
}
