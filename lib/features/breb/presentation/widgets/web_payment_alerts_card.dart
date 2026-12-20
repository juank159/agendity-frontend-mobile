import 'package:flutter/material.dart';
import 'package:login_signup/core/config/theme_config.dart';
import 'package:login_signup/core/services/payment_alert_rules.dart';
import 'package:login_signup/core/services/push_notification_service.dart';
import 'package:login_signup/core/services/web_push_rules.dart';
import 'package:login_signup/core/widgets/app_gradient_button.dart';
import 'package:login_signup/shared/widgets/app_card.dart';
import 'package:login_signup/shared/widgets/app_pill.dart';
import 'package:login_signup/shared/widgets/app_snackbar.dart';

/// "Activar avisos de pago" en el NAVEGADOR / PWA (réplica de Menú Plat). En
/// la app nativa no se pinta nada (allá el permiso lo pide el sistema).
///
/// - [compact] = franja corta para el cobro Bre-B: solo aparece cuando aún
///   se puede activar (o falta instalarla en el iPhone), para no estorbar.
/// - Completa = tarjeta de la pantalla de Bre-B, con todos los estados
///   (activado, bloqueado, sin configurar, navegador sin soporte).
class WebPaymentAlertsCard extends StatefulWidget {
  static const cardKey = Key('web-payment-alerts');
  static const enableKey = Key('web-payment-alerts-enable');
  static const testVoiceKey = Key('web-payment-alerts-test-voice');

  /// Monto de la frase de prueba ("Recibiste 50000 pesos").
  static const testVoiceAmount = 50000;

  final bool compact;

  /// Para pruebas e imágenes: fija el estado en vez de leer el navegador.
  final WebPushStatus? debugStatus;

  /// Pide el permiso y registra el navegador; por defecto,
  /// `PushNotificationService.enableWebPush`.
  final Future<WebPushStatus> Function()? enable;

  /// Dice una frase en el navegador; por defecto,
  /// `PushNotificationService.speakPaymentInBrowser`.
  final Future<void> Function(String voice)? speak;

  const WebPaymentAlertsCard({
    super.key,
    this.compact = false,
    this.debugStatus,
    this.enable,
    this.speak,
  });

  @override
  State<WebPaymentAlertsCard> createState() => _WebPaymentAlertsCardState();
}

class _WebPaymentAlertsCardState extends State<WebPaymentAlertsCard> {
  late WebPushStatus _status =
      widget.debugStatus ?? PushNotificationService.webStatus();
  bool _busy = false;

  void _speakTest() {
    final speak =
        widget.speak ?? PushNotificationService.speakPaymentInBrowser;
    speak(paymentVoiceText(WebPaymentAlertsCard.testVoiceAmount)).ignore();
  }

  void _enable() {
    if (_busy) return;
    setState(() => _busy = true);
    // Se llama YA, dentro del toque: el navegador solo muestra la pregunta
    // de permiso si viene de un gesto del usuario.
    final enable = widget.enable ?? PushNotificationService.enableWebPush;
    enable().then((status) {
      if (!mounted) return;
      setState(() {
        _status = status;
        _busy = false;
      });
      if (status == WebPushStatus.enabled) {
        AppSnackbar.success(
          'Te avisaremos cada pago Bre-B en este navegador.',
          title: 'Avisos de pago activados',
        );
        _speakTest();
      } else if (status == WebPushStatus.blocked) {
        AppSnackbar.warning(
          'Para activarlos, permite las notificaciones de esta página en el '
          'navegador.',
          title: 'Avisos bloqueados',
        );
      }
    }, onError: (Object _) {
      if (mounted) setState(() => _busy = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final status = _status;
    if (status == WebPushStatus.notWeb) return const SizedBox.shrink();
    if (widget.compact &&
        status != WebPushStatus.canAsk &&
        status != WebPushStatus.iosNeedsInstall) {
      return const SizedBox.shrink();
    }
    final copy = webPushCopy(status);
    final tokens = context.tokens;
    final colors = switch (status) {
      WebPushStatus.enabled => tokens.success,
      WebPushStatus.blocked => tokens.warning,
      WebPushStatus.unsupported ||
      WebPushStatus.notConfigured =>
        AppPill.neutral(context),
      _ => tokens.info,
    };
    final icon = switch (status) {
      WebPushStatus.enabled => Icons.notifications_active_rounded,
      WebPushStatus.blocked => Icons.notifications_off_rounded,
      WebPushStatus.iosNeedsInstall => Icons.add_to_home_screen_rounded,
      _ => Icons.notifications_none_rounded,
    };
    final text = Theme.of(context).textTheme;

    if (widget.compact) {
      return AppCard(
        key: WebPaymentAlertsCard.cardKey,
        depth: 0,
        color: colors.container,
        borderRadius: AppRadii.fieldRadius,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            Icon(icon, color: colors.onContainer, size: 22),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                status == WebPushStatus.canAsk
                    ? 'Activa los avisos para enterarte del pago aunque '
                        'cierres la app.'
                    : 'En iPhone, instala la app en la pantalla de inicio '
                        'para recibir avisos de pago.',
                style: text.bodySmall?.copyWith(
                  color: colors.onContainer,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            if (status == WebPushStatus.canAsk) ...[
              const SizedBox(width: 8),
              TextButton(
                key: WebPaymentAlertsCard.enableKey,
                onPressed: _busy ? null : _enable,
                child: Text(_busy ? 'Activando…' : 'Activar'),
              ),
            ],
          ],
        ),
      );
    }

    final action = copy.action;
    return AppCard(
      key: WebPaymentAlertsCard.cardKey,
      depth: 1,
      color: colors.container,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: colors.color.withValues(alpha: 0.14),
                  borderRadius: AppRadii.chipRadius,
                ),
                alignment: Alignment.center,
                child: Icon(icon, color: colors.onContainer, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      copy.title,
                      style: text.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: colors.onContainer,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      copy.body,
                      style: text.bodySmall
                          ?.copyWith(height: 1.35, color: colors.onContainer),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (action != null && status == WebPushStatus.canAsk) ...[
            const SizedBox(height: 14),
            AppGradientButton(
              key: WebPaymentAlertsCard.enableKey,
              label: action,
              icon: Icons.notifications_active_rounded,
              loading: _busy,
              expand: true,
              onPressed: _busy ? null : _enable,
            ),
          ] else if (action != null && status == WebPushStatus.enabled) ...[
            const SizedBox(height: 14),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                key: WebPaymentAlertsCard.testVoiceKey,
                onPressed: _speakTest,
                icon: const Icon(Icons.record_voice_over_rounded, size: 18),
                label: Text(action),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
