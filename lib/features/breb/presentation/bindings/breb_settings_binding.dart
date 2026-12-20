import 'package:get/get.dart';
import 'package:login_signup/features/breb/presentation/controllers/breb_settings_controller.dart';

/// Solo el controller: los use cases los registran `BrebDependencies` y
/// `SettingsDependencies`.
class BrebSettingsBinding implements Bindings {
  @override
  void dependencies() {
    Get.lazyPut<BrebSettingsController>(
      () => BrebSettingsController(
        getBrebSettingsUseCase: Get.find(),
        updateBrebSettingsUseCase: Get.find(),
        getBrebInboundAddressUseCase: Get.find(),
        previewBrebQrUseCase: Get.find(),
        getRecentBrebEmailsUseCase: Get.find(),
      ),
    );
  }
}
