import 'package:dio/dio.dart';
import 'package:get/get.dart';
import 'package:login_signup/core/network/api_client.dart';
import 'package:login_signup/core/sync/sync_engine.dart';
import 'package:login_signup/features/breb/data/datasources/breb_remote_datasource.dart';
import 'package:login_signup/features/breb/data/repositories/breb_repository_impl.dart';
import 'package:login_signup/features/breb/domain/repositories/breb_repository.dart';
import 'package:login_signup/features/breb/domain/usecases/assign_breb_payment_usecase.dart';
import 'package:login_signup/features/breb/domain/usecases/cancel_breb_charge_usecase.dart';
import 'package:login_signup/features/breb/domain/usecases/create_breb_charge_usecase.dart';
import 'package:login_signup/features/breb/domain/usecases/get_breb_charge_status_usecase.dart';
import 'package:login_signup/features/breb/domain/usecases/get_breb_inbound_address_usecase.dart';
import 'package:login_signup/features/breb/domain/usecases/get_recent_breb_emails_usecase.dart';
import 'package:login_signup/features/breb/domain/usecases/get_unassigned_breb_payments_usecase.dart';
import 'package:login_signup/features/breb/domain/usecases/preview_breb_qr_usecase.dart';

/// Datasource, repositorio y use cases de los cobros Bre-B de citas
/// (ARQUITECTURA §4, D.11c; con conexión y solo Owner). Los bindings (FP)
/// registran solo controllers. Las llaves del negocio son de `settings`
/// (`GetBrebSettingsUseCase`, `UpdateBrebSettingsUseCase`).
abstract final class BrebDependencies {
  static void init() {
    Get.lazyPut<BrebRemoteDataSource>(
      () => BrebRemoteDataSourceImpl(Get.find<Dio>(tag: apiClientTag)),
      fenix: true,
    );
    Get.lazyPut<BrebRepository>(
      () => BrebRepositoryImpl(
        Get.find<BrebRemoteDataSource>(),
        // Cobro pagado: la cita y su pago bajan ya con la sincronización.
        onPaid: () => Get.find<SyncEngine>().requestSync(immediate: true),
      ),
      fenix: true,
    );
    BrebRepository repository() => Get.find<BrebRepository>();
    Get.lazyPut(() => CreateBrebChargeUseCase(repository()), fenix: true);
    Get.lazyPut(() => GetBrebChargeStatusUseCase(repository()), fenix: true);
    Get.lazyPut(() => CancelBrebChargeUseCase(repository()), fenix: true);
    Get.lazyPut(() => GetUnassignedBrebPaymentsUseCase(repository()),
        fenix: true);
    Get.lazyPut(() => AssignBrebPaymentUseCase(repository()), fenix: true);
    Get.lazyPut(() => PreviewBrebQrUseCase(repository()), fenix: true);
    Get.lazyPut(() => GetBrebInboundAddressUseCase(repository()),
        fenix: true);
    Get.lazyPut(() => GetRecentBrebEmailsUseCase(repository()), fenix: true);
  }
}
