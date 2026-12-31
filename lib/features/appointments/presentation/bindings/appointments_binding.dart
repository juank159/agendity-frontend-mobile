import 'package:get/get.dart';
import 'package:login_signup/core/services/push_notification_service.dart';
import 'package:login_signup/features/breb/domain/usecases/create_breb_charge_usecase.dart';
import 'package:login_signup/features/breb/presentation/controllers/breb_payment_controller.dart';
import 'package:login_signup/shared/controllers/session_controller.dart';
import 'package:login_signup/features/appointments/domain/usecases/get_available_slots_usecase.dart';
import 'package:login_signup/features/appointments/presentation/controllers/agenda_slot_finder.dart';
import 'package:login_signup/features/employees/domain/usecases/get_employees_usecase.dart';
import 'package:login_signup/features/services/domain/usecases/get_services_offered_by_usecase.dart';
import 'package:login_signup/features/settings/domain/usecases/get_business_settings_usecase.dart';
import 'package:login_signup/features/appointments/domain/usecases/mark_reminder_sent_usecase.dart';
import 'package:login_signup/features/appointments/domain/usecases/prepare_reminder_usecase.dart';
import 'package:login_signup/features/appointments/presentation/controllers/agenda_summary_controller.dart';
import 'package:login_signup/features/appointments/presentation/controllers/appointment_actions_controller.dart';
import 'package:login_signup/features/appointments/presentation/controllers/appointments_controller.dart';
import 'package:login_signup/features/appointments/presentation/controllers/sync_attention_controller.dart';
import 'package:login_signup/features/auth/presentation/controllers/email_verification_notice_controller.dart';
import 'package:login_signup/features/payments/domain/usecases/get_payments_in_review_usecase.dart';
import 'package:login_signup/features/payments/presentation/controllers/payment_controller.dart';
import 'package:login_signup/features/statistics/domain/usecases/get_payment_stats_usecase.dart';

/// Agenda (home). Los use cases los registran los `<feature>_dependencies`;
/// aquí solo los controllers de la ruta. El formulario de la cita y el
/// selector de clientes son efímeros: los crea y borra su diálogo.
class AppointmentsBinding implements Bindings {
  @override
  void dependencies() {
    // Horario de la agenda (D-25): apertura (settings) y horarios del
    // equipo (employees) por sus use cases; quién está libre al tocar una
    // hora, con las horas libres de cada profesional.
    Get.lazyPut<AppointmentsController>(
      () => AppointmentsController(
        getAppointmentsUseCase: Get.find(),
        checkSubscriptionLimitsUseCase: Get.find(),
        getBusinessSettingsUseCase:
            Get.isRegistered<GetBusinessSettingsUseCase>()
                ? Get.find<GetBusinessSettingsUseCase>()
                : null,
        getEmployeesUseCase: Get.isRegistered<GetEmployeesUseCase>()
            ? Get.find<GetEmployeesUseCase>()
            : null,
        slotFinder: Get.isRegistered<GetAvailableSlotsUseCase>() &&
                Get.isRegistered<GetServicesOfferedByUseCase>()
            ? AgendaSlotFinder(
                getAvailableSlotsUseCase: Get.find<GetAvailableSlotsUseCase>(),
                getServicesOfferedByUseCase:
                    Get.find<GetServicesOfferedByUseCase>(),
              )
            : null,
      ),
      fenix: true,
    );
    // Cabecera "Hola…" con los números de hoy (12.04): se recalcula cuando
    // cambian las citas (no al moverse por el calendario). "Ingresos hoy" = pagos de hoy (12.05),
    // con el mismo use case que Informes.
    Get.lazyPut<AgendaSummaryController>(
      () => AgendaSummaryController(
        getAppointmentsUseCase: Get.find(),
        getAppointmentBalanceUseCase: Get.find(),
        getPaymentStatsUseCase: Get.isRegistered<GetPaymentStatsUseCase>()
            ? Get.find<GetPaymentStatsUseCase>()
            : null,
        agendaChanges: Get.find<AppointmentsController>().dataRevision,
      ),
      fenix: true,
    );
    Get.lazyPut<AppointmentActionsController>(
      () => AppointmentActionsController(
        cancelAppointmentUseCase: Get.find(),
        completeAppointmentUseCase: Get.find(),
        getAppointmentUseCase: Get.find(),
        getAppointmentBalanceUseCase: Get.find(),
        getPaymentsInReviewUseCase: Get.find<GetPaymentsInReviewUseCase>(),
        // Recordatorio por WhatsApp desde el detalle (12.07).
        // Parámetros opcionales: con `Get.find()` a secas GetX buscaría el
        // tipo anulable ("PrepareReminderUseCase?"), que nadie registra.
        prepareReminderUseCase: Get.isRegistered<PrepareReminderUseCase>()
            ? Get.find<PrepareReminderUseCase>()
            : null,
        markReminderSentUseCase: Get.isRegistered<MarkReminderSentUseCase>()
            ? Get.find<MarkReminderSentUseCase>()
            : null,
      ),
      fenix: true,
    );
    // Diálogo "Registrar pago" (se abre desde el detalle de la cita).
    Get.lazyPut<PaymentController>(
      () => PaymentController(
        createPaymentUseCase: Get.find(),
        getActiveCustomPaymentMethodsUseCase: Get.find(),
        // Bre-B (D.11c): se ofrece solo al Owner con llaves configuradas.
        getBusinessSettingsUseCase:
            Get.isRegistered<GetBusinessSettingsUseCase>()
                ? Get.find<GetBusinessSettingsUseCase>()
                : null,
        session: Get.isRegistered<SessionController>()
            ? Get.find<SessionController>()
            : null,
      ),
      fenix: true,
    );
    // Cobro Bre-B (se abre desde "Registrar pago"). `BrebPaymentDialog.show`
    // lo borra al cerrar: cada cobro empieza con un controller nuevo.
    if (Get.isRegistered<CreateBrebChargeUseCase>()) {
      Get.lazyPut<BrebPaymentController>(
        () => BrebPaymentController(
          createBrebChargeUseCase: Get.find(),
          getBrebChargeStatusUseCase: Get.find(),
          cancelBrebChargeUseCase: Get.find(),
          getUnassignedBrebPaymentsUseCase: Get.find(),
          assignBrebPaymentUseCase: Get.find(),
          paymentAlerts: PushNotificationService.paymentAlerts,
          announcePaymentSeen: PushNotificationService.announceWebPaymentSeen,
        ),
        fenix: true,
      );
    }
    // Citas por mover y pagos por revisar tras sincronizar (10.03).
    Get.lazyPut<SyncAttentionController>(
      () => SyncAttentionController(
        getAppointmentsToRescheduleUseCase: Get.find(),
        getPaymentsInReviewUseCase: Get.find<GetPaymentsInReviewUseCase>(),
        session: Get.find(),
      ),
      fenix: true,
    );
    // Aviso "Verifica tu email" del menú lateral de la home (Owner).
    Get.lazyPut<EmailVerificationNoticeController>(
      () => EmailVerificationNoticeController(
        getCurrentUserUseCase: Get.find(),
        session: Get.find(),
      ),
    );
  }
}
