import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:login_signup/core/config/theme_config.dart';
import 'package:login_signup/core/utils/formatters.dart';
import 'package:login_signup/core/widgets/app_gradient_button.dart';
import 'package:login_signup/core/widgets/error_state.dart';
import 'package:login_signup/core/widgets/loading_state.dart';
import 'package:login_signup/features/breb/presentation/controllers/breb_settings_controller.dart';
import 'package:login_signup/features/breb/presentation/widgets/breb_qr_dialog.dart';
import 'package:login_signup/features/breb/presentation/widgets/breb_recent_emails_sheet.dart';
import 'package:login_signup/features/breb/presentation/widgets/web_payment_alerts_card.dart';
import 'package:login_signup/features/settings/domain/usecases/breb_settings_rules.dart';
import 'package:login_signup/shared/widgets/app_note.dart';
import 'package:login_signup/shared/widgets/app_section_card.dart';

/// Configuración de los cobros Bre-B del negocio (réplica de la pantalla de
/// Menú Plat con el kit de Agendity): la dirección de correo exclusiva del
/// negocio (a la que hay que reenviar los avisos de pago recibido), sus
/// llaves (se muestran TODAS al cobrar, porque no se sabe de antemano cuál
/// va a usar el cliente) y cuándo debe sonar un pago. Solo Owner.
class BrebSettingsScreen extends GetView<BrebSettingsController> {
  static const saveKey = Key('breb-save');
  static const emailKey = Key('breb-inbound-email');
  static const recentEmailsKey = Key('breb-recent-emails');
  static const addLlaveKey = Key('breb-add-llave');
  static const maxLlavesKey = Key('breb-max-llaves');
  static const notifyAllKey = Key('breb-notify-all');
  static Key labelKey(String id) => Key('breb-llave-label-$id');
  static Key llaveKey(String id) => Key('breb-llave-value-$id');
  static Key qrTemplateKey(String id) => Key('breb-llave-qr-$id');
  static Key testQrKey(String id) => Key('breb-llave-test-qr-$id');
  static Key removeKey(String id) => Key('breb-llave-remove-$id');

  const BrebSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Bre-B')),
      bottomNavigationBar: Obx(() {
        if (controller.status.value != BrebSettingsStatus.ready) {
          return const SizedBox.shrink();
        }
        final saving = controller.isSaving.value;
        return SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: AppGradientButton(
              key: saveKey,
              label: saving ? 'Guardando…' : 'Guardar cambios',
              icon: Icons.save_rounded,
              expand: true,
              loading: saving,
              onPressed: saving ? null : controller.save,
            ),
          ),
        );
      }),
      body: Obx(() {
        switch (controller.status.value) {
          case BrebSettingsStatus.loading:
            return const LoadingState(message: 'Cargando Bre-B…');
          case BrebSettingsStatus.error:
            final isFinal = controller.loadErrorIsFinal.value;
            return ErrorState(
              title: isFinal ? 'Sin acceso' : 'No se pudo cargar',
              icon: isFinal ? Icons.lock_rounded : Icons.warning_amber_rounded,
              message: controller.loadError.value ?? '',
              onRetry: isFinal ? null : controller.load,
            );
          case BrebSettingsStatus.ready:
            return ListView(
              padding: const EdgeInsets.only(top: 12, bottom: 24),
              children: const [
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: 16),
                  child: AppNote(
                    'Cuando cobras con Bre-B, el sistema detecta la '
                    'transferencia solo — sin comisiones y sin dar acceso a '
                    'tu correo, solo el reenvío que vos configuras.',
                    tone: AppTone.info,
                    icon: Icons.bolt_rounded,
                  ),
                ),
                // Navegador / PWA: activar los avisos de pago (en la app
                // instalada no pinta nada).
                Padding(
                  padding: EdgeInsets.fromLTRB(16, 10, 16, 0),
                  child: WebPaymentAlertsCard(),
                ),
                _ForwardingCard(),
                _LlavesCard(),
                _NotifyCard(),
              ],
            );
        }
      }),
    );
  }
}

