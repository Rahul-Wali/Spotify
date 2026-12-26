import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pulse_music/app/app.dart';

void main() {
  testWidgets('guest discovery and search tabs', (t) async {
    await t.pumpWidget(const ProviderScope(child: Pulse()));
    await t.pumpAndSettle();
    expect(find.text('After Hours'), findsWidgets);
    await t.tap(find.text('Search'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'solar');
    await t.pump(const Duration(milliseconds: 400));
    await t.pumpAndSettle();
    expect(find.text('Solar Flare'), findsOneWidget);
    await t.tap(find.text('Your Library'));
    await t.pumpAndSettle();
    expect(find.text('Liked songs'), findsOneWidget);
  });
}
