import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:login_signup/core/config/theme_config.dart';
import 'package:login_signup/core/utils/formatters.dart';
import 'package:login_signup/core/widgets/app_gradient_button.dart';
import 'package:login_signup/core/widgets/loading_state.dart';
import 'package:login_signup/core/widgets/state_illustration.dart';
import 'package:login_signup/features/breb/domain/entities/breb_charge.dart';
import 'package:login_signup/features/breb/presentation/controllers/breb_payment_controller.dart';
import 'package:login_signup/features/breb/presentation/widgets/breb_qr_dialog.dart';
import 'package:login_signup/features/breb/presentation/widgets/breb_received_payments_dialog.dart';
import 'package:login_signup/features/breb/presentation/widgets/web_payment_alerts_card.dart';
import 'package:login_signup/shared/widgets/app_dialog_title.dart';
import 'package:login_signup/shared/widgets/app_snackbar.dart';

/// Diálogo completo del cobro Bre-B de una cita (transferencia directa con
/// llave), réplica del de Menú Plat con el kit de Agendity.
///
/// Se abre con [BrebPaymentDialog.show] cuando en "Registrar pago" se elige
/// Bre-B. Devuelve `true` cuando el pago se confirma.
///
/// Quien cobra le muestra la llave al cliente, que transfiere desde su banco;
/// si la llave tiene un QR configurado (Bre-B → llaves), también puede
/// mostrarle un QR con el monto ya puesto. La confirmación llega por el
/// correo que reenvía el negocio: el servidor la concilia y avisa por push
/// (con la consulta cada 3 s como red de seguridad).
class BrebPaymentDialog extends StatefulWidget {
  static const closeKey = Key('breb-close');
  static const amountKey = Key('breb-amount');
  static const adjustmentKey = Key('breb-adjustment');
  static const countdownKey = Key('breb-countdown');
  static const findPaymentKey = Key('breb-find-payment');
  static const cancelKey = Key('breb-cancel');
  static const retryKey = Key('breb-retry');
  static const doneKey = Key('breb-done');
  static Key keyTile(String id) => Key('breb-key-$id');
  static Key keyQr(String id) => Key('breb-key-qr-$id');

  final BrebPaymentController controller;
  final String appointmentId;
  final double amount;

  /// Para pruebas e imágenes: estado fijo de la franja de avisos web.
  final WebPaymentAlertsCard alertsCard;

  const BrebPaymentDialog({
    super.key,
    required this.controller,
    required this.appointmentId,
    required this.amount,
    this.alertsCard = const WebPaymentAlertsCard(compact: true),
  });

  /// Abre el cobro de [amount] para la cita [appointmentId]. `true` si el
  /// banco confirmó el pago. Al cerrarse cancela el cobro que siga abierto y
  /// borra el controller (el siguiente cobro empieza limpio).
  static Future<bool> show({
    required String appointmentId,
    required double amount,
  }) async {
    final controller = Get.find<BrebPaymentController>();
    final confirmed = await Get.dialog<bool>(
      BrebPaymentDialog(
        controller: controller,
        appointmentId: appointmentId,
        amount: amount,
      ),
      barrierDismissible: false,
    );
    controller.cancel();
    Get.delete<BrebPaymentController>(force: true);
    return confirmed ?? false;
  }

  @override
  State<BrebPaymentDialog> createState() => _BrebPaymentDialogState();
}

class _BrebPaymentDialogState extends State<BrebPaymentDialog> {
  /// Segundos que se muestra "¡Pago confirmado!" antes de cerrarse solo.
  static const _autoCloseSeconds = 6;

  /// La ruta de ESTE diálogo: para cerrar también lo que esté abierto encima
  /// (QR ampliado, "Buscar pago") sin cerrar nada de más abajo.
  ModalRoute<dynamic>? _route;
  Worker? _stateWorker;
  Timer? _autoCloseTimer;
  final RxInt _closeIn = 0.obs;
  bool _closed = false;

  BrebPaymentController get _controller => widget.controller;