/// 1. La dirección a la que se reenvían los avisos del banco.
class _ForwardingCard extends GetView<BrebSettingsController> {
  const _ForwardingCard();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final muted =
        theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant);
    return AppSectionCard(
      icon: Icons.forward_to_inbox_rounded,
      title: '1. Reenvía los avisos de tu banco acá',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'En tu correo (Gmail/Outlook) crea una regla que reenvíe '
            'automáticamente los avisos de pago recibido a esta dirección. '
            'Funciona con Nequi (nequinotificaciones@nequi.com.co) y '
            'Bancolombia (el remitente termina en '
            'notificacionesbancolombia.com) — puedes agregar los dos si usas '
            'ambos.\n\n'
            'No escribas el remitente de memoria: abre un aviso real de tu '
            'banco y copia de ahí la dirección exacta. Con una sola letra '
            'distinta el reenvío no funciona y el pago no suena.',
            style: theme.textTheme.bodyMedium
                ?.copyWith(color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 12),
          Obx(() {
            final email = controller.inboundEmail.value;
            return Semantics(
              button: email.isNotEmpty,
              label: email.isEmpty
                  ? 'Dirección de correo: cargando'
                  : 'Copiar la dirección $email',
              excludeSemantics: true,
              child: Material(
                color: scheme.surfaceContainerHighest,
                shape: RoundedRectangleBorder(
                  borderRadius: AppRadii.chipRadius,
                  side: BorderSide(color: scheme.outlineVariant),
                ),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  key: BrebSettingsScreen.emailKey,
                  onTap: email.isEmpty ? null : controller.copyEmail,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            email.isEmpty ? 'Cargando…' : email,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: scheme.onSurface,
                            ),
                          ),
                        ),
                        if (email.isNotEmpty)
                          Icon(Icons.copy_rounded,
                              size: 16, color: scheme.primary),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }),
          const SizedBox(height: 8),
          Text(
            'Cada correo aprobado se concilia solo con el cobro que esté '
            'esperando ese monto.',
            style: muted,
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            key: BrebSettingsScreen.recentEmailsKey,
            onPressed: () =>
                BrebRecentEmailsSheet.show(context, controller: controller),
            icon: const Icon(Icons.mail_outline_rounded, size: 18),
            label: const Text('Ver correos recibidos'),
          ),
          const SizedBox(height: 6),
          Text(
            'Útil para confirmar reenvíos de Gmail/Outlook (te pide confirmar '
            'la dirección la primera vez) o para revisar por qué un pago no '
            'se concilió solo.',
            style: muted,
          ),
        ],
      ),
    );
  }
}

/// 2. Las llaves del negocio.
class _LlavesCard extends GetView<BrebSettingsController> {
  const _LlavesCard();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final muted =
        theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant);
    return AppSectionCard(
      icon: Icons.key_rounded,
      title: '2. Tus llaves Bre-B',
      child: Obx(() {
        final entries = controller.llaves.toList();
        final canAdd = controller.canAddLlave;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Agrega una por cada banco (Nequi, Bancolombia, etc.). Al '
              'cobrar, se le muestran TODAS al cliente para que transfiera a '
              'la que tenga a mano.',
              style: muted,
            ),
            const SizedBox(height: 12),
            for (final entry in entries)
              Padding(
                key: ValueKey('breb-llave-${entry.id}'),
                padding: const EdgeInsets.only(bottom: 10),
                child: _LlaveRow(entry: entry),
              ),
            const SizedBox(height: 2),
            OutlinedButton.icon(
              key: BrebSettingsScreen.addLlaveKey,
              onPressed: canAdd ? controller.addLlave : null,
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('Agregar otra llave'),
            ),
            if (!canAdd) ...[
              const SizedBox(height: 6),
              Text(
                'Llegaste al máximo de ${BrebSettingsRules.maxLlaves} llaves.',
                key: BrebSettingsScreen.maxLlavesKey,
                style: muted,
              ),
            ],
          ],
        );
      }),
    );
  }
}

class _LlaveRow extends GetView<BrebSettingsController> {
  final BrebLlaveEntry entry;

  const _LlaveRow({required this.entry});

