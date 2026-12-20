import 'package:flutter/material.dart';
import 'package:login_signup/core/config/theme_config.dart';
import 'package:login_signup/core/utils/formatters.dart';
import 'package:login_signup/core/widgets/list_state_view.dart';
import 'package:login_signup/features/breb/domain/entities/breb_received_email.dart';
import 'package:login_signup/features/breb/presentation/controllers/breb_settings_controller.dart';
import 'package:login_signup/shared/widgets/app_sheet.dart';

/// Texto del motivo por el que un correo no se concilió solo (los de Menú
/// Plat). Un motivo sin texto propio se muestra tal como lo manda el
/// servidor.
String brebEmailReasonLabel(BrebReceivedEmail email) {
  switch (email.reason) {
    case BrebEmailReason.unknownSlug:
      return 'Dirección desconocida';
    case BrebEmailReason.notApproved:
      return 'Remitente no reconocido (ej. confirmación de reenvío de Gmail)';
    case BrebEmailReason.notASale:
      return 'Es de un banco reconocido, pero no es un aviso de pago recibido';
    case BrebEmailReason.parseError:
      return 'No se pudo leer el formato';
    case BrebEmailReason.statusRejected:
      return 'Pago con estado rechazado/no aprobado';
    case BrebEmailReason.noPendingMatch:
      return 'No había ningún cobro esperando ese monto';
    case BrebEmailReason.multipleMatches:
      return 'Ambiguo — varios cobros con el mismo monto';
    case BrebEmailReason.registrationFailed:
      return 'El pago llegó pero no se pudo registrar solo — revisar a mano';
    case BrebEmailReason.alreadyClaimed:
    case null:
      return email.rawReason;
  }
}

/// Lista los últimos correos que llegaron a la dirección Bre-B del negocio y
/// no se conciliaron solos: confirmaciones de reenvío (Gmail u Outlook, con
/// su enlace o su código) y avisos del banco que no encontraron su cobro.
class BrebRecentEmailsSheet extends StatefulWidget {
  static const refreshKey = Key('breb-emails-refresh');
  static Key emailKey(String id) => Key('breb-email-$id');

  /// Lo que se muestra de cada correo, como máximo.
  static const maxBodyLength = 500;

  final BrebSettingsController controller;

  const BrebRecentEmailsSheet({super.key, required this.controller});

  static Future<void> show(
    BuildContext context, {
    required BrebSettingsController controller,
  }) =>
      AppSheet.show<void>(
        context,
        title: 'Correos recibidos',
        icon: Icons.mail_outline_rounded,
        builder: (_) => BrebRecentEmailsSheet(controller: controller),
      );

  @override
  State<BrebRecentEmailsSheet> createState() => _BrebRecentEmailsSheetState();
}

class _BrebRecentEmailsSheetState extends State<BrebRecentEmailsSheet> {
  bool _loading = true;
  String? _error;
  List<BrebReceivedEmail> _emails = const [];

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
    final result = await widget.controller.loadRecentEmails();
    if (!mounted) return;
    setState(() {
      _loading = false;
      result.fold(
        (failure) {
          _emails = const [];
          _error = failure.message;
        },
        (emails) => _emails = emails,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final height = MediaQuery.sizeOf(context).height * 0.7;
    return SizedBox(
      height: height,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: Alignment.centerRight,
            child: Padding(
              padding: const EdgeInsets.only(right: 16),
              child: TextButton.icon(
                key: BrebRecentEmailsSheet.refreshKey,
                onPressed: _loading ? null : _load,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Actualizar'),
              ),
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: ListStateView<BrebReceivedEmail>(
              isLoading: _loading,
              error: _error,
              items: _loading ? const [] : _emails,
              onRetry: _load,
              emptyIcon: Icons.mark_email_unread_rounded,
              emptyMessage:
                  'Todavía no llegó ningún correo a tu dirección Bre-B.',
              builder: (context, emails) => ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: emails.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (_, index) => _EmailCard(
                  email: emails[index],
                  onOpenLink: widget.controller.openEmailLink,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EmailCard extends StatelessWidget {
  final BrebReceivedEmail email;
  final void Function(String url) onOpenLink;

  const _EmailCard({required this.email, required this.onOpenLink});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final small = theme.textTheme.bodySmall;
    final muted = small?.copyWith(color: scheme.onSurfaceVariant);
    final received = email.createdAt;
    final diagnostic = email.diagnostic;
    final body = email.body;
    final links = email.links;
    return Container(
      key: BrebRecentEmailsSheet.emailKey(email.id),
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: AppRadii.chipRadius,
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            brebEmailReasonLabel(email),
            style: small?.copyWith(
                fontWeight: FontWeight.w700, color: scheme.onSurface),
          ),
          if (received != null) ...[
            const SizedBox(height: 2),
            Text('${formatDate(received)} · ${formatTime(received)}',
                style: muted),
          ],
          if (email.isUnverified) ...[
            const SizedBox(height: 6),
            Text(
              'No sonó: este correo llegó sin la firma del banco comprobada.',
              style: small?.copyWith(
                fontWeight: FontWeight.w700,
                color: context.tokens.warning.color,
              ),
            ),
          ],
          if (diagnostic.isNotEmpty) ...[
            const SizedBox(height: 4),
            SelectableText('Dato para soporte: $diagnostic',
                style: muted?.copyWith(height: 1.3)),
          ],
          if (body.isNotEmpty) ...[
            const SizedBox(height: 8),
            SelectableText(
              body.length > BrebRecentEmailsSheet.maxBodyLength
                  ? '${body.substring(0, BrebRecentEmailsSheet.maxBodyLength)}…'
                  : body,
              style: small?.copyWith(height: 1.4),
            ),
          ],
          if (links.isNotEmpty) ...[
            const SizedBox(height: 10),
            for (final url in links)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: () => onOpenLink(url),
                    icon: const Icon(Icons.open_in_new_rounded, size: 16),
                    label: const Text('Abrir enlace de confirmación'),
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }
}
