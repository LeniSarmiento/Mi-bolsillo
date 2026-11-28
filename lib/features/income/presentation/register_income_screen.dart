import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mi_bolsillo/core/currency/money.dart';
import 'package:mi_bolsillo/core/formatting/date_formatter.dart';
import 'package:mi_bolsillo/core/theme/app_colors.dart';
import 'package:mi_bolsillo/core/theme/app_spacing.dart';
import 'package:mi_bolsillo/core/widgets/app_snackbar.dart';
import 'package:mi_bolsillo/core/widgets/state_feedback_views.dart';
import 'package:mi_bolsillo/core/widgets/confirm_delete_dialog.dart';
import 'package:mi_bolsillo/features/income/application/income_controller.dart';
import 'package:mi_bolsillo/features/income/domain/additional_income.dart';
import 'package:mi_bolsillo/features/transactions/domain/transaction_item.dart';

/// Screen 5: Registrar ingreso adicional.
/// Success feedback MUST NOT be visible initially; it appears ONLY via snackbar after saving.
class RegisterIncomeScreen extends ConsumerStatefulWidget {
  const RegisterIncomeScreen({
    super.key,
    this.existingIncome,
    this.futureOnly = false,
  });

  final AdditionalIncome? existingIncome;
  final bool futureOnly;

  @override
  ConsumerState<RegisterIncomeScreen> createState() =>
      _RegisterIncomeScreenState();
}