  Future<void> _testQr(BuildContext context) async {
    final payload = await controller.testQr(entry);
    if (payload == null || !context.mounted) return;
    await BrebQrDialog.show(
      context,
      title: 'QR de prueba',
      caption: 'Monto de prueba: ${formatCop(controller.qrTestAmount)} '
          '(no se cobra nada)',
      payload: payload,
      size: 220,
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 10, 2, 6),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: AppRadii.chipRadius,
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              children: [
                TextField(
                  key: BrebSettingsScreen.labelKey(entry.id),
                  controller: entry.labelController,
                  maxLength: BrebSettingsRules.maxLabelLength,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    labelText: 'Nombre (Nequi, Bancolombia...)',
                    isDense: true,
                    counterText: '',
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  key: BrebSettingsScreen.llaveKey(entry.id),
                  controller: entry.llaveController,
                  maxLength: BrebSettingsRules.maxLlaveLength,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    labelText: 'Llave',
                    hintText: 'Ej: 3001234567 o @tullave',
                    prefixIcon: Icon(Icons.bolt_rounded, size: 20),
                    isDense: true,
                    counterText: '',
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  key: BrebSettingsScreen.qrTemplateKey(entry.id),
                  controller: entry.qrTemplateController,
                  maxLines: 3,
                  minLines: 1,
                  maxLength: BrebSettingsRules.maxQrTemplateLength,
                  style: Theme.of(context).textTheme.bodySmall,
                  decoration: const InputDecoration(
                    labelText: 'Plantilla de QR (opcional)',
                    hintText: 'Pega acá el texto del QR que te dio el banco',
                    prefixIcon: Icon(Icons.qr_code_2_rounded, size: 20),
                    isDense: true,
                    counterText: '',
                  ),
                ),
                const SizedBox(height: 2),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Obx(() {
                    final testing = controller.testingQrOf.value == entry.id;
                    return TextButton.icon(
                      key: BrebSettingsScreen.testQrKey(entry.id),
                      onPressed: testing ? null : () => _testQr(context),
                      icon: testing
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.visibility_rounded, size: 16),
                      label: const Text('Probar QR'),
                    );
                  }),
                ),
              ],
            ),
          ),
          IconButton(
            key: BrebSettingsScreen.removeKey(entry.id),
            onPressed: () => controller.removeLlave(entry),
            icon: Icon(Icons.delete_outline_rounded, color: scheme.error),
            tooltip: 'Quitar llave',
          ),
        ],
      ),
    );
  }
}

/// 3. "Que suene todo pago".
class _NotifyCard extends GetView<BrebSettingsController> {
  const _NotifyCard();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
        color: theme.colorScheme.onSurfaceVariant, height: 1.35);
    return AppSectionCard(
      icon: Icons.volume_up_rounded,
      title: '3. ¿Cuándo debe sonar un pago?',
      child: Obx(() {
        final all = controller.notifyAllPayments.value;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SwitchListTile(
              key: BrebSettingsScreen.notifyAllKey,
              contentPadding: EdgeInsets.zero,
              value: all,
              onChanged: controller.setNotifyAllPayments,
              title: const Text(
                'Que suene todo pago que llegue',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: Text(
                all
                    ? 'Suena y dice el monto cada vez que te pagan por Bre-B, '
                        'aunque nadie haya abierto un cobro en la app (por '
                        'ejemplo, con el QR impreso en un papel).'
                    : 'Como siempre: solo suena el pago del cobro que abriste '
                        'en la app.',
                style: muted,
              ),
            ),
            if (all) ...[
              const Divider(height: 16),
              Text(
                'Les suena a los equipos de tu negocio que pueden cobrar. Un '
                'pago que llegue sin cobro abierto NO se suma solo a ninguna '
                'cita. Para registrarlo: cobra esa cita por Bre-B y toca '
                '"¿Ya pagó y no se confirma? Buscar pago" (sirve durante 24 '
                'horas).',
                style: muted,
              ),
            ],
            const SizedBox(height: 4),
            Text('Toca "Guardar cambios" para que quede guardado.',
                style: muted),
          ],
        );
      }),
    );
  }
}
