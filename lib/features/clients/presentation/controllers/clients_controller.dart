import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:login_signup/core/routes/routes.dart';
import 'package:login_signup/features/clients/domain/entities/client_entity.dart';
import 'package:login_signup/features/clients/domain/entities/client_import_result.dart';
import 'package:login_signup/features/clients/domain/entities/clients_query.dart';
import 'package:login_signup/features/clients/domain/entities/paginated_list.dart';
import 'package:login_signup/features/clients/domain/failures/client_failures.dart';
import 'package:login_signup/features/clients/domain/usecases/create_client_usecase.dart';
import 'package:login_signup/features/clients/domain/usecases/get_clients_page_usecase.dart';
import 'package:login_signup/features/clients/domain/usecases/import_clients_usecase.dart';
import 'package:login_signup/shared/controllers/sync_controller.dart';
import 'package:login_signup/shared/widgets/app_snackbar.dart';
import 'client_access.dart';
import 'contact_file.dart';
import 'device_contacts_search.dart';

/// Lee los contactos del dispositivo como clientes sin `id`. `null` si el
/// usuario no dio permiso.
typedef DeviceContactsReader = Future<List<ClientEntity>?> Function();

/// Orden de la lista que ofrece la UI.
enum ClientSortOption {
  newest(
      'Más recientes primero', ClientSortField.createdAt, SortDirection.desc),
  oldest('Más antiguos primero', ClientSortField.createdAt, SortDirection.asc),
  nameAsc('Nombre (A-Z)', ClientSortField.name, SortDirection.asc),
  nameDesc('Nombre (Z-A)', ClientSortField.name, SortDirection.desc);

  final String label;
  final ClientSortField field;
  final SortDirection direction;

  const ClientSortOption(this.label, this.field, this.direction);
}

/// Lista paginada de clientes del negocio (Owner y Employee) con búsqueda,
/// filtros e importación de contactos.
class ClientsController extends GetxController {
  static const pageSize = 20;
  static const defaultSort = ClientSortOption.nameAsc;

  final GetClientsPageUseCase _getPage;
  final ImportClientsUseCase _importClients;
  final DeviceContactsReader _readContacts;
  final CreateClientUseCase? _createClient;

  /// Búsqueda en vivo en los contactos del teléfono (sin importarlos).
  final DeviceContactsSearch contacts;

  /// Abre un archivo de contactos; `null` donde no se ofrece.
  final ContactFileReader? _readFile;

  ClientsController({
    required GetClientsPageUseCase getClientsPageUseCase,
    required ImportClientsUseCase importClientsUseCase,
    required DeviceContactsReader readDeviceContacts,
    CreateClientUseCase? createClientUseCase,
    DeviceContactsSearch? contacts,
    ContactFileReader? readContactFile,
  })  : _getPage = getClientsPageUseCase,
        _importClients = importClientsUseCase,
        _readContacts = readDeviceContacts,
        _createClient = createClientUseCase,
        _readFile = readContactFile,
        contacts = createClientUseCase == null
            ? DeviceContactsSearch.none()
            : (contacts ?? DeviceContactsSearch.none());

  /// Se está creando el cliente de un contacto.
  final isAddingContact = false.obs;

  /// Contactos del teléfono que coinciden con la búsqueda y no son clientes.
  /// Solo sin filtros de estado u origen: esos filtros hablan de clientes.
  List<ClientEntity> get contactMatches =>
      statusFilter.value != ClientStatusFilter.all ||
              sourceFilter.value != ClientSourceFilter.all ||
              withoutConsent.value
          ? const []
          : contacts.matches(searchQuery.value, clients);

  /// Crea el cliente de un contacto del teléfono y recarga la lista.
  Future<void> addContact(ClientEntity contact) async {
    final create = _createClient;
    if (create == null || isAddingContact.value) return;
    isAddingContact.value = true;
    try {
      final result = await create(contact);
      await result.fold(
        (failure) async {
          if (failure is DuplicateClientFailure) {
            AppSnackbar.info('Ese teléfono ya es de uno de tus clientes.');
            await loadClients();
          } else {
            await ClientAccess.show(failure);
          }
        },
        (client) async {
          AppSnackbar.success('${client.fullName} ya es tu cliente');
          await loadClients();
        },
      );
    } finally {
      isAddingContact.value = false;
    }
  }

  /// Pide el permiso de contactos para buscarlos al escribir.
  Future<void> allowContacts() async {
    if (!await contacts.requestAndLoad()) {
      AppSnackbar.warning(
          'Permite el acceso a tus contactos en los ajustes del teléfono.',
          title: 'Sin permiso');
    }
  }

