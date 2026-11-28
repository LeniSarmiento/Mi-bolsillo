import '../../../core/currency/app_currency.dart';
import '../../../core/currency/currency_picker.dart';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mi_bolsillo/core/currency/money.dart';
import 'package:mi_bolsillo/core/routing/app_routes.dart';
import 'package:mi_bolsillo/core/theme/app_colors.dart';
import 'package:mi_bolsillo/core/theme/app_spacing.dart';
import 'package:mi_bolsillo/core/widgets/app_snackbar.dart';
import 'package:mi_bolsillo/core/widgets/state_feedback_views.dart';
import 'package:mi_bolsillo/features/profile/application/settings_controller.dart';
import 'package:mi_bolsillo/features/profile/domain/user_settings.dart';

/// Screen 2: Configuración inicial del ingreso mensual.
class InitialIncomeScreen extends ConsumerStatefulWidget {
  const InitialIncomeScreen({super.key});

  @override
  ConsumerState<InitialIncomeScreen> createState() =>
      _InitialIncomeScreenState();
}

class _InitialIncomeScreenState extends ConsumerState<InitialIncomeScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _amountController;
  PayFrequency _payFrequency = PayFrequency.biweekly;
  bool _autoRepeat = true;
  bool _userEdited = false;
  String? _formError;
  bool _saving = false;
  String _currency = 'COP';
  Money get _money => Money(AppCurrency.byCode(_currency));

  Future<void> _saveOnce() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await _submit();
    } on FormatException catch (error) {
      if (mounted) setState(() => _formError = error.message);
    } catch (_) {
      if (mounted) {
        setState(
          () => _formError =
              'No se pudo guardar. Revisa los datos e inténtalo nuevamente.',
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  void initState() {
    super.initState();
    final initial = ref.read(settingsControllerProvider);
    _currency = initial.currencyCode;
    _amountController = TextEditingController(
      text: initial.monthlyIncomeCop > 0
          ? _money.formatDigits(initial.monthlyIncomeCop)
          : '',
    );
    _payFrequency = initial.payFrequency;
    _autoRepeat = initial.autoRepeatBaseIncome;
  }

  @override
  void dispose() {
    _amountController.dispose();
    super.dispose();
  }

  int? get _parsedAmount => _money.parseDigits(_amountController.text);

  Future<void> _submit() async {
    final amount = _parsedAmount;
    if (!(_formKey.currentState?.validate() ?? false) ||
        amount == null ||
        amount < 0) {
      setState(() {
        _formError = 'Ingresa un ingreso mensual válido en tu moneda.';
      });
      return;
    }

    final router = GoRouter.of(context);
    setState(() => _formError = null);
    await ref
        .read(settingsControllerProvider.notifier)
        .completeOnboarding(
          monthlyIncomeCop: amount,
          currencyCode: _currency,
          payFrequency: _payFrequency,
          autoRepeatBaseIncome: _autoRepeat,
        );

    router.go(AppRoutes.dashboard);
    if (!mounted) return;
    AppSnackbar.showSuccess(
      context,
      'Ingreso mensual guardado: ${_money.format(amount)}',
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<UserSettings>(settingsControllerProvider, (previous, next) {
      if (!_userEdited &&
          previous?.monthlyIncomeCop == 0 &&
          next.monthlyIncomeCop > 0 &&
          _amountController.text.isEmpty) {
        setState(() {
          _amountController.text = _money.formatDigits(next.monthlyIncomeCop);
          _payFrequency = next.payFrequency;
          _autoRepeat = next.autoRepeatBaseIncome;
        });
      }
    });

    final theme = Theme.of(context);
    final semantic = context.semanticColors;
    final amount = _parsedAmount ?? 0;
    final dailyEstimate = amount > 0 ? amount ~/ 30 : 0;

    return Scaffold(
      appBar: AppBar(title: const Text('Configuración Inicial')),
      body: SafeArea(
        child: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: EdgeInsets.all(AppSpacing.pagePadding(context)),
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: AppSpacing.maxContentWidth(context),
              ),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Configura tu presupuesto mensual',
                            style: theme.textTheme.labelLarge?.copyWith(
                              color: theme.colorScheme.primary,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(
                        AppSpacing.radiusPill,
                      ),
                      child: const LinearProgressIndicator(
                        value: 1,
                        minHeight: 8,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xl),
                    Text(
                      '¿Cuánto dinero recibes normalmente al mes?',
                      style: theme.textTheme.headlineSmall,
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      'Este importe es tu ingreso base previsto para el mes, no una confirmación de cobro. Puedes usar 0 si no tienes un ingreso fijo.',
                      style: theme.textTheme.bodyMedium,
                    ),
                    if (_formError != null) ...[
                      const SizedBox(height: AppSpacing.md),
                      FormErrorBanner(message: _formError!),
                    ],
                    const SizedBox(height: AppSpacing.lg),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Moneda de tu país'),
                      subtitle: Text(AppCurrency.byCode(_currency).label),
                      trailing: const Icon(Icons.expand_more),
                      onTap: _saving
                          ? null
                          : () async {
                              final code = await pickCurrency(
                                context,
                                _currency,
                              );
                              if (code == null ||
                                  code == _currency ||
                                  !mounted) {
                                return;
                              }
                              setState(() {
                                _currency = code;
                                _amountController.clear();
                                _userEdited = true;
                              });
                            },
                    ),
                    const Text(
                      'Una moneda por perfil. No hay conversión de divisas. Usa punto para miles y coma para decimales. La moneda queda fija al registrar movimientos o presupuestos.',
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    TextFormField(
                      controller: _amountController,
                      enabled: !_saving,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      textInputAction: TextInputAction.done,
                      scrollPadding: const EdgeInsets.only(bottom: 120),
                      inputFormatters: [_money.inputFormatter],
                      style: theme.textTheme.headlineMedium,
                      onChanged: (_) => setState(() => _userEdited = true),
                      decoration: InputDecoration(
                        labelText: 'Ingreso mensual base (${_money.code})',
                        hintText: '2.400.000',
                        prefixText: '${_money.symbol} ',
                        suffixText: _money.code,
                        suffixIcon: IconButton(
                          tooltip: 'Limpiar monto',
                          onPressed: _saving
                              ? null
                              : () {
                                  _amountController.clear();
                                  setState(() => _userEdited = true);
                                },
                          icon: const Icon(Icons.close_rounded),
                        ),
                      ),
                      validator: (value) {
                        final parsed = _money.parseDigits(value ?? '');
                        if (parsed == null || parsed < 0) {
                          return 'Usa punto para miles y coma para decimales';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Container(
                      padding: const EdgeInsets.all(AppSpacing.sm),
                      decoration: BoxDecoration(
                        color: semantic.incomeContainer,
                        borderRadius: BorderRadius.circular(
                          AppSpacing.radiusMd,
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.insights_rounded, color: semantic.income),
                          const SizedBox(width: AppSpacing.xs),
                          Expanded(
                            child: Text(
                              'Ritmo estimado disponible: ~${_money.format(dailyEstimate)} / día',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: semantic.income,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xl),
                    Text(
                      'Frecuencia habitual de cobro (informativa)',
                      style: theme.textTheme.titleMedium,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Wrap(
                      spacing: AppSpacing.xs,
                      runSpacing: AppSpacing.xs,
                      children: PayFrequency.values.map((freq) {
                        final selected = _payFrequency == freq;
                        return ChoiceChip(
                          label: Text(freq.label),
                          selected: selected,
                          onSelected: _saving
                              ? null
                              : (_) => setState(() => _payFrequency = freq),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    Card(
                      child: SwitchListTile(
                        value: _autoRepeat,
                        onChanged: _saving
                            ? null
                            : (val) => setState(() => _autoRepeat = val),
                        title: const Text('Repetir automáticamente'),
                        subtitle: const Text(
                          'Renueva el presupuesto el día 1 de cada mes. La frecuencia de cobro no programa depósitos.',
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xl),
                    FilledButton.icon(
                      onPressed: _saving ? null : _saveOnce,
                      icon: _saving
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.check_rounded),
                      label: Text(
                        _saving ? 'Guardando...' : 'Crear mi presupuesto',
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
