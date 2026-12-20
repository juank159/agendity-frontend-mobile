import 'package:dartz/dartz.dart';
import 'package:login_signup/core/errors/failures.dart';
import 'package:login_signup/core/usecases/usecase.dart';
import 'package:login_signup/features/settings/domain/entities/breb_settings.dart';
import 'package:login_signup/features/settings/domain/repositories/settings_repository.dart';

/// Llaves Bre-B del negocio y "que suene todo pago", recién leídas del
/// servidor (con conexión). Para la pantalla de llaves; para saber si el
/// negocio puede cobrar por Bre-B basta `BusinessSettings.breb` de
/// `GetBusinessSettingsUseCase` (también sin conexión).
class GetBrebSettingsUseCase extends UseCase<BrebSettings, NoParams> {
  final SettingsRepository repository;

  GetBrebSettingsUseCase(this.repository);

  @override
  Future<Either<Failure, BrebSettings>> call(NoParams params) =>
      repository.getBrebSettings();
}
