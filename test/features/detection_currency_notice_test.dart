import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_bolsillo/app/providers.dart';
import 'package:mi_bolsillo/data/local_detection.dart';
import 'package:mi_bolsillo/features/automatic_detection/application/automatic_detection_controller.dart';
import 'package:mi_bolsillo/features/automatic_detection/presentation/auto_detection_screen.dart';
import 'package:mi_bolsillo/features/profile/application/settings_controller.dart';
import 'package:mi_bolsillo/features/profile/domain/user_settings.dart';

class _Settings extends SettingsController {
  _Settings(this.code);
  final String code;
  @override
  UserSettings build() => UserSettings.defaults().copyWith(currencyCode: code);
}

class _Detection extends AutomaticDetectionController {
  // A stale enabled state must not make a foreign-currency switch look active.
  @override
  AutomaticDetectionState build() =>
      const AutomaticDetectionState(isEnabled: true);
}

class _Android extends NotificationBridge {
  @override
  bool get supported => true;
}

void main() {
  for (final code in ['USD', 'EUR', 'MXN', 'COP']) {
    testWidgets('Android detection eligibility and notice for $code', (
      tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            settingsControllerProvider.overrideWith(() => _Settings(code)),
            automaticDetectionControllerProvider.overrideWith(_Detection.new),
            bridgeProvider.overrideWithValue(_Android()),
          ],
          child: const MaterialApp(home: AutoDetectionScreen()),
        ),
      );
      final toggle = tester.widget<SwitchListTile>(find.byType(SwitchListTile));
      final permission = tester.widget<FilledButton>(find.byType(FilledButton));
      if (code == 'COP') {
        expect(toggle.onChanged, isNotNull);
        expect(toggle.value, isTrue);
        expect(permission.onPressed, isNotNull);
        expect(
          find.textContaining('únicamente cuando la moneda'),
          findsNothing,
        );
      } else {
        expect(toggle.onChanged, isNull);
        expect(toggle.value, isFalse);
        expect(permission.onPressed, isNull);
        expect(
          find.textContaining(
            'únicamente cuando la moneda del perfil es Peso colombiano (COP)',
          ),
          findsOneWidget,
        );
        expect(find.text('Disponible únicamente en Android'), findsNothing);
      }
    });
  }
}
