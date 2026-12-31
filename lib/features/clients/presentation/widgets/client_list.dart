import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:login_signup/core/config/theme_config.dart';
import 'package:login_signup/core/widgets/app_fade_in.dart';
import 'package:login_signup/core/widgets/list_state_view.dart';
import 'package:login_signup/features/clients/domain/entities/client_entity.dart';
import '../controllers/clients_controller.dart';
import 'client_card.dart';

/// Lista paginada (scroll infinito) con sus estados de carga, error y vacío.
class ClientList extends GetView<ClientsController> {
  const ClientList({super.key});

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final filtered = controller.hasActiveFilters;
      final clients = controller.clients.toList();
      final contacts = controller.contactMatches;
      final offerPermission = controller.contacts.needsPermission.value &&
          controller.searchQuery.value.trim().isNotEmpty;
      final adding = controller.isAddingContact.value;
      // Filas: clientes, pie, y debajo los contactos del teléfono.
      final rows = <Object>[
        ...clients,
        if (clients.isNotEmpty) const _FooterRow(),
        if (contacts.isNotEmpty) ...[
          const _ContactsHeaderRow(),
          ...contacts.map(_ContactRow.new),
        ],
        if (offerPermission) const _AllowContactsRow(),
      ];
      return ListStateView<Object>(
        isLoading: controller.isLoading.value,
        error: controller.error.value,
        items: rows,
        onRetry: controller.loadClients,
        loadingMessage: 'Cargando clientes…',
        emptyIcon: filtered ? Icons.search_off_rounded : Icons.groups_rounded,
        emptyMessage:
            filtered ? 'Ningún cliente coincide' : 'Aún no tienes clientes',
        emptySubMessage: filtered
            ? 'Prueba con otra búsqueda o quita los filtros.'
            : controller.contacts.canList
                ? 'Crea uno, o búscalo por nombre: aparecen tus contactos.'
                : controller.canImportFile
                    ? 'Crea el primero, o toca "Cliente" para importar tus contactos.'
                    : 'Crea el primero.',
        emptyActionLabel: filtered ? 'Quitar filtros' : 'Nuevo cliente',
        emptyActionIcon: filtered
            ? Icons.filter_alt_off_rounded
            : Icons.person_add_alt_1_rounded,
        onEmptyAction:
            filtered ? controller.clearAllFilters : controller.openNewClient,
        builder: (context, rows) => RefreshIndicator(
          onRefresh: controller.refreshFromServer,
          child: ListView.builder(
            controller: controller.scrollController,
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 104),
            itemCount: rows.length,
            itemBuilder: (context, index) {
              final row = rows[index];
              if (row is _FooterRow) return const _ListFooter();
              if (row is _ContactsHeaderRow) return const _ContactsHeader();
              if (row is _AllowContactsRow) {
                return _ContactTile(
                  icon: Icons.contacts_rounded,
                  title: 'Buscar también en mis contactos',
                  subtitle: 'Sin importarlos: eliges y se agrega.',
                  onTap: controller.allowContacts,
                );
              }
              if (row is _ContactRow) {
                final contact = row.contact;
                return _ContactTile(
                  icon: Icons.person_add_alt_1_rounded,
                  title: contact.fullName.isEmpty
                      ? contact.phone
                      : contact.fullName,
                  subtitle: contact.phone,
                  onTap: adding ? null : () => controller.addContact(contact),
                );
              }
              final client = row as ClientEntity;
              return AppFadeIn(
                index: index,
                child: ClientCard(
                  client: client,
                  onTap: () => controller.openClient(client),
                ),
              );
            },
          ),
        ),
      );
    });
  }
}

class _FooterRow {
  const _FooterRow();
}

class _ContactsHeaderRow {
  const _ContactsHeaderRow();
}

class _AllowContactsRow {
  const _AllowContactsRow();
}

/// Contacto del teléfono que aún no es cliente.
class _ContactRow {
  final ClientEntity contact;
  const _ContactRow(this.contact);
}

class _ContactsHeader extends StatelessWidget {
  const _ContactsHeader();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 8, 4, 6),
      child: Text('En tus contactos (toca para agregar)',
          style: theme.textTheme.labelLarge
              ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
    );
  }
}

class _ContactTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;

  const _ContactTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: ListTile(
        shape: RoundedRectangleBorder(
          borderRadius: AppRadii.fieldRadius,
          side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.6)),
        ),
        leading: Icon(icon, color: scheme.primary),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text(subtitle),
        enabled: onTap != null,
        onTap: onTap,
      ),
    );
  }
}

class _ListFooter extends GetView<ClientsController> {
  const _ListFooter();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Obx(() {
      if (controller.isLoadingMore.value) {
        return const Padding(
          padding: EdgeInsets.all(16),
          child: Center(
            child: SizedBox.square(
              dimension: 24,
              child: CircularProgressIndicator(
                  strokeWidth: 2.4, semanticsLabel: 'Cargando más clientes'),
            ),
          ),
        );
      }
      if (controller.hasNextPage.value) return const SizedBox(height: 48);
      final total = controller.totalRecords.value;
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Text(
          total == 1 ? '1 cliente' : '$total clientes',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodySmall
              ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
      );
    });
  }
}
