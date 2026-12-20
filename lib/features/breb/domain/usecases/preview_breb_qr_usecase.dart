import 'package:dartz/dartz.dart';
import 'package:login_signup/core/errors/failures.dart';
import 'package:login_signup/core/usecases/usecase.dart';
import 'package:login_signup/features/breb/domain/repositories/breb_repository.dart';
import 'package:login_signup/features/breb/domain/usecases/breb_rules.dart';

class PreviewBrebQrParams {
  /// Texto del QR que dio el banco (plantilla EMV).
  final String template;
  final double amount;

  const PreviewBrebQrParams({
    required this.template,
    this.amount = BrebRules.qrTestAmount,
  });
}

/// Genera un QR de prueba (no cobra nada) para confirmar que la plantilla
/// pegada es válida ANTES de guardarla. Devuelve el texto del QR. Plantilla
/// inválida: `BrebRejectedFailure` con `BrebErrorReason.invalidQrTemplate` y
/// el texto del servidor explicando qué está mal.
class PreviewBrebQrUseCase extends UseCase<String, PreviewBrebQrParams> {
  final BrebRepository repository;

  PreviewBrebQrUseCase(this.repository);

  @override
  Future<Either<Failure, String>> call(PreviewBrebQrParams params) async {
    final template = params.template.trim();
    final invalid = BrebRules.checkQrTemplate(template) ??
        BrebRules.checkAmount(params.amount);
    if (invalid != null) return Left(invalid);
    return repository.previewQr(template: template, amount: params.amount);
  }
}
