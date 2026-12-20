import 'package:flutter/material.dart';
import 'package:login_signup/core/config/theme_config.dart';
import 'package:login_signup/core/utils/formatters.dart';
import 'package:login_signup/core/widgets/list_state_view.dart';
import 'package:login_signup/features/breb/domain/entities/breb_received_payment.dart';
import 'package:login_signup/features/breb/presentation/controllers/breb_payment_controller.dart';
import 'package:login_signup/shared/widgets/app_dialog_title.dart';
import 'package:login_signup/shared/widgets/app_dialogs.dart';

/// Lista de pagos Bre-B recibidos sin asignar (últimas 24 h). Quien cobra
/// toca el que corresponde a esta cita; devuelve el pago elegido (ya
/// confirmado) o `null`.
class BrebReceivedPaymentsDialog extends StatefulWidget {
  static const refreshKey = Key('breb-unassigned-refresh');
  static const closeKey = Key('breb-unassigned-close');
  static Key paymentKey(String id) => Key('breb-unassigned-$id');

  final BrebPaymentController controller;

  /// Monto del cobro abierto, para avisar si el pago elegido es otro valor.
  final double expected;

  const BrebReceivedPaymentsDialog({
    super.key,
    required this.controller,
    required this.expected,
  });

  static Future<BrebReceivedPayment?> show(
    BuildContext context, {
    required BrebPaymentController controller,
    required double expected,
  }) =>
      showDialog<BrebReceivedPayment>(
        context: context,
        builder: (_) => BrebReceivedPaymentsDialog(
            controller: controller, expected: expected),
      );

  @override
  State<BrebReceivedPaymentsDialog> createState() =>
      _BrebReceivedPaymentsDialogState();
}

class _BrebReceivedPaymentsDialogState
    extends State<BrebReceivedPaymentsDialog> {
  bool _loading = true;
  String? _error;
  List<BrebReceivedPayment> _payments = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final result = await widget.controller.loadUnassigned();
    if (!mounted) return;
    setState(() {
      _loading = false;
      result.fold(
        (_) {
          _payments = const [];
          _error = 'No se pudo cargar (¿hay internet?).';
        },
        (payments) => _payments = payments,
      );
    });
  }

  Future<void> _pick(BrebReceivedPayment payment) async {
    final navigator = Navigator.of(context);
    final difference = widget.expected - payment.amount;
    String? warning;
    if (difference > 9.009) {
      warning = 'Este pago es MENOR que el cobro: se registra como abono de '
          '${formatCop(payment.amount)} y quedan ${formatCop(difference)} '
          'pendientes.';
    } else if (difference < -0.009) {
      warning = 'Este pago es MAYOR que el cobro: se registra '
          '${formatCop(widget.expected)} (lo que se debía).';
    }
    final payer = payment.payerName;
    final confirmed = await AppDialogs.confirm(
      title: '¿Asignar este pago a la cita?',
      message: '${formatCop(payment.amount)}'
          '${payer != null && payer.isNotEmpty ? ' de $payer' : ''}'
          '${warning != null ? '\n\n$warning' : ''}',
      confirmLabel: 'Asignar',
      cancelLabel: 'No',
      icon: Icons.payments_rounded,
    );
    if (confirmed && mounted) navigator.pop(payment);
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 22, 20, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const AppDialogTitle(
                icon: Icons.manage_search_rounded,
                title: 'Pagos recibidos sin asignar',
              ),
              const SizedBox(height: 12),
              Flexible(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 360),
                  child: ListStateView<BrebReceivedPayment>(
                    isLoading: _loading,
                    error: _error,
                    items: _loading ? const [] : _payments,
                    onRetry: _load,
                    emptyIcon: Icons.payments_rounded,
                    emptyMessage:
                        'Todavía no llegó ningún pago sin asignar.',
                    emptySubMessage: 'Si el cliente acaba de transferir, '
                        'espera unos segundos y actualiza.',
                    builder: (context, payments) => ListView.separated(
                      shrinkWrap: true,
                      itemCount: payments.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (_, index) => _PaymentTile(
                        payment: payments[index],
                        expected: widget.expected,
                        onTap: () => _pick(payments[index]),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton.icon(
                    key: BrebReceivedPaymentsDialog.refreshKey,
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: const Text('Actualizar'),
                    onPressed: _loading ? null : _load,
                  ),
                  const SizedBox(width: 8),
                  TextButton(
                    key: BrebReceivedPaymentsDialog.closeKey,
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Cerrar'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PaymentTile extends StatelessWidget {
  final BrebReceivedPayment payment;
  final double expected;
  final VoidCallback onTap;

  const _PaymentTile({
    required this.payment,
    required this.expected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final exact = (expected - payment.amount).abs() < 0.01;
    final received = payment.receivedAt;
    final details = [
      payment.payerName ?? '',
      payment.bankLabel ?? '',
      if (received != null) formatTime(received),
    ].where((text) => text.isNotEmpty).join(' · ');
    return ListTile(
      key: BrebReceivedPaymentsDialog.paymentKey(payment.id),
      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
      leading: Icon(
        exact ? Icons.check_circle_rounded : Icons.payments_rounded,
        color: exact ? context.tokens.success.color : scheme.onSurfaceVariant,
      ),
      title: Text(
        formatCop(payment.amount),
        style: const TextStyle(fontWeight: FontWeight.w800).tabular,
      ),
      subtitle: details.isEmpty ? null : Text(details),
      onTap: onTap,
    );
  }
}