  void _createCharge() {
    _controller.createCharge(
      appointmentId: widget.appointmentId,
      amount: widget.amount,
    );
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _createCharge());
    // El cierre automático se arranca UNA vez, cuando el estado pasa a
    // pagado (dentro de `build` cada redibujo sumaría otro cierre).
    _stateWorker = ever<BrebPaymentState>(_controller.state, (state) {
      if (state == BrebPaymentState.paid) _startAutoClose();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _route ??= ModalRoute.of(context);
  }

  @override
  void dispose() {
    _stateWorker?.dispose();
    _autoCloseTimer?.cancel();
    super.dispose();
  }

  void _startAutoClose() {
    if (_autoCloseTimer != null || _closed) return;
    // Lo que esté abierto encima (QR ampliado, "Buscar pago") se cierra ya,
    // para que se vea "¡Pago confirmado!" durante la cuenta atrás.
    final route = _route;
    if (mounted && route != null && route.isActive && !route.isCurrent) {
      Navigator.of(context).popUntil((r) => r == route);
    }
    HapticFeedback.mediumImpact();
    _closeIn.value = _autoCloseSeconds;
    _autoCloseTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      _closeIn.value = _closeIn.value - 1;
      if (_closeIn.value <= 0) _closeAsPaid();
    });
  }

  /// Cierra lo que haya encima y este diálogo, devolviendo `true` para que
  /// quien lo abrió refresque la cita.
  void _closeAsPaid() {
    _autoCloseTimer?.cancel();
    if (_closed || !mounted) return;
    final route = _route;
    if (route == null || !route.isActive) return;
    _closed = true;
    final navigator = Navigator.of(context);
    navigator.popUntil((r) => r == route);
    navigator.pop(true);
  }

  void _cancel() {
    // Con el pago ya confirmado, la X es "cerrar", nunca "cancelar":
    // devolver `false` dejaría la cita sin refrescar.
    if (_controller.state.value == BrebPaymentState.paid) {
      _closeAsPaid();
      return;
    }
    if (_closed) return;
    _closed = true;
    _controller.cancel();
    Navigator.of(context).pop(false);
  }

  /// Monto del cobro en curso (el ajustado si el servidor lo ajustó).
  double get _amount {
    final value = _controller.chargeAmount.value;
    return value > 0 ? value : widget.amount;
  }

  /// Se asignó a mano un pago menor que lo que se debía (más allá del
  /// redondeo de hasta $9): quedó como abono.
  bool get _isPartial =>
      _controller.requestedAmount.value - _controller.chargeAmount.value >
      9.009;

  Future<void> _openReceivedPayments() async {
    final picked = await BrebReceivedPaymentsDialog.show(
      context,
      controller: _controller,
      expected: _amount,
    );
    if (picked == null || !mounted) return;
    final error = await _controller.assignReceived(picked);
    if (error != null) AppSnackbar.error(error, title: 'No se pudo asignar');
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final isSmall = media.size.height < 700;

    // Atrás (Android o gesto) pasa por la misma lógica que la X: con el pago
    // confirmado cierra como pagado; si no, cancela el cobro.
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _cancel();
      },
      child: Dialog(
        insetPadding: EdgeInsets.symmetric(
          horizontal: isSmall ? 12 : 24,
          vertical: isSmall ? 12 : 32,
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 400,
            maxHeight: media.size.height * 0.92,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(
                    isSmall ? 14 : 20, isSmall ? 14 : 20, 8, 4),
                child: AppDialogTitle(
                  icon: Icons.bolt_rounded,
                  title: 'Pago con Bre-B',
                  trailing: IconButton(
                    key: BrebPaymentDialog.closeKey,
                    tooltip: 'Cerrar',
                    icon: const Icon(Icons.close_rounded),
                    onPressed: _cancel,
                  ),
                ),
              ),
              Padding(
                padding: EdgeInsets.symmetric(horizontal: isSmall ? 14 : 20),
                child: Obx(_buildAmount),
              ),
              Flexible(
                child: SingleChildScrollView(
                  padding: EdgeInsets.all(isSmall ? 14 : 20),
                  child: Obx(() => _buildBody(context)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// El monto a transferir puede venir ajustado (hasta $9 menos) para que
  /// sea único entre los cobros pendientes: es el que el cliente DEBE enviar.
  Widget _buildAmount() {
    final theme = Theme.of(context);
    final adjustment = _controller.adjustment;
    final waiting = _controller.state.value == BrebPaymentState.waiting;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          formatCop(_amount),
          key: BrebPaymentDialog.amountKey,
          style: theme.textTheme.headlineSmall
              ?.copyWith(
                color: context.tokens.success.color,
                fontWeight: FontWeight.w800,
              )
              .tabular,
        ),
        if (adjustment > 0 && waiting)
          Text(
            'Ajustado −${formatCop(adjustment)} para identificar el pago al '
            'instante. Pídele al cliente este valor exacto.',
            key: BrebPaymentDialog.adjustmentKey,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
      ],
    );
  }

  Widget _buildBody(BuildContext context) {
    switch (_controller.state.value) {
      case BrebPaymentState.idle:
      case BrebPaymentState.creatingCharge:
        return const Padding(
          padding: EdgeInsets.symmetric(vertical: 40),
          child: LoadingState(message: 'Iniciando cobro…', skeleton: false),
        );
      case BrebPaymentState.waiting:
        return _buildWaiting(context);
      case BrebPaymentState.paid:
        return _buildSuccess(context);
      case BrebPaymentState.expired:
        return _buildExpired(context);
      case BrebPaymentState.error:
        return _buildError(context);
    }
  }

  Widget _buildWaiting(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final llaves = _controller.llaves;
    final seconds = _controller.secondsLeft.value;
    final expired = seconds <= 0 && _controller.expiresAt.value != null;

    return Column(
      children: [
        Text(
          llaves.length > 1
              ? 'Dale al cliente cualquiera de estas llaves para que '
                  'transfiera desde su banco'
              : 'Dale esta llave al cliente para que transfiera desde su banco',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium
              ?.copyWith(color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: 16),

        // Navegador: invitar a activar los avisos (solo si aún se puede).
        widget.alertsCard,

        // Llave(s), en grande y copiables. El negocio puede tener varias
        // (una por banco): se muestran todas para que el cliente use la que
        // tenga a mano.
        if (llaves.isNotEmpty)
          for (final llave in llaves)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: _LlaveCard(llave: llave, amount: _amount),
            )
        else
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(
              'Configura al menos una llave Bre-B del negocio en '
              'Mi negocio → Bre-B.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(color: scheme.error),
            ),
          ),

        const SizedBox(height: 16),

        if (!expired) ...[
          _CountdownBar(
            secondsLeft: seconds,
            totalSeconds: _controller.totalSeconds.value,
          ),
          const SizedBox(height: 4),
          Text(
            'Expira en ${_formatSeconds(seconds)}',
            key: BrebPaymentDialog.countdownKey,
            style: theme.textTheme.bodySmall
                ?.copyWith(
                  color: seconds <= 60 ? scheme.error : scheme.onSurfaceVariant,
                )
                .tabular,
          ),
        ] else ...[
          Icon(Icons.timer_off_rounded,
              color: context.tokens.warning.color, size: 28),
          const SizedBox(height: 4),
          Text('Cobro expirado', style: theme.textTheme.bodySmall),
        ],

        const SizedBox(height: 20),

        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                'Esperando confirmación de pago…',
                style: theme.textTheme.bodySmall,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        _findReceivedButton(),
        const SizedBox(height: 8),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton(
            key: BrebPaymentDialog.cancelKey,
            onPressed: _cancel,
            child: const Text('Cancelar'),
          ),
        ),
      ],
    );
  }

  /// Red de seguridad: el cliente ya transfirió pero el pago no se asignó
  /// solo (mandó otro valor, llegó tarde…). Quien cobra lo busca entre los
  /// pagos recibidos y lo asigna a esta cita.
  Widget _findReceivedButton() {
    return TextButton.icon(
      key: BrebPaymentDialog.findPaymentKey,
      icon: const Icon(Icons.manage_search_rounded, size: 18),
      label: const Text('¿Ya pagó y no se confirma? Buscar pago'),
      onPressed: _openReceivedPayments,
    );
  }

  Widget _buildSuccess(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = context.tokens;
    final payer = _controller.payerName.value;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: Column(
        children: [
          const StateIllustration(
            icon: Icons.check_circle_rounded,
            tone: AppTone.success,
          ),
          const SizedBox(height: 16),
          Text(
            '¡Pago confirmado!',
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w800,
              color: tokens.success.color,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            formatCop(_amount),
            style: theme.textTheme.headlineSmall
                ?.copyWith(fontWeight: FontWeight.w800)
                .tabular,
          ),
          if (_isPartial) ...[
            const SizedBox(height: 4),
            Text(
              'Abono — queda saldo pendiente por cobrar.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: tokens.warning.color,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          const SizedBox(height: 8),
          Text(
            payer.isNotEmpty
                ? 'Transferencia de $payer confirmada.'
                : 'Transferencia confirmada.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium
                ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: 20),
          Obx(
            () => AppGradientButton(
              key: BrebPaymentDialog.doneKey,
              label: _closeIn.value > 0 ? 'Listo (${_closeIn.value})' : 'Listo',
              expand: true,
              onPressed: _closeAsPaid,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildExpired(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: Column(
        children: [
          Icon(Icons.timer_off_rounded,
              color: context.tokens.warning.color, size: 48),
          const SizedBox(height: 12),
          Text(
            'El cobro expiró',
            style: theme.textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Text(
            'El cliente no transfirió a tiempo.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium
                ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: 8),
          _findReceivedButton(),
          const SizedBox(height: 12),
          _cancelAndRetry(),
        ],
      ),
    );
  }

  Widget _buildError(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: Column(
        children: [
          Icon(Icons.error_outline_rounded, color: scheme.error, size: 48),
          const SizedBox(height: 12),
          Text(
            'Error al iniciar el cobro',
            style: theme.textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Text(
            _controller.errorMsg.value,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall
                ?.copyWith(color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 20),
          _cancelAndRetry(),
        ],
      ),
    );
  }

  Widget _cancelAndRetry() {
    return Row(
      children: [
        Expanded(
          child: OutlinedButton(
            key: BrebPaymentDialog.cancelKey,
            onPressed: _cancel,
            child: const Text('Cancelar'),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: FilledButton.icon(
            key: BrebPaymentDialog.retryKey,
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: const Text('Reintentar'),
            onPressed: _createCharge,
          ),
        ),
      ],
    );
  }

  static String _formatSeconds(int seconds) {
    final minutes = seconds ~/ 60;
    final rest = seconds % 60;
    return '${minutes.toString().padLeft(2, '0')}:'
        '${rest.toString().padLeft(2, '0')}';
  }
}

/// Una llave del negocio, como tarjeta copiable. Con una sola llave el
/// nombre es decorativo; con varias, es lo que le permite al cliente
/// distinguir "esta es la de Nequi" de "esta es la de Bancolombia".
class _LlaveCard extends StatelessWidget {
  final BrebChargeKey llave;
  final double amount;

  const _LlaveCard({required this.llave, required this.amount});

  void _copy() {
    Clipboard.setData(ClipboardData(text: llave.llave));
    AppSnackbar.info('${llave.label} copiada al portapapeles',
        title: 'Copiado');
  }

  void _showQr(BuildContext context) {
    final payload = llave.qrPayload;
    if (payload == null) return;
    BrebQrDialog.show(
      context,
      title: llave.label,
      headline: formatCop(amount),
      payload: payload,
      note: 'El cliente escanea con la app de su banco — el monto ya viene '
          'incluido, no hace falta que lo escriba.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    const top = BorderRadius.vertical(top: Radius.circular(AppRadii.card));
    const bottom =
        BorderRadius.vertical(bottom: Radius.circular(AppRadii.card));
    return Material(
      color: scheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: AppRadii.cardRadius,
        side: BorderSide(color: scheme.primary, width: 1.5),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Semantics(
            button: true,
            label: 'Copiar la llave ${llave.label}: ${llave.llave}',
            excludeSemantics: true,
            child: InkWell(
              key: BrebPaymentDialog.keyTile(llave.id),
              borderRadius: llave.hasQr ? top : AppRadii.cardRadius,
              onTap: _copy,
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
                child: SizedBox(
                  width: double.infinity,
                  child: Column(
                    children: [
                      Text(
                        llave.label.toUpperCase(),
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.6,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        llave.llave,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: scheme.onSurface,
                          letterSpacing: 1,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.copy_rounded,
                              size: 14, color: scheme.onSurfaceVariant),
                          const SizedBox(width: 4),
                          Text(
                            'Toca para copiar',
                            style: theme.textTheme.bodySmall
                                ?.copyWith(color: scheme.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          // Solo si el negocio configuró el QR de ESTA llave; si no, el
          // cliente igual puede transferir con el texto de arriba.
          if (llave.hasQr) ...[
            const Divider(height: 1),
            InkWell(
              key: BrebPaymentDialog.keyQr(llave.id),
              borderRadius: bottom,
              onTap: () => _showQr(context),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.qr_code_2_rounded,
                        size: 18, color: scheme.primary),
                    const SizedBox(width: 6),
                    Text(
                      'Mostrar QR',
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: scheme.primary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Barra de la cuenta atrás: del tono de éxito al de aviso y al de error
/// según lo que queda.
class _CountdownBar extends StatelessWidget {
  final int secondsLeft;
  final int totalSeconds;

  const _CountdownBar({required this.secondsLeft, required this.totalSeconds});

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final ratio = totalSeconds > 0 ? secondsLeft / totalSeconds : 0.0;
    final color = ratio > 0.4
        ? tokens.success.color
        : ratio > 0.15
            ? tokens.warning.color
            : tokens.error.color;

    return ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: LinearProgressIndicator(
        value: ratio.clamp(0.0, 1.0),
        backgroundColor: color.withValues(alpha: 0.15),
        valueColor: AlwaysStoppedAnimation(color),
        minHeight: 6,
      ),
    );
  }
}
