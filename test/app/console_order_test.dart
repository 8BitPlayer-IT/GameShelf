// Impostazioni → Console: l'ordine si cambia trascinando la maniglia di una voce.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gameshelf/app/providers.dart';
import 'package:gameshelf/app/theme.dart';
import 'package:gameshelf/data/catalog_admin.dart';
import 'package:gameshelf/data/catalog_repository.dart';
import 'package:gameshelf/data/database.dart';
import 'package:gameshelf/features/settings/settings_screen.dart';

import '../helpers/test_db.dart';

void main() {
  testWidgets('trascinare la maniglia sposta la console e salva il nuovo ordine', (WidgetTester tester) async {
    final AppDatabase db = createTestDatabase();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [databaseProvider.overrideWithValue(db)],
        child: MaterialApp(
          theme: AppTheme.light(AppSkin.originale),
          home: const CatalogScreen(kind: CatalogKind.console),
        ),
      ),
    );
    // Il database in memoria risponde fuori dal tempo finto del test.
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pumpAndSettle();

    expect(find.text('Nintendo Entertainment System'), findsOneWidget);
    expect(find.byIcon(Icons.drag_handle), findsWidgets);

    // La prima console (NES) scende di due posti, sotto il Nintendo 64.
    final Finder firstHandle = find.byIcon(Icons.drag_handle).first;
    final double rowHeight =
        tester.getCenter(find.text('Super Nintendo')).dy - tester.getCenter(find.text('Nintendo Entertainment System')).dy;
    final TestGesture drag = await tester.startGesture(tester.getCenter(firstHandle));
    await tester.pump(const Duration(milliseconds: 100));
    await drag.moveBy(Offset(0, rowHeight * 2.6));
    await tester.pump(const Duration(milliseconds: 500));
    await drag.up();
    await tester.pumpAndSettle();
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pumpAndSettle();

    final List<ConsoleRow> saved =
        await tester.runAsync(() => CatalogRepository(db).watchConsoles().first) ?? <ConsoleRow>[];
    final List<String> top = <String>[for (final ConsoleRow c in saved.take(5)) c.name];
    expect(top.first, 'Super Nintendo', reason: 'il NES non è più in cima');
    expect(top.indexOf('Nintendo Entertainment System'), greaterThanOrEqualTo(2), reason: 'è sceso di almeno due posti');

    // Quello che si vede dopo il rilascio è esattamente l'ordine salvato.
    final List<String> onScreen = List<String>.of(top)
      ..sort((String a, String b) => tester.getCenter(find.text(a)).dy.compareTo(tester.getCenter(find.text(b)).dy));
    expect(onScreen, top);
  });
}
