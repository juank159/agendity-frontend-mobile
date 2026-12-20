import 'package:dartz/dartz.dart';
import 'package:login_signup/core/errors/failures.dart';
import 'package:login_signup/core/usecases/usecase.dart';
import 'package:login_signup/features/breb/domain/repositories/breb_repository.dart';
import 'package:login_signup/features/breb/domain/usecases/breb_rules.dart';

/// Cancela un cobro abierto (por su id): el cliente no pagó o cambió de
/// método. Si falla, el cobro igual vence solo.
class CancelBrebChargeUseCase extends UseCase<Unit, String> {
  final BrebRepository repository;

  CancelBrebChargeUseCase(this.repository);

  @override
  Future<Either<Failure, Unit>> call(String params) async {
    final chargeId = params.trim();
    final invalid = BrebRules.checkChargeId(chargeId);
    if (invalid != null) return Left(invalid);
    return repository.cancelCharge(chargeId);
  }
}
