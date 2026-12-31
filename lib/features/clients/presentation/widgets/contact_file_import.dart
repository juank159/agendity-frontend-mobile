import 'package:flutter/material.dart';
import 'package:login_signup/core/widgets/app_gradient_button.dart';
import 'package:login_signup/features/clients/domain/entities/client_entity.dart';
import 'package:login_signup/shared/widgets/app_search_field.dart';
import 'package:login_signup/shared/widgets/app_sheet.dart';
import '../controllers/clients_controller.dart';
import 'client_import_summary.dart';

/// Importar contactos desde un archivo `.vcf` (web: en iPhone el navegador no
/// deja leer la agenda). Explica cómo sacarlo, lo abre y deja elegir a
/// quiénes agregar.
abstract final class ContactFileImport {
  static Future<void> start(
      BuildContext context, ClientsController controller) async {
    final contacts = await AppSheet.show<List<ClientEntity>>(
      context,
      title: 'Importar contactos',
      icon: Icons.upload_file_rounded,
      subtitle: 'Se hace una vez y quedan como clientes.',
      builder: (_) => _Instructions(controller: controller),
    );
    if (contacts == null || contacts.isEmpty || !context.mounted) return;
    final chosen = await AppSheet.show<List<ClientEntity>>(
      context,
      title: 'Elige tus clientes',
      icon: Icons.contacts_rounded,
      subtitle: contacts.length == 1
          ? '1 contacto en el archivo'
          : '${contacts.length} contactos en el archivo',
      builder: (_) => ContactFileSelection(contacts: contacts),
    );
    if (chosen == null || chosen.isEmpty) return;
    final result = await controller.importSelected(chosen);
    if (result != null) await showClientImportSummary(result);
  }
}

class _Instructions extends StatelessWidget {
  final ClientsController controller;

  const _Instructions({required this.controller});

  Future<void> _open(BuildContext context) async {
    // Sin esperas antes: iPhone solo abre el selector dentro del toque.
    final contacts = await controller.readContactFile();
    if (contacts == null || contacts.isEmpty || !context.mounted) return;
    Navigator.of(context).pop(contacts);
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _Steps(title: 'En iPhone', steps: [
            'Abre la app Contactos y toca "Listas".',
            'Deja presionada la lista "Todos los contactos" y toca '
                '"Exportar".',
            'Guarda el archivo en "Archivos".',
          ]),
          const SizedBox(height: 12),
          const _Steps(title: 'En Android o computador', steps: [
            'En la app Contactos o en contacts.google.com elige "Exportar" '
                'en formato vCard (.vcf).',
          ]),
          const SizedBox(height: 20),
          AppGradientButton(
            label: 'Elegir archivo',
            icon: Icons.folder_open_rounded,
            expand: true,
            onPressed: () => _open(context),
          ),
        ],
      ),
    );
  }
}

class _Steps extends StatelessWidget {
  final String title;
  final List<String> steps;

  const _Steps({required this.title, required this.steps});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title,
            style: theme.textTheme.titleSmall
                ?.copyWith(fontWeight: FontWeight.w700)),
        for (var i = 0; i < steps.length; i++)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              steps.length == 1 ? steps[i] : '${i + 1}. ${steps[i]}',
              style: theme.textTheme.bodyMedium
                  ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
          ),
      ],
    );
  }
}

/// Contactos del archivo con casilla y buscador. Se cierra con los elegidos.
class ContactFileSelection extends StatefulWidget {
  final List<ClientEntity> contacts;

  const ContactFileSelection({super.key, required this.contacts});

  @override
  State<ContactFileSelection> createState() => _ContactFileSelectionState();
}

class _ContactFileSelectionState extends State<ContactFileSelection> {
  final _search = TextEditingController();
  final _selected = <ClientEntity>{};
  late List<ClientEntity> _visible = widget.contacts;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _filter(String query) => setState(() {
        final text = _fold(query);
        final digits = query.replaceAll(RegExp(r'\D'), '');
        _visible = text.isEmpty
            ? widget.contacts
            : [
                for (final contact in widget.contacts)
                  if (_fold(contact.fullName).contains(text) ||
                      (digits.length >= 3 &&
                          contact.phone
                              .replaceAll(RegExp(r'\D'), '')
                              .contains(digits)))
                    contact,
              ];
      });

  static const _accents = {
    'á': 'a', 'é': 'e', 'í': 'i', 'ó': 'o', 'ú': 'u', 'ü': 'u', 'ñ': 'n',
  };

  static String _fold(String text) => text
      .trim()
      .toLowerCase()
      .split('')
      .map((char) => _accents[char] ?? char)
      .join();

  void _toggle(ClientEntity contact, bool selected) => setState(() =>
      selected ? _selected.add(contact) : _selected.remove(contact));

  void _toggleVisible(bool selected) => setState(() =>
      selected ? _selected.addAll(_visible) : _selected.removeAll(_visible));

  @override
  Widget build(BuildContext context) {
    final count = _selected.length;
    final allVisible =
        _visible.isNotEmpty && _visible.every(_selected.contains);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: AppSearchField(
            controller: _search,
            hint: 'Buscar por nombre o teléfono',
            onChanged: _filter,
          ),
        ),
        CheckboxListTile(
          key: const Key('contact-file-all'),
          contentPadding: const EdgeInsets.symmetric(horizontal: 24),
          controlAffinity: ListTileControlAffinity.leading,
          title: Text(_search.text.trim().isEmpty
              ? 'Seleccionar todos'
              : 'Seleccionar los que coinciden'),
          value: allVisible,
          onChanged: _visible.isEmpty
              ? null
              : (value) => _toggleVisible(value ?? false),
        ),
        const Divider(height: 1),
        Flexible(
          child: _visible.isEmpty
              ? const Padding(
                  padding: EdgeInsets.all(24),
                  child: Text('Ningún contacto coincide'),
                )
              : ListView.builder(
                  shrinkWrap: widget.contacts.length <= 20,
                  itemCount: _visible.length,
                  itemBuilder: (context, index) {
                    final contact = _visible[index];
                    return CheckboxListTile(
                      contentPadding:
                          const EdgeInsets.symmetric(horizontal: 24),
                      controlAffinity: ListTileControlAffinity.leading,
                      title: Text(contact.fullName,
                          maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: Text(contact.phone),
                      value: _selected.contains(contact),
                      onChanged: (value) => _toggle(contact, value ?? false),
                    );
                  },
                ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 16),
          child: AppGradientButton(
            label: count == 0
                ? 'Agregar clientes'
                : count == 1
                    ? 'Agregar 1 cliente'
                    : 'Agregar $count clientes',
            icon: Icons.person_add_alt_1_rounded,
            expand: true,
            onPressed: count == 0
                ? null
                : () => Navigator.of(context).pop([
                      for (final contact in widget.contacts)
                        if (_selected.contains(contact)) contact,
                    ]),
          ),
        ),
      ],
    );
  }
}
