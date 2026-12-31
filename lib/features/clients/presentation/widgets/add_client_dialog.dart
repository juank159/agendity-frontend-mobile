import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:login_signup/core/config/theme_config.dart';
import 'package:login_signup/shared/widgets/app_sheet.dart';
import '../controllers/clients_controller.dart';
import 'client_import_summary.dart';
import 'contact_file_import.dart';

/// Opciones para agregar clientes (hoja de la guía): crear uno o traerlos de
/// los contactos del teléfono (según lo que permita el dispositivo).
abstract final class AddClientDialog {
  static Future<void> show(BuildContext context) => AppSheet.show<void>(
        context,
        title: 'Agregar clientes',
        icon: Icons.person_add_alt_1_rounded,
        builder: (sheetContext) {
          final controller = Get.find<ClientsController>();
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _AddOption(
                  icon: Icons.person_add_alt_1_rounded,
                  title: 'Nuevo cliente',
                  subtitle: 'Crear un cliente desde cero',
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    controller.openNewClient();
                  },
                ),
                if (controller.contacts.canList) ...[
                  const SizedBox(height: 8),
                  _AddOption(
                    icon: Icons.contacts_rounded,
                    title: 'Importar todos mis contactos',
                    subtitle: 'Opcional: al buscar ya aparecen tus contactos',
                    onTap: () {
                      Navigator.of(sheetContext).pop();
                      importContacts(controller);
                    },
                  ),
                ],
                if (controller.contacts.canPick) ...[
                  const SizedBox(height: 8),
                  _AddOption(
                    icon: Icons.contacts_rounded,
                    title: 'Elegir de mis contactos',
                    subtitle: 'Marca uno o varios y se agregan',
                    onTap: () {
                      Navigator.of(sheetContext).pop();
                      pickContacts(controller);
                    },
                  ),
                ],
                if (controller.canImportFile) ...[
                  const SizedBox(height: 8),
                  _AddOption(
                    icon: Icons.upload_file_rounded,
                    title: 'Importar archivo de contactos',
                    subtitle: 'El .vcf que exporta tu teléfono',
                    onTap: () {
                      Navigator.of(sheetContext).pop();
                      ContactFileImport.start(context, controller);
                    },
                  ),
                ],
              ],
            ),
          );
        },
      );

  /// Web: selector de contactos del sistema; muestra el resumen.
  static Future<void> pickContacts(ClientsController controller) async {
    final result = await controller.pickAndImportContacts();
    if (result != null) await showClientImportSummary(result);
  }

  /// Importa y muestra el resumen.
  static Future<void> importContacts(ClientsController controller) async {
    final result = await controller.importContacts();
    if (result != null) await showClientImportSummary(result);
  }
}

/// Opción de la hoja: ícono en un cuadro tonal, título y explicación.
class _AddOption extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _AddOption({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListTile(
      shape: RoundedRectangleBorder(
        borderRadius: AppRadii.fieldRadius,
        side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.6)),
      ),
      tileColor: scheme.surfaceContainerLow,
      leading: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: scheme.primaryContainer,
          borderRadius: AppRadii.chipRadius,
        ),
        child: Icon(icon, color: scheme.onPrimaryContainer),
      ),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
      subtitle: Text(subtitle),
      trailing: const Icon(Icons.chevron_right_rounded),
      onTap: onTap,
    );
  }
}
