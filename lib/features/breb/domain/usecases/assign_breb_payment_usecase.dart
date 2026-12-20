import 'package:dartz/dartz.dart';
import 'package:login_signup/core/errors/failures.dart';
import 'package:login_signup/core/usecases/usecase.dart';
import 'package:login_signup/features/breb/domain/repositories/breb_repository.dart';
import 'package:login_signup/features/breb/domain/usecases/breb_rules.dart';

class AssignBrebPaymentParams {
  /// Cobro abierto al que se asigna.
  final String chargeId;

  /// `BrebReceivedPayment.id` del pago recibido.
  final String paymentId;

  const AssignBrebPaymentParams({
    required this.chargeId,
    required this.paymentId,
  });
}

/// Asigna a mano un pago recibido a un cobro. El servidor registra lo que
/// REALMENTE llegó: si es menos que lo pedido queda como abono; si es más,
/// lo pedido. Si otra persona ya lo asignó: `BrebRejectedFailure`.
class AssignBrebPaymentUseCase extends UseCase<Unit, AssignBrebPaymentParams> {
  final BrebRepository repository;

  AssignBrebPaymentUseCase(this.repository);

  @override
  Future<Either<Failure, Unit>> call(AssignBrebPaymentParams params) async {
    final chargeId = params.chargeId.trim();
    final paymentId = params.paymentId.trim();
    final invalid = BrebRules.checkChargeId(chargeId) ??
        BrebRules.checkId(paymentId, 'el pago recibido');
    if (invalid != null) return Left(invalid);
    return repository.assignPayment(chargeId: chargeId, paymentId: paymentId);
  }
}
