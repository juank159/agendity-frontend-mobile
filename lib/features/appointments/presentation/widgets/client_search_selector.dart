import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:login_signup/core/config/theme_config.dart';
import 'package:login_signup/core/routes/routes.dart';
import 'package:login_signup/core/widgets/list_state_view.dart';
import 'package:login_signup/features/appointments/presentation/controllers/client_picker_controller.dart';
import 'package:login_signup/features/clients/domain/entities/client_entity.dart';
import 'package:login_signup/shared/widgets/app_avatar.dart';
import 'package:login_signup/shared/widgets/app_dialog_title.dart';
import 'package:login_signup/shared/widgets/app_search_field.dart';
import 'package:login_signup/shared/widgets/app_snackbar.dart';

/// Busca y elige el cliente de una cita (paginado en el servidor). Crea su
/// `ClientPickerController` al abrirse y lo borra al cerrarse. Devuelve el
/// cliente elegido o `null`.
class ClientSearchSelector extends StatefulWidget {
  final ClientPickerController Function() createController;

  const ClientSearchSelector({super.key, required this.createController});

  static Future<ClientEntity?> show() => Get.dialog<ClientEntity>(
      const ClientSearchSelector(
          createController: ClientPickerController.fromDependencies));

  @override
  State<ClientSearchSelector> createState() => _ClientSearchSelectorState();
}

class _ClientSearchSelectorState extends State<ClientSearchSelector> {
  late final String _tag = 'client-picker-${identityHashCode(this)}';
  late final ClientPickerController _controller;
  final _search = TextEditingController();

  @override
  void initState() {
    super.initState();
    _controller = Get.put(widget.createController(), tag: _tag);
  }

  @override
  void dispose() {
    _search.dispose();
    Get.delete<ClientPickerController>(tag: _tag);
    super.dispose();
  }

  Future<void> _newClient() async {
    final created = await Get.toNamed(GetRoutes.addClient);
    if (created == true) await _controller.search();
  }

  /// Crea el cliente del contacto elegido y cierra con él.
  Future<void> _chooseContact(ClientEntity contact) async {
    final client = await _controller.addContact(contact,
        onFailure: (failure) => AppSnackbar.error(failure.message));
    if (client != null && mounted) Navigator.of(context).pop(client);
  }

  /// Web: abre el selector de contactos del sistema.
  Future<void> _pickContact() async {
    final picked = await _controller.contacts.pick();
    if (picked.isEmpty) return;
    await _chooseContact(picked.first);
  }

