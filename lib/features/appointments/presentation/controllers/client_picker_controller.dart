import 'package:get/get.dart';
import 'package:login_signup/core/errors/failures.dart';
import 'package:login_signup/features/clients/domain/entities/client_entity.dart';
import 'package:login_signup/features/clients/domain/entities/clients_query.dart';
import 'package:login_signup/features/clients/domain/failures/client_failures.dart';
import 'package:login_signup/features/clients/domain/usecases/create_client_usecase.dart';
import 'package:login_signup/features/clients/domain/usecases/get_clients_page_usecase.dart';
import 'package:login_signup/features/clients/presentation/controllers/device_contacts_search.dart';

/// Búsqueda de clientes del selector de la cita: paginada en el servidor y
/// con espera al teclear. Efímero: lo crea y lo borra `ClientSearchSelector`.
///
/// Al escribir busca también en los contactos del teléfono ([contacts]), sin
/// importarlos: elegir uno crea el cliente en ese momento ([addContact]).
class ClientPickerController extends GetxController {
  static const pageSize = 20;
  static const searchDelay = Duration(milliseconds: 400);

  final GetClientsPageUseCase _getPage;
  final CreateClientUseCase? _createClient;
  final DeviceContactsSearch contacts;

  ClientPickerController({
    required GetClientsPageUseCase getClientsPageUseCase,
    CreateClientUseCase? createClientUseCase,
    DeviceContactsSearch? contacts,
  })  : _getPage = getClientsPageUseCase,
        _createClient = createClientUseCase,
        contacts = createClientUseCase == null
            ? DeviceContactsSearch.none()
            : (contacts ?? DeviceContactsSearch.none());

  factory ClientPickerController.fromDependencies() => ClientPickerController(
        getClientsPageUseCase: Get.find(),
        createClientUseCase: Get.isRegistered<CreateClientUseCase>()
            ? Get.find<CreateClientUseCase>()
            : null,
        contacts: DeviceContactsSearch.device(),
      );

  /// Se está creando el cliente de un contacto.
  final isAddingContact = false.obs;

  /// Contactos del teléfono que coinciden con lo escrito y no son clientes.
  List<ClientEntity> get contactMatches =>
      contacts.matches(query.value, clients);

  /// Crea el cliente de [contact] y lo devuelve. Si ese teléfono ya era de
  /// un cliente, devuelve ese cliente. `null` si no se pudo ([onFailure]).
  Future<ClientEntity?> addContact(ClientEntity contact,
      {void Function(Failure failure)? onFailure}) async {
    final create = _createClient;
    if (create == null || isAddingContact.value) return null;
    isAddingContact.value = true;
    try {
      final result = await create(contact);
      final failure = result.fold<Failure?>((f) => f, (_) => null);
      if (failure == null) return result.getOrElse(() => contact);
      if (failure is DuplicateClientFailure) {
        final existing = await _findByPhone(contact.phone);
        if (existing != null) return existing;
      }
      onFailure?.call(failure);
      return null;
    } finally {
      isAddingContact.value = false;
    }
  }

  Future<ClientEntity?> _findByPhone(String phone) async {
    final digits = phone.replaceAll(RegExp(r'\D'), '');
    final local =
        digits.length > 10 ? digits.substring(digits.length - 10) : digits;
    final result =
        await _getPage(ClientsQuery(page: 1, limit: 5, search: local));
    return result.fold((_) => null, (page) {
      for (final client in page.items) {
        if (client.id != null) return client;
      }
      return null;
    });
  }

  final query = ''.obs;
  final clients = <ClientEntity>[].obs;
  final isLoading = false.obs;
  final isLoadingMore = false.obs;
  final hasMore = false.obs;
  final error = Rxn<Failure>();

  int _page = 1;
  int _request = 0;
  Worker? _debounce;

  @override
  void onInit() {
    super.onInit();
    _debounce = debounce<String>(query, (_) => search(), time: searchDelay);
    search();
    contacts.loadIfAllowed();
  }

  /// Primera página con el texto actual.
  Future<void> search() async {
    final request = ++_request;
    isLoading.value = true;
    error.value = null;
    final result = await _getPage(
        ClientsQuery(page: 1, limit: pageSize, search: query.value));
    if (request != _request) return;
    isLoading.value = false;
    result.fold(
      (failure) => error.value = failure,
      (page) {
        _page = 1;
        hasMore.value = page.hasNextPage;
        clients.assignAll(page.items.where((c) => c.id != null));
      },
    );
  }

  /// Siguiente página (al llegar al final de la lista).
  Future<void> loadMore() async {
    if (!hasMore.value || isLoadingMore.value || isLoading.value) return;
    final request = _request;
    isLoadingMore.value = true;
    final result = await _getPage(
        ClientsQuery(page: _page + 1, limit: pageSize, search: query.value));
    isLoadingMore.value = false;
    if (request != _request) return;
    result.fold(
      (_) => hasMore.value = false,
      (page) {
        _page = page.page;
        hasMore.value = page.hasNextPage;
        clients.addAll(page.items.where((c) => c.id != null));
      },
    );
  }

  void clear() => query.value = '';

  @override
  void onClose() {
    _debounce?.dispose();
    super.onClose();
  }
}
