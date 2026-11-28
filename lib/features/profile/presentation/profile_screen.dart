import '../../../core/currency/app_currency.dart';
import '../../../core/currency/currency_picker.dart';

import 'package:material_ui/material_ui.dart';

import 'backup_controls.dart';
import '../../../core/security/device_security.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mi_bolsillo/app/providers.dart';
import 'package:mi_bolsillo/core/currency/money.dart';
import 'package:mi_bolsillo/core/routing/app_routes.dart';
import 'package:mi_bolsillo/core/theme/app_colors.dart';
import 'package:mi_bolsillo/core/theme/app_spacing.dart';
import 'package:mi_bolsillo/core/widgets/app_snackbar.dart';
import 'package:mi_bolsillo/core/widgets/confirm_delete_dialog.dart';
import 'package:mi_bolsillo/features/automatic_detection/application/automatic_detection_controller.dart';
import 'package:mi_bolsillo/features/budgets/application/budgets_controller.dart';
import 'package:mi_bolsillo/features/income/application/income_controller.dart';
import 'package:mi_bolsillo/features/profile/application/settings_controller.dart';
import 'package:mi_bolsillo/features/transactions/application/transactions_controller.dart';

/// Screen 12: Perfil y configuración (ThemeMode claro/oscuro, alertas y borrado de datos locales).
class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  bool _isClearing = false;

  Future<void> _toggleDailyReminder(bool enabled) async {
    final ok = await ref
        .read(settingsControllerProvider.notifier)
        .toggleDailyReminder(enabled);
    if (!mounted) return;
    if (!ok) {
      AppSnackbar.showError(
        context,
        'Activa el permiso de notificaciones en tu dispositivo para usar el recordatorio.',
      );
    }
  }

  Future<void> _toggleBudget80Alert(bool enabled) async {
    final ok = await ref
        .read(settingsControllerProvider.notifier)
        .toggleBudget80Alert(enabled);
    if (!mounted) return;
    if (!ok) {
      AppSnackbar.showError(
        context,
        'Activa el permiso de notificaciones en tu dispositivo para recibir alertas de presupuesto.',
      );
    }
  }

  Future<void> _clearAllLocalData() async {
    if (_isClearing) return;
    final ok = await ConfirmDeleteDialog.show(
      context,
      title: '¿Borrar datos locales y vaciar listas?',
      description: 'Se eliminarán los movimientos, presupuestos y ajustes de esta aplicación. Las copias y reportes exportados deben eliminarse por separado. Esta acción no se puede deshacer.',
      confirmLabel: 'Borrar todo',
    );
    if (!ok || !mounted) return;
    if (!await ref
            .read(securitySessionProvider.notifier)
            .unlock('Borrar todos los datos financieros') ||
        !mounted) {
      return;
    }

    setState(() => _isClearing = true);
    final db = ref.read(databaseProvider);
    final bridge = ref.read(bridgeProvider);
    try {
      await db.transaction(() async {
        await bridge.erase();
        await db.erase();
      });
      try {
        await ref.read(appNotificationsProvider).syncDailyReminder(false);
      } catch (_) {
        // The local wipe succeeded even if Android cannot cancel now.
      }
      if (!mounted) return;
      ref.invalidate(incomeControllerProvider);
      ref.invalidate(transactionsControllerProvider);
      ref.invalidate(automaticDetectionControllerProvider);
      ref.invalidate(settingsControllerProvider);
      ref.invalidate(budgetsControllerProvider);
      AppSnackbar.showSuccess(context, 'Datos locales borrados');
    } catch (_) {
      if (mounted) {
        AppSnackbar.showError(context, 'No se pudieron borrar los datos');
      }
    } finally {
      if (mounted) setState(() => _isClearing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final semantic = context.semanticColors;
    final settings = ref.watch(settingsControllerProvider);
    final autoDetectEnabled = ref.watch(
      automaticDetectionControllerProvider.select((s) => s.isEnabled),
    );
    final bridgeSupported = ref.watch(bridgeProvider).supported;

    return Scaffold(
      appBar: AppBar(title: const Text('Perfil y Configuración')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.all(AppSpacing.pagePadding(context)),
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: AppSpacing.maxContentWidth(context),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 28,
                            backgroundColor: theme.colorScheme.primaryContainer,
                            child: Text(
                              settings.firstName.isEmpty
                                  ? 'C'
                                  : settings.firstName[0].toUpperCase(),
                              style: theme.textTheme.headlineSmall?.copyWith(
                                color: theme.colorScheme.onPrimaryContainer,
                              ),
                            ),
                          ),
                          const SizedBox(width: AppSpacing.md),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  settings.userName,
                                  style: theme.textTheme.titleLarge,
                                ),
                                Text(
                                  'La información se almacena localmente en tu dispositivo · v1.0.0',
                                  style: theme.textTheme.bodyMedium,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  Text(
                    'Preferencias Financieras',
                    style: theme.textTheme.titleMedium,
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Card(
                    child: Column(
                      children: [
                        ListTile(
                          leading: const Icon(
                            Icons.account_balance_wallet_outlined,
                          ),
                          title: const Text('Ingreso mensual previsto'),
                          subtitle: Text(
                            Money.of(context).format(settings.monthlyIncomeCop),
                          ),
                          trailing: const Icon(Icons.chevron_right_rounded),
                          onTap: () => context.push(AppRoutes.onboardingIncome),
                        ),
                        const Divider(height: 1),
                        ListTile(
                          leading: const Icon(Icons.event_repeat_rounded),
                          title: const Text('Frecuencia de pago (informativa)'),
                          subtitle: Text(settings.payFrequency.label),
                        ),
                        const Divider(height: 1),
                        ListTile(
                          leading: const Icon(Icons.payments_outlined),
                          title: const Text('Moneda predeterminada'),
                          subtitle: Text(
                            AppCurrency.byCode(settings.currencyCode).label,
                          ),
                          trailing: const Icon(Icons.chevron_right_rounded),
                          onTap: () async {
                            final code = await pickCurrency(
                              context,
                              settings.currencyCode,
                            );
                            if (code == null ||
                                code == settings.currencyCode ||
                                !mounted) {
                              return;
                            }
                            try {
                              await ref
                                  .read(settingsControllerProvider.notifier)
                                  .updateCurrency(code);
                            } on FormatException catch (error) {
                              if (context.mounted) {
                                AppSnackbar.showError(context, error.message);
                              }
                            } catch (_) {
                              if (context.mounted) {
                                AppSnackbar.showError(
                                  context,
                                  'No se pudo guardar la moneda.',
                                );
                              }
                            }
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  Text(
                    'Automatización y Alertas',
                    style: theme.textTheme.titleMedium,
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Card(
                    child: Column(
                      children: [
                        ListTile(
                          leading: const Icon(Icons.bolt_rounded),
                          title: const Text('Detección automática'),
                          subtitle: Text(
                            settings.currencyCode != 'COP'
                                ? 'Solo disponible para COP'
                                : !bridgeSupported
                                ? 'Disponible en Android'
                                : autoDetectEnabled
                                ? 'Activa'
                                : 'Pausada',
                          ),
                          trailing: const Icon(Icons.chevron_right_rounded),
                          onTap: () => context.push(AppRoutes.autoDetection),
                        ),
                        const Divider(height: 1),
                        SwitchListTile(
                          value: settings.dailyReminderEnabled,
                          onChanged: _toggleDailyReminder,
                          title: const Text('Recordatorio diario 8:00 PM'),
                          subtitle: const Text(
                            'Recordar revisar gastos del día.',
                          ),
                        ),
                        const Divider(height: 1),
                        SwitchListTile(
                          value: settings.budget80AlertEnabled,
                          onChanged: _toggleBudget80Alert,
                          title: const Text('Alertas de presupuesto al 80 %'),
                          subtitle: const Text(
                            'Aviso preventivo antes de agotar un tope.',
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  Text(
                    'Preferencias de la Aplicación',
                    style: theme.textTheme.titleMedium,
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Card(
                    child: Column(
                      children: [
                        SwitchListTile(
                          value: settings.themeMode == ThemeMode.dark,
                          onChanged: (isDark) => ref
                              .read(settingsControllerProvider.notifier)
                              .toggleThemeMode(isDark),
                          secondary: const Icon(Icons.dark_mode_outlined),
                          title: const Text('Modo oscuro'),
                          subtitle: const Text(
                            'Alterna entre tema claro y oscuro Emerald Warmth.',
                          ),
                        ),
                        const Divider(height: 1),
                        ListTile(
                          leading: const Icon(Icons.slideshow_outlined),
                          title: const Text('Ver bienvenida nuevamente'),
                          trailing: const Icon(Icons.chevron_right_rounded),
                          onTap: () => context.go(AppRoutes.welcome),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  Text('Datos locales', style: theme.textTheme.titleMedium),
                  const SizedBox(height: AppSpacing.xs),
                  const BackupControls(),
                  const SizedBox(height: AppSpacing.md),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: semantic.expense,
                      side: BorderSide(color: semantic.expense),
                    ),
                    onPressed: _isClearing ? null : _clearAllLocalData,
                    icon: _isClearing
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.delete_forever_outlined),
                    label: Text(
                      _isClearing ? 'Borrando...' : 'Borrar datos locales',
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