  /// Web: el usuario elige contactos en el selector del sistema y se agregan.
  Future<ClientImportResult?> pickAndImportContacts() async {
    if (isImporting.value) return null;
    return importSelected(await contacts.pick(multiple: true));
  }

  bool get canImportFile => _readFile != null;

  /// Web: contactos de un archivo `.vcf`. `null` si se canceló o no se pudo
  /// leer (ya avisado); un archivo sin contactos también avisa.
  Future<List<ClientEntity>?> readContactFile() async {
    final read = _readFile;
    if (read == null) return null;
    try {
      final contacts = await read();
      if (contacts != null && contacts.isEmpty) {
        AppSnackbar.warning(
            'Ese archivo no trae contactos con teléfono. Debe ser el .vcf '
            'que exporta la app Contactos.',
            title: 'Sin contactos');
      }
      return contacts;
    } catch (_) {
      AppSnackbar.error('No se pudo leer el archivo.');
      return null;
    }
  }

  /// Agrega como clientes los contactos elegidos.
  Future<ClientImportResult?> importSelected(
      List<ClientEntity> selected) async {
    if (selected.isEmpty || isImporting.value) return null;
    isImporting.value = true;
    try {
      final result = await _importClients(selected);
      return await result.fold(
        (failure) async {
          await ClientAccess.show(failure);
          return null;
        },
        (summary) async {
          if (summary.imported > 0) await loadClients();
          return summary;
        },
      );
    } finally {
      isImporting.value = false;
    }
  }

  final clients = <ClientEntity>[].obs;
  final isLoading = false.obs;
  final isLoadingMore = false.obs;
  final error = RxnString();

  final totalRecords = 0.obs;
  final hasNextPage = false.obs;
  int _page = 1;
  int _request = 0;

  final searchController = TextEditingController();
  final searchQuery = ''.obs;
  final statusFilter = ClientStatusFilter.all.obs;
  final sourceFilter = ClientSourceFilter.all.obs;

  /// "Sin consentimiento" (11.06): para pedirlo cliente por cliente.
  final withoutConsent = false.obs;
  final sort = defaultSort.obs;

  final isImporting = false.obs;

  final scrollController = ScrollController();

  bool get hasActiveFilters =>
      searchQuery.value.trim().isNotEmpty ||
      statusFilter.value != ClientStatusFilter.all ||
      sourceFilter.value != ClientSourceFilter.all ||
      withoutConsent.value ||
      sort.value != defaultSort;

  @override
  void onInit() {
    super.onInit();
    debounce(searchQuery, (_) => loadClients(),
        time: const Duration(milliseconds: 500));
    scrollController.addListener(_onScroll);
    if (Get.isRegistered<SyncController>()) {
      _syncWorker = Get.find<SyncController>().onDataChanged(refreshLoaded);
    }
    loadClients();
    contacts.loadIfAllowed();
  }

  Worker? _syncWorker;

  /// Deslizar para refrescar (10.03): sincroniza y vuelve a leer.
  Future<void> refreshFromServer() async {
    if (Get.isRegistered<SyncController>()) {
      await Get.find<SyncController>().syncNow();
    }
    await loadClients();
  }

  @override
  void onClose() {
    _syncWorker?.dispose();
    scrollController.removeListener(_onScroll);
    scrollController.dispose();
    searchController.dispose();
    super.onClose();
  }

  void _onScroll() {
    final position = scrollController.position;
    if (position.pixels >= position.maxScrollExtent - 200) loadMoreClients();
  }

  ClientsQuery _query(int page) => ClientsQuery(
        page: page,
        limit: pageSize,
        search: searchQuery.value,
        sortBy: sort.value.field,
        direction: sort.value.direction,
        status: statusFilter.value,
        source: sourceFilter.value,
        withoutConsent: withoutConsent.value,
      );

  /// Primera página con los filtros actuales. Si falla con clientes ya
  /// cargados, se conservan y se avisa.
  Future<void> loadClients() async {
    final request = ++_request;
    isLoading.value = true;
    error.value = null;
    final result = await _getPage(_query(1));
    if (request != _request) return;
    isLoading.value = false;
    result.fold(
      (failure) {
        final message = ClientAccess.messageFor(failure);
        if (clients.isEmpty) {
          error.value = message;
        } else {
          AppSnackbar.error(message);
        }
      },
      (page) {
        _page = 1;
        clients.assignAll(page.items);
        totalRecords.value = page.total;
        hasNextPage.value = page.hasNextPage;
      },
    );
  }

