import 'package:dartz/dartz.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:login_signup/core/errors/failures.dart';
import 'package:login_signup/core/usecases/usecase.dart';
import 'package:login_signup/features/breb/domain/entities/breb_received_email.dart';
import 'package:login_signup/features/breb/domain/usecases/breb_rules.dart';
import 'package:login_signup/features/breb/domain/usecases/get_breb_inbound_address_usecase.dart';
import 'package:login_signup/features/breb/domain/usecases/get_recent_breb_emails_usecase.dart';
import 'package:login_signup/features/breb/domain/usecases/preview_breb_qr_usecase.dart';
import 'package:login_signup/features/settings/domain/entities/breb_settings.dart';
import 'package:login_signup/features/settings/domain/usecases/breb_settings_rules.dart';
import 'package:login_signup/features/settings/domain/usecases/get_breb_settings_usecase.dart';
import 'package:login_signup/features/settings/domain/usecases/update_breb_settings_usecase.dart';
import 'package:login_signup/shared/utils/external_link.dart';
import 'package:login_signup/shared/widgets/app_snackbar.dart';

enum BrebSettingsStatus { loading, ready, error }

/// Una llave Bre-B en edición. Cada una tiene un `id` estable (se genera al
/// agregarla) para poder editarla o quitarla sin depender de su posición.
class BrebLlaveEntry {
  final String id;
  final TextEditingController labelController;
  final TextEditingController llaveController;

  /// Texto del QR (formato EMV) tal cual lo da el banco; opcional. Con él,
  /// quien cobra puede mostrar un QR con el monto exacto además de la llave.
  final TextEditingController qrTemplateController;

  BrebLlaveEntry({
    required this.id,
    String label = '',
    String llave = '',
    String qrTemplate = '',
  })  : labelController = TextEditingController(text: label),
        llaveController = TextEditingController(text: llave),
        qrTemplateController = TextEditingController(text: qrTemplate);

  BrebLlave toLlave() => BrebLlave(
        id: id,
        label: labelController.text,
        llave: llaveController.text,
        qrTemplate: qrTemplateController.text,
      );

  void dispose() {
    labelController.dispose();
    llaveController.dispose();
    qrTemplateController.dispose();
  }
}

/// Pantalla "Bre-B" (`/breb-settings`, solo Owner), réplica de la de Menú
/// Plat: la dirección de correo del negocio para los avisos del banco, sus
/// llaves (se muestran TODAS al cobrar) y "que suene todo pago". Solo en
/// `BrebSettingsBinding`.
class BrebSettingsController extends GetxController {
  final GetBrebSettingsUseCase _getSettings;
  final UpdateBrebSettingsUseCase _updateSettings;
  final GetBrebInboundAddressUseCase _getInboundAddress;
  final PreviewBrebQrUseCase _previewQr;
  final GetRecentBrebEmailsUseCase _getRecentEmails;
  final ExternalLinkOpener _openLink;

  BrebSettingsController({
    required GetBrebSettingsUseCase getBrebSettingsUseCase,
    required UpdateBrebSettingsUseCase updateBrebSettingsUseCase,
    required GetBrebInboundAddressUseCase getBrebInboundAddressUseCase,
    required PreviewBrebQrUseCase previewBrebQrUseCase,
    required GetRecentBrebEmailsUseCase getRecentBrebEmailsUseCase,
    ExternalLinkOpener openLink = openExternalLink,
  })  : _getSettings = getBrebSettingsUseCase,
        _updateSettings = updateBrebSettingsUseCase,
        _getInboundAddress = getBrebInboundAddressUseCase,
        _previewQr = previewBrebQrUseCase,
        _getRecentEmails = getRecentBrebEmailsUseCase,
        _openLink = openLink;

  final status = BrebSettingsStatus.loading.obs;
  final loadError = RxnString();

  /// `true` si reintentar no sirve (el Employee no puede ver esta pantalla).
  final loadErrorIsFinal = false.obs;

  /// Dirección exclusiva del negocio a la que se reenvían los avisos.
  final inboundEmail = ''.obs;
  final llaves = <BrebLlaveEntry>[].obs;

  /// "Que suene todo pago": avisar cada pago Bre-B que llegue, tenga o no un
  /// cobro abierto en la app.
  final notifyAllPayments = false.obs;
  final isSaving = false.obs;

  /// Llave cuyo QR se está probando (su botón muestra la espera).
  final testingQrOf = RxnString();

  /// El servidor no admite más llaves que estas.
  bool get canAddLlave => llaves.length < BrebSettingsRules.maxLlaves;