  Future<void> _allowContacts() async {
    if (!await _controller.contacts.requestAndLoad()) {
      AppSnackbar.warning(
          'Permite el acceso a tus contactos en los ajustes del teléfono.',
          title: 'Sin permiso');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 480,
          maxHeight: MediaQuery.of(context).size.height * 0.8,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const AppDialogTitle(
                icon: Icons.face_rounded,
                title: 'Elegir cliente',
                subtitle: 'Busca por nombre o teléfono.',
              ),
              const SizedBox(height: 14),
              AppSearchField(
                controller: _search,
                hint: 'Buscar por nombre o teléfono',
                clearTooltip: 'Limpiar búsqueda',
                onChanged: (value) => _controller.query.value = value,
                onClear: () {
                  _search.clear();
                  _controller.clear();
                },
              ),
              const SizedBox(height: 8),
              Expanded(
                child: Obx(() {
                  final contacts = _controller.contactMatches;
                  final clients = _controller.clients.toList();
                  final searching = _controller.query.value.trim().isNotEmpty;
                  final offerPermission =
                      _controller.contacts.needsPermission.value;
                  final adding = _controller.isAddingContact.value;
                  final rows = <Object>[
                    ...clients,
                    if (contacts.isNotEmpty) ...[
                      const _ContactsHeader(),
                      for (final contact in contacts) _ContactRow(contact),
                    ],
                    if (offerPermission) const _AllowContactsRow(),
                  ];
                  return ListStateView<Object>(
                    isLoading: _controller.isLoading.value,
                    error: _controller.error.value?.message,
                    items: rows,
                    onRetry: _controller.search,
                    emptyIcon: Icons.person_off_rounded,
                    emptyMessage: searching
                        ? 'Ningún cliente coincide'
                        : 'No hay clientes registrados',
                    builder: (context, rows) => _ClientList(
                      rows: rows,
                      clientCount: clients.length,
                      controller: _controller,
                      busy: adding,
                      onContact: _chooseContact,
                      onAllowContacts: _allowContacts,
                    ),
                  );
                }),
              ),
              if (_controller.contacts.canPick)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: _pickContact,
                    icon: const Icon(Icons.contacts_rounded),
                    label: const Text('Elegir de mis contactos'),
                  ),
                ),
              Row(
                children: [
                  TextButton.icon(
                    onPressed: _newClient,
                    icon: const Icon(Icons.person_add_alt_1_rounded),
                    label: const Text('Nuevo cliente'),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Cancelar'),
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

/// Fila de un contacto del teléfono que aún no es cliente.
class _ContactRow {
  final ClientEntity contact;
  const _ContactRow(this.contact);
}

class _ContactsHeader {
  const _ContactsHeader();
}

class _AllowContactsRow {
  const _AllowContactsRow();
}

class _ClientList extends StatelessWidget {
  final List<Object> rows;
  final int clientCount;
  final ClientPickerController controller;
  final bool busy;
  final ValueChanged<ClientEntity> onContact;
  final VoidCallback onAllowContacts;

  const _ClientList({
    required this.rows,
    required this.clientCount,
    required this.controller,
    required this.busy,
    required this.onContact,
    required this.onAllowContacts,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final hasMore = controller.hasMore.value;
    final shape = RoundedRectangleBorder(
      borderRadius: AppRadii.fieldRadius,
      side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.5)),
    );
    return ListView.builder(
      itemCount: rows.length + (hasMore ? 1 : 0),
      itemBuilder: (context, index) {
        // El indicador de "más clientes" va justo después de los clientes.
        if (hasMore && index == clientCount) {
          WidgetsBinding.instance
              .addPostFrameCallback((_) => controller.loadMore());
          return const Padding(
            padding: EdgeInsets.all(16),
            child: Center(child: CircularProgressIndicator()),
          );
        }
        final row = rows[hasMore && index > clientCount ? index - 1 : index];
        if (row is _ContactsHeader) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(4, 12, 4, 4),
            child: Text('En tus contactos',
                style: theme.textTheme.labelLarge
                    ?.copyWith(color: scheme.onSurfaceVariant)),
          );
        }
        if (row is _AllowContactsRow) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: ListTile(
              shape: shape,
              leading: Icon(Icons.contacts_rounded, color: scheme.primary),
              title: const Text('Buscar también en mis contactos',
                  style: TextStyle(fontWeight: FontWeight.w600)),
              subtitle: const Text('Sin importarlos: eliges y se agrega.'),
              onTap: onAllowContacts,
            ),
          );
        }
        if (row is _ContactRow) {
          final contact = row.contact;
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: ListTile(
              shape: shape,
              leading: AppAvatar(name: contact.fullName, radius: 20),
              title: Text(
                  contact.fullName.isEmpty ? contact.phone : contact.fullName,
                  style: const TextStyle(fontWeight: FontWeight.w600)),
              subtitle: Text(contact.phone,
                  style: TextStyle(color: scheme.onSurfaceVariant)),
              trailing: Icon(Icons.person_add_alt_1_rounded,
                  color: scheme.primary, semanticLabel: 'Agregar como cliente'),
              enabled: !busy,
              onTap: () => onContact(contact),
            ),
          );
        }
        final client = row as ClientEntity;
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: ListTile(
            shape: shape,
            tileColor: scheme.surfaceContainerHighest.withValues(alpha: 0.4),
            leading: AppAvatar(
                name: client.fullName, imageUrl: client.image, radius: 20),
            title: Text(client.fullName,
                style: const TextStyle(fontWeight: FontWeight.w600)),
            subtitle: client.phone.isEmpty
                ? null
                : Text(client.phone,
                    style: TextStyle(color: scheme.onSurfaceVariant)),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => Navigator.of(context).pop(client),
          ),
        );
      },
    );
  }
}
