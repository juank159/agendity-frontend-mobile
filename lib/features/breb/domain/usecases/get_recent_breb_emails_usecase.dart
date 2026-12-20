import 'package:dartz/dartz.dart';
import 'package:login_signup/core/errors/failures.dart';
import 'package:login_signup/core/usecases/usecase.dart';
import 'package:login_signup/features/breb/domain/repositories/breb_repository.dart';
import 'package:login_signup/features/breb/domain/entities/breb_received_email.dart';

/// Los últimos correos recibidos en la dirección Bre-B que no se conciliaron
/// solos (diagnóstico).
class GetRecentBrebEmailsUseCase
    extends UseCase<List<BrebReceivedEmail>, NoParams> {
  final BrebRepository repository;

  GetRecentBrebEmailsUseCase(this.repository);

  @override
  Future<Either<Failure, List<BrebReceivedEmail>>> call(NoParams params) =>
      repository.getRecentEmails();
}