  @override
  void onInit() {
    super.onInit();
    load();
  }

  @override
  void onClose() {
    _disposeEntries();
    super.onClose();
  }

  void _disposeEntries() {
    for (final entry in llaves) {
      entry.dispose();
    }
  }

  Future<void> load() async {
    status.value = BrebSettingsStatus.loading;
    loadError.value = null;
    loadErrorIsFinal.value = false;

    final settings = _getSettings(NoParams());
    final address = _getInboundAddress(NoParams());
    final settingsResult = await settings;
    final addressResult = await address;
    if (isClosed) return;

    final failure = settingsResult.fold<Failure?>((f) => f, (_) => null) ??
        addressResult.fold<Failure?>((f) => f, (_) => null);
    if (failure != null) {
      loadError.value = failure.message;
      loadErrorIsFinal.value = failure is ForbiddenFailure;
      status.value = BrebSettingsStatus.error;
      return;
    }

    settingsResult.fold((_) {}, (breb) {
      notifyAllPayments.value = breb.notifyAllPayments;
      _disposeEntries();
      llaves.assignAll([
        for (final llave in breb.llaves)
          BrebLlaveEntry(
            id: llave.id.isEmpty ? BrebSettingsRules.newId() : llave.id,
            label: llave.label,
            llave: llave.llave,
            qrTemplate: llave.qrTemplate,
          ),
      ]);
    });
    addressResult.fold((_) {}, (value) => inboundEmail.value = value.email);
    status.value = BrebSettingsStatus.ready;
  }

  void addLlave() {
    if (!canAddLlave) return;
    llaves.add(BrebLlaveEntry(id: BrebSettingsRules.newId()));
  }

  void removeLlave(BrebLlaveEntry entry) {
    if (!llaves.remove(entry)) return;
    // El campo sigue montado hasta el siguiente cuadro.
    WidgetsBinding.instance.addPostFrameCallback((_) => entry.dispose());
  }

  void setNotifyAllPayments(bool value) => notifyAllPayments.value = value;

  /// Genera un QR de prueba (monto fijo, no cobra nada) para confirmar que
  /// la plantilla pegada es válida ANTES de guardarla: así una plantilla mal
  /// copiada se detecta aquí y no con un cliente esperando. Devuelve el
  /// texto del QR, o `null` si no hay plantilla o no es válida (ya avisó).
  Future<String?> testQr(BrebLlaveEntry entry) async {
    final template = entry.qrTemplateController.text.trim();
    if (template.isEmpty) {
      AppSnackbar.info('Pega primero el texto del QR.', title: 'Sin plantilla');
      return null;
    }
    if (testingQrOf.value != null) return null;
    testingQrOf.value = entry.id;
    final result = await _previewQr(PreviewBrebQrParams(template: template));
    if (isClosed) return null;
    testingQrOf.value = null;
    return result.fold(
      (failure) {
        AppSnackbar.info(failure.message, title: 'Plantilla inválida');
        return null;
      },
      (payload) => payload,
    );
  }

  /// Monto del QR de prueba, para el texto de su vista previa.
  double get qrTestAmount => BrebRules.qrTestAmount;

  Future<void> save() async {
    if (isSaving.value) return;
    isSaving.value = true;
    final result = await _updateSettings(BrebSettings(
      llaves: [for (final entry in llaves) entry.toLlave()],
      notifyAllPayments: notifyAllPayments.value,
    ));
    if (isClosed) return;
    isSaving.value = false;
    result.fold(
      (failure) =>
          AppSnackbar.error(failure.message, title: 'Error al guardar'),
      (_) => AppSnackbar.success(
        'Tu configuración de Bre-B quedó actualizada.',
        title: 'Guardado',
      ),
    );
  }

  Future<void> copyEmail() async {
    final email = inboundEmail.value;
    if (email.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: email));
    AppSnackbar.info('Dirección copiada al portapapeles', title: 'Copiado');
  }

  /// Los últimos correos que llegaron a la dirección del negocio y no se
  /// conciliaron solos (confirmaciones de reenvío de Gmail u Outlook y
  /// avisos que no encontraron su cobro).
  Future<Either<Failure, List<BrebReceivedEmail>>> loadRecentEmails() =>
      _getRecentEmails(NoParams());

  /// Abre un enlace de un correo (p. ej. el de confirmar el reenvío).
  Future<void> openEmailLink(String url) async {
    final uri = Uri.tryParse(url);
    final opened = uri != null && await _openLink(uri);
    if (!opened) {
      AppSnackbar.error('Copia el link manualmente.', title: 'No se pudo abrir');
    }
  }
}