  /// Recarga tras una sincronización (7.05d): vuelve a leer las páginas ya
  /// cargadas con la búsqueda, los filtros y el orden actuales, sin indicador
  /// de carga y sin volver a la página 1 (el scroll no salta). Si falla, se
  /// conserva lo que hay sin avisar: el usuario no pidió nada.
  Future<void> refreshLoaded() async {
    // Una carga desde la página 1 ya en curso lee lo nuevo: se repite para
    // que no se quede con datos de antes de la sincronización.
    if (isLoading.value) return loadClients();
    // Si se estaba pidiendo la página siguiente, también se incluye: esta
    // recarga deja sin efecto esa petición.
    final pages = _page + (isLoadingMore.value ? 1 : 0);
    final request = ++_request;
    final items = <ClientEntity>[];
    PaginatedList<ClientEntity>? last;
    var lastPage = 1;
    for (var page = 1; page <= pages; page++) {
      final result = await _getPage(_query(page));
      if (request != _request || isClosed) return;
      final loaded = result.fold<PaginatedList<ClientEntity>?>((failure) {
        if (clients.isEmpty) error.value = ClientAccess.messageFor(failure);
        return null;
      }, (loaded) => loaded);
      if (loaded == null) return;
      items.addAll(loaded.items);
      last = loaded;
      lastPage = page;
      if (!loaded.hasNextPage) break;
    }
    if (last == null) return;
    _page = lastPage;
    error.value = null;
    clients.assignAll(items);
    totalRecords.value = last.total;
    hasNextPage.value = last.hasNextPage;
  }

  /// Siguiente página (scroll infinito).
  Future<void> loadMoreClients() async {
    if (!hasNextPage.value || isLoadingMore.value || isLoading.value) return;
    final request = _request;
    isLoadingMore.value = true;
    final result = await _getPage(_query(_page + 1));
    isLoadingMore.value = false;
    if (request != _request) return;
    result.fold(
      (failure) => AppSnackbar.error(ClientAccess.messageFor(failure)),
      (page) {
        _page = page.page;
        clients.addAll(page.items);
        totalRecords.value = page.total;
        hasNextPage.value = page.hasNextPage;
      },
    );
  }

  void applyStatusFilter(ClientStatusFilter value) {
    if (statusFilter.value == value) return;
    statusFilter.value = value;
    loadClients();
  }

  void applySourceFilter(ClientSourceFilter value) {
    if (sourceFilter.value == value) return;
    sourceFilter.value = value;
    loadClients();
  }

  void applyWithoutConsent(bool value) {
    if (withoutConsent.value == value) return;
    withoutConsent.value = value;
    loadClients();
  }

  void applySort(ClientSortOption value) {
    if (sort.value == value) return;
    sort.value = value;
    loadClients();
  }

  /// Quita búsqueda y filtros. La búsqueda recarga por su `debounce`; los
  /// filtros, aquí.
  void clearAllFilters() {
    searchController.clear();
    searchQuery.value = '';
    statusFilter.value = ClientStatusFilter.all;
    sourceFilter.value = ClientSourceFilter.all;
    withoutConsent.value = false;
    sort.value = defaultSort;
    loadClients();
  }

  Future<void> openNewClient() => _openForm(GetRoutes.addClient);

  Future<void> openClient(ClientEntity client) =>
      _openForm(GetRoutes.editClient, arguments: {'clientId': client.id});

  Future<void> _openForm(String route, {Object? arguments}) async {
    final changed = await Get.toNamed(route, arguments: arguments);
    if (changed == true && !isClosed) await loadClients();
  }

  /// Lee los contactos del dispositivo y los importa. Devuelve el resumen, o
  /// `null` si no se importó nada (ya avisado).
  Future<ClientImportResult?> importContacts() async {
    if (isImporting.value) return null;
    isImporting.value = true;
    try {
      final List<ClientEntity>? contacts;
      try {
        contacts = await _readContacts();
      } catch (_) {
        AppSnackbar.error('No se pudieron leer los contactos del teléfono.');
        return null;
      }
      if (contacts == null) {
        AppSnackbar.warning(
            'Permite el acceso a tus contactos para importarlos.',
            title: 'Sin permiso');
        return null;
      }
      final result = await _importClients(contacts);
      return await result.fold(
        (failure) async {
          await ClientAccess.show(failure);
          return null;
        },
        (summary) async {
          if (summary.imported > 0) await loadClients();
          return summary;
        },
      );
    } finally {
      isImporting.value = false;
    }
  }
}
