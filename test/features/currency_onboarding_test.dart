import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_bolsillo/app/app.dart';
import 'package:mi_bolsillo/app/providers.dart';
import 'package:mi_bolsillo/core/routing/app_routes.dart';
import 'package:mi_bolsillo/data/finance_database.dart';
import 'package:mi_bolsillo/data/local_repositories.dart';
import 'package:mi_bolsillo/data/ledger.dart';

void main() {
  setUpAll(() => initializeDateFormatting('es_CO'));
  testWidgets(
    'select PEN during onboarding then save cents and show dashboard',
    (tester) async {
      final db = FinanceDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [databaseProvider.overrideWithValue(db)],
          child: const MiBolsilloApp(
            initialLocation: AppRoutes.onboardingIncome,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Moneda de tu país'));
      await tester.tap(find.text('Moneda de tu país'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'Peru');
      await tester.pumpAndSettle();
      await tester.tap(find.text('sol peruano (PEN)'));
      await tester.pumpAndSettle();
      expect(find.text('Ingreso mensual base (PEN)'), findsOneWidget);
      await tester.enterText(find.byType(TextFormField).first, '1.250,50');
      await tester.ensureVisible(find.text('Crear mi presupuesto'));
      await tester.tap(find.text('Crear mi presupuesto'));
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 200));
      });
      await tester.pumpAndSettle();
      expect(find.text('Disponible este mes'), findsWidgets);
      expect(find.text('1.250,50 PEN'), findsWidgets);
      final settings = await tester.runAsync(
        () => LocalSettings(Ledger(db)).getSettings(),
      );
      expect(settings!.currencyCode, 'PEN');
      expect(settings.monthlyIncomeCop, 125050);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      // A new expense must use decimal input and subtract cents exactly.
      await tester.ensureVisible(find.text('Registrar gasto'));
      await tester.tap(find.text('Registrar gasto'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).at(0), '10,25');
      await tester.enterText(
        find.byType(TextFormField).at(1),
        'Compra de prueba',
      );
      await tester.ensureVisible(find.text('Guardar gasto'));
      await tester.tap(find.text('Guardar gasto'));
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await tester.pumpAndSettle();
      expect(
        find.text('1.240,25 PEN'),
        findsWidgets,
        reason: tester
            .widgetList<Text>(find.byType(Text))
            .map((t) => t.data)
            .join(' | '),
      );
    },
  );
}