class _RegisterIncomeScreenState extends ConsumerState<RegisterIncomeScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _amountController;
  late final TextEditingController _reasonController;
  late final TextEditingController _noteController;

  late String _origin;
  late DateTime _date;
  late String _receptionMethod;
  late bool _isRecurring;
  late RecurrenceFrequency _recurrenceFrequency;
  String? _formError;
  bool _saving = false;

  Future<void> _saveOnce() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await _saveIncome();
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

  bool get _isEditing => widget.existingIncome != null;
  bool get _occurrenceOnly =>
      !widget.futureOnly &&
      _isEditing &&
      (widget.existingIncome!.parentId != null ||
          widget.existingIncome!.recurrence != RecurrenceFrequency.none);

  @override
  void initState() {
    super.initState();
    final existing = widget.existingIncome;
    _amountController = TextEditingController(
      text: existing != null
          ? Money.of(context).formatDigits(existing.amountCop)
          : '',
    );
    _reasonController = TextEditingController(text: existing?.reason ?? '');
    _noteController = TextEditingController(text: existing?.note ?? '');
    _origin = existing?.origin ?? IncomeOrigins.all.first;
    _date = existing?.date ?? DateTime.now();
    _receptionMethod =
        existing?.receptionMethod ?? PaymentMethods.incomeChannels.first;
    _isRecurring =
        !_occurrenceOnly &&
        existing != null &&
        existing.recurrence != RecurrenceFrequency.none;
    _recurrenceFrequency =
        (existing != null && existing.recurrence != RecurrenceFrequency.none)
        ? existing.recurrence
        : RecurrenceFrequency.monthly;
  }

  @override
  void dispose() {
    _amountController.dispose();
    _reasonController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  void _addQuickAmount(int deltaCop) {
    final current = Money.of(context).parseDigits(_amountController.text) ?? 0;
    final updated = current + deltaCop * Money.of(context).scale;
    _amountController.text = Money.of(context).formatDigits(updated);
    setState(() {});
  }

  Future<void> _pickDate() async {
    final today = DateTime.now();
    final tomorrow = DateTime(today.year, today.month, today.day + 1);
    final picked = await showDatePicker(
      context: context,
      initialDate: widget.futureOnly && _date.isBefore(tomorrow)
          ? tomorrow
          : _date,
      firstDate: widget.futureOnly ? tomorrow : DateTime(2023),
      lastDate: DateTime(today.year + 10, 12, 31),
      locale: const Locale('es', 'CO'),
    );
    if (picked != null) {
      setState(() {
        _date = DateTime(picked.year, picked.month, picked.day, 12, 0);
      });
    }
  }

  Future<void> _saveIncome() async {
    final today = DateTime.now();
    if (widget.futureOnly &&
        !_date.isAfter(
          DateTime(today.year, today.month, today.day, 23, 59, 59, 999),
        )) {
      setState(
        () => _formError = 'Elige una primera repetición posterior a hoy.',
      );
      return;
    }
    final amount = Money.of(context).parseDigits(_amountController.text);
    final reason = _reasonController.text.trim();
    if (!(_formKey.currentState?.validate() ?? false) ||
        amount == null ||
        amount <= 0 ||
        reason.isEmpty) {
      setState(() {
        _formError =
            'Ingresa un monto válido en tu moneda y el motivo del ingreso.';
      });
      return;
    }

    setState(() => _formError = null);
    final recurrence = _isRecurring
        ? _recurrenceFrequency
        : RecurrenceFrequency.none;
    final controller = ref.read(incomeControllerProvider.notifier);

    if (_isEditing) {
      await controller.updateIncome(
        widget.existingIncome!.copyWith(
          amountCop: amount,
          reason: reason,
          origin: _origin,
          date: _date,
          receptionMethod: _receptionMethod,
          note: _noteController.text.trim(),
          recurrence: recurrence,
        ),
        futureOnly: widget.futureOnly,
      );
    } else {
      await controller.addIncome(
        amountCop: amount,
        reason: reason,
        origin: _origin,
        date: _date,
        receptionMethod: _receptionMethod,
        note: _noteController.text.trim(),
        recurrence: recurrence,
      );
    }

    if (!mounted) return;
    AppSnackbar.showSuccess(
      context,
      widget.futureOnly
          ? 'Próximas repeticiones actualizadas'
          : _isEditing
          ? 'Ingreso adicional actualizado correctamente'
          : 'Ingreso adicional guardado correctamente (+${Money.of(context).format(amount)})',
    );
    context.pop();
  }

  Future<void> _stopFuture() async {
    if (_saving) return;
    final accepted = await ConfirmDeleteDialog.show(
      context,
      title: '¿Detener próximas repeticiones?',
      description: 'Se cancelarán los próximos movimientos de esta serie. El historial anterior se conserva.',
      confirmLabel: 'Detener',
    );
    if (!accepted || !mounted || _saving) return;
    setState(() => _saving = true);
    try {
      await ref
          .read(incomeControllerProvider.notifier)
          .stopFuture(widget.existingIncome!.id);
      if (mounted) {
        AppSnackbar.showSuccess(context, 'Próximas repeticiones detenidas');
        context.pop();
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _formError =
              'No se pudo detener la programación. Recarga los movimientos.',
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final semantic = context.semanticColors;
    final isBusy =
        _saving ||
        ref.watch(incomeControllerProvider.select((s) => s.isSaving));

    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.futureOnly
              ? 'Próximos ingresos'
              : _isEditing
              ? 'Editar ingreso adicional'
              : 'Registrar ingreso adicional',
        ),
      ),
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
                    if (widget.futureOnly)
                      const Text(
                        'Los cambios empiezan en la primera fecha indicada. Los ingresos anteriores no cambian.',
                      ),
                    if (_formError != null) ...[
                      FormErrorBanner(message: _formError!),
                      const SizedBox(height: AppSpacing.md),
                    ],
                    TextFormField(
                      controller: _amountController,
                      enabled: !isBusy,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      textInputAction: TextInputAction.next,
                      scrollPadding: const EdgeInsets.only(bottom: 120),
                      inputFormatters: [Money.of(context).inputFormatter],
                      style: theme.textTheme.headlineMedium,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        labelText: 'Monto recibido (${Money.of(context).code})',
                        hintText: '350.000',
                        prefixText: '${Money.of(context).symbol} ',
                        suffixText: Money.of(context).code,
                      ),
                      validator: (value) {
                        final parsed = Money.of(context)
                            .parseDigits(value ?? '');
                        if (parsed == null || parsed <= 0) {
                          return 'Ingresa un monto mayor a cero';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Wrap(
                      spacing: AppSpacing.xs,
                      runSpacing: AppSpacing.xs,
                      children: [
                        ActionChip(
                          label: Text(
                            '+ ${Money.of(context).format((Money.of(context).code == 'COP' ? 50000 : 50) * Money.of(context).scale)}',
                          ),
                          onPressed: isBusy
                              ? null
                              : () => _addQuickAmount(
                                  Money.of(context).code == 'COP' ? 50000 : 50,
                                ),
                        ),
                        ActionChip(
                          label: Text(
                            '+ ${Money.of(context).format((Money.of(context).code == 'COP' ? 150000 : 150) * Money.of(context).scale)}',
                          ),
                          onPressed: isBusy
                              ? null
                              : () => _addQuickAmount(
                                  Money.of(context).code == 'COP'
                                      ? 150000
                                      : 150,
                                ),
                        ),
                        ActionChip(
                          label: Text(
                            '+ ${Money.of(context).format((Money.of(context).code == 'COP' ? 300000 : 300) * Money.of(context).scale)}',
                          ),
                          onPressed: isBusy
                              ? null
                              : () => _addQuickAmount(
                                  Money.of(context).code == 'COP'
                                      ? 300000
                                      : 300,
                                ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.md),
                    TextFormField(
                      controller: _reasonController,
                      enabled: !isBusy,
                      textCapitalization: TextCapitalization.sentences,
                      textInputAction: TextInputAction.next,
                      scrollPadding: const EdgeInsets.only(bottom: 120),
                      decoration: InputDecoration(
                        labelText: 'Motivo del ingreso',
                        hintText: 'Ej. Horas extras fin de semana',
                      ),
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) {
                          return 'Escribe el motivo del ingreso adicional';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    Text('Origen', style: theme.textTheme.titleMedium),
                    const SizedBox(height: AppSpacing.xs),
                    Wrap(
                      spacing: AppSpacing.xs,
                      runSpacing: AppSpacing.xs,
                      children: IncomeOrigins.all.map((origin) {
                        return ChoiceChip(
                          label: Text(origin),
                          selected: _origin == origin,
                          onSelected: isBusy
                              ? null
                              : (_) => setState(() => _origin = origin),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    Text(
                      widget.futureOnly
                          ? 'Primera repetición'
                          : 'Fecha de recepción',
                      style: theme.textTheme.titleMedium,
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    OutlinedButton.icon(
                      onPressed: isBusy ? null : _pickDate,
                      icon: const Icon(Icons.calendar_today_rounded),
                      label: Text(DateFormatter.shortDate(_date)),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    Text(
                      'Medio de recepción',
                      style: theme.textTheme.titleMedium,
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Wrap(
                      spacing: AppSpacing.xs,
                      runSpacing: AppSpacing.xs,
                      children: PaymentMethods.incomeChannels.map((channel) {
                        return ChoiceChip(
                          label: Text(channel),
                          selected: _receptionMethod == channel,
                          onSelected: isBusy
                              ? null
                              : (_) =>
                                    setState(() => _receptionMethod = channel),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    TextFormField(
                      controller: _noteController,
                      enabled: !isBusy,
                      maxLines: 2,
                      scrollPadding: const EdgeInsets.only(bottom: 120),
                      decoration: InputDecoration(
                        labelText: 'Nota (opcional)',
                        hintText: 'Cliente, proyecto o detalle adicional...',
                      ),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(AppSpacing.sm),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SwitchListTile(
                              value: _isRecurring,
                              onChanged:
                                  isBusy || _occurrenceOnly || widget.futureOnly
                                  ? null
                                  : (val) => setState(() => _isRecurring = val),
                              title: const Text('Repetir este ingreso'),
                              subtitle: Text(
                                _occurrenceOnly
                                    ? 'Editas solo este ingreso. Cambia la serie desde Próximas repeticiones en Movimientos.'
                                    : 'Configura las próximas repeticiones; los movimientos ya generados se conservan.',
                              ),
                            ),
                            if (_isRecurring) ...[
                              const SizedBox(height: AppSpacing.xs),
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: AppSpacing.sm,
                                ),
                                child: Wrap(
                                  spacing: AppSpacing.xs,
                                  children:
                                      [
                                        RecurrenceFrequency.weekly,
                                        RecurrenceFrequency.biweekly,
                                        RecurrenceFrequency.monthly,
                                      ].map((freq) {
                                        return ChoiceChip(
                                          label: Text(freq.label),
                                          selected:
                                              _recurrenceFrequency == freq,
                                          onSelected: isBusy
                                              ? null
                                              : (_) => setState(
                                                  () => _recurrenceFrequency =
                                                      freq,
                                                ),
                                        );
                                      }).toList(),
                                ),
                              ),
                              const SizedBox(height: AppSpacing.xs),
                            ],
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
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
                          Icon(
                            Icons.info_outline_rounded,
                            color: semantic.income,
                          ),
                          const SizedBox(width: AppSpacing.xs),
                          Expanded(
                            child: Text(
                              'Este ingreso se suma a "Ingresos adicionales" sin alterar tu salario base mensual.',
                              style: theme.textTheme.bodyMedium,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xl),
                    FilledButton.icon(
                      onPressed: isBusy ? null : _saveOnce,
                      icon: isBusy
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.save_rounded),
                      label: Text(
                        isBusy
                            ? 'Guardando...'
                            : widget.futureOnly
                            ? 'Guardar próximas repeticiones'
                            : _isEditing
                            ? 'Actualizar ingreso'
                            : 'Guardar ingreso',
                      ),
                    ),
                    if (widget.futureOnly)
                      TextButton(
                        onPressed: isBusy ? null : _stopFuture,
                        child: const Text('Detener próximas repeticiones'),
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
