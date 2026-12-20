import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:login_signup/core/di/session_scope.dart';

class _DataController extends GetxController {
  static int created = 0;
  final items = <String>[].obs;
  bool closed = false;
  _DataController() {
    created++;
  }
  @override
  void onClose() {
    closed = true;
    super.onClose();
  }
}

void main() {
  setUp(() {
    Get.testMode = true;
    _DataController.created = 0;
  });
  tearDown(Get.reset);

  test('borra un controller permanente y llama a onClose', () {
    final c = Get.put(_DataController(), permanent: true)..items.add('x');
    deleteSessionController<_DataController>();
    expect(Get.isRegistered<_DataController>(), isFalse);
    expect(c.closed, isTrue);
  });

  test('con fenix conserva la fábrica y crea una instancia vacía', () {
    Get.lazyPut(() => _DataController(), fenix: true);
    Get.find<_DataController>().items.add('de la cuenta anterior');
    deleteSessionController<_DataController>();
    final fresh = Get.find<_DataController>();
    expect(fresh.items, isEmpty);
    expect(_DataController.created, 2);
  });

  test('sin registro no hace nada', () {
    expect(() => deleteSessionController<_DataController>(), returnsNormally);
  });

  test('la lista de SessionScope no incluye los de alcance de app', () {
    // 18 controllers de feature (inventario de la 3.05) menos
    // EditCategoryController, muerto (retirado en la 4.03), más
    // EmployeeStatsController (4.04, retirado en la 13.11: "Mis ganancias"
    // usa CommissionsController), más
    // NewEmployeeController y EditEmployeeController (4.07: el formulario de
    // profesional sale del EmployeesController), más
    // AppointmentActionsController (4.09) y EmailVerificationNoticeController
    // (4.08b: aviso "Verifica tu email" del menú), más
    // BusinessSettingsController (6.04: zona horaria del negocio), más
    // CommissionsController (8.03: liquidación de comisiones), más
    // SyncAttention, RescheduleList, PaymentsReview y Notifications (10.03),
    // menos WhatsappController (CallMeBot retirado, 11.04 FD), más
    // RemindersController y ReminderHistoryController (11.04 FP), más
    // AgendaSummaryController (12.04: cabecera de la agenda), más
    // BrebPaymentController y BrebSettingsController (D.11c: cobro y llaves
    // Bre-B).
    expect(SessionScope.featureControllers, hasLength(31));
  });
}
