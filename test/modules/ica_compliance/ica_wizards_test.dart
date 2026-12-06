import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fishbit_finance/modules/ica_compliance/presentation/screens/ica_certification_screen.dart';
import 'package:fishbit_finance/modules/ica_compliance/presentation/screens/ica_biosecurity_wizards.dart';

void main() {
  testWidgets(
      'IcaCertificationScreen renders pill navigation, "+" speed dial forms, Pinterest reports, and Semester Balance',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: IcaCertificationScreen(),
        ),
      ),
    );

    await tester.pumpAndSettle();

    // 1. Subtítulo nuevo y eliminación de bentocard/pestañas antiguas
    expect(find.text('Establecimiento Acuícola Bioseguro'), findsOneWidget);
    expect(find.text('Certificación y Normativa ICA'), findsNothing);
    expect(find.textContaining('Checklist'), findsNothing);
    expect(find.textContaining('Inocuidad y Retiro'), findsNothing);

    // 2. Tres píldoras de navegación
    expect(find.byKey(const Key('tab_ica_registros')), findsOneWidget);
    expect(find.byKey(const Key('tab_ica_reportes')), findsOneWidget);
    expect(find.byKey(const Key('tab_ica_inventario')), findsOneWidget);

    // 3. Botón "+" Speed Dial despliega los 4 formularios sanitarios (incluyendo F-06 Limpieza)
    final speedDialToggle = find.byKey(const Key('ica_speed_dial_toggle'));
    expect(speedDialToggle, findsOneWidget);

    await tester.tap(speedDialToggle);
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('dial_ica_f01')), findsOneWidget);
    expect(find.byKey(const Key('dial_ica_f02')), findsOneWidget);
    expect(find.byKey(const Key('dial_ica_f03')), findsOneWidget);
    expect(find.byKey(const Key('dial_ica_f06')), findsOneWidget);

    // Abrir F-01 Wizard desde el menú "+"
    await tester.tap(find.byKey(const Key('dial_ica_f01')));
    await tester.pumpAndSettle();
    expect(find.byType(IngresoPersonalWizardScreen), findsOneWidget);
    expect(find.text('Control de Ingreso (F-01)'), findsOneWidget);

    // Volver a la pantalla principal
    await tester.tap(find.byTooltip('Cerrar asistente'));
    await tester.pumpAndSettle();

    // Abrir F-06 Wizard desde el menú "+"
    await tester.tap(speedDialToggle);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('dial_ica_f06')));
    await tester.pumpAndSettle();
    expect(find.byType(LimpiezaDesinfeccionWizardScreen), findsOneWidget);
    expect(find.text('Limpieza y Desinfección (F-06)'), findsOneWidget);

    await tester.tap(find.byTooltip('Cerrar asistente'));
    await tester.pumpAndSettle();

    // 4. Pestaña "Generador de Reportes": Cuaderno consolidado arriba + grilla Pinterest
    await tester.tap(find.byKey(const Key('tab_ica_reportes')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('card_cuaderno_consolidado')), findsOneWidget);
    expect(find.byKey(const Key('btn_export_cuaderno')), findsOneWidget);
    expect(find.byKey(const Key('btn_export_F-01')), findsOneWidget);
    expect(find.byKey(const Key('btn_export_F-12')), findsOneWidget);
    // El botón "+" no aparece fuera de Registros sanitarios
    expect(find.byKey(const Key('ica_speed_dial_toggle')), findsNothing);

    // 5. Pestaña "Inventario Semestral": Balance biológico
    await tester.tap(find.byKey(const Key('tab_ica_inventario')));
    await tester.pumpAndSettle();

    expect(find.text('BALANCE BIOLÓGICO SEMESTRAL'), findsOneWidget);
    expect(find.byKey(const Key('btn_export_f08_semestral')), findsOneWidget);
    expect(find.text('ECUACIÓN CONSOLIDADA DEL PERIODO (UNIDADES DE PECES)'), findsOneWidget);
  });
}
