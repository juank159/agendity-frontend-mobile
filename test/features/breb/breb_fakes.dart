import 'package:dartz/dartz.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:login_signup/core/errors/failures.dart';
import 'package:login_signup/features/breb/domain/entities/breb_charge.dart';
import 'package:login_signup/features/breb/domain/entities/breb_inbound_address.dart';
import 'package:login_signup/features/breb/domain/entities/breb_received_email.dart';
import 'package:login_signup/features/breb/domain/entities/breb_received_payment.dart';
import 'package:login_signup/features/breb/domain/repositories/breb_repository.dart';

/// Repositorio falso de Bre-B para las pruebas de presentation: controllers,
/// use cases y widgets son los reales.
class FakeBrebRepository implements BrebRepository {
  /// Respuestas de `createCharge`, en orden; la última se repite.
  List<Either<Failure, BrebCharge>> charges = [];
  final created = <({String appointmentId, double amount})>[];

  /// Respuestas de `getChargeStatus`, en orden; la última se repite. Vacía =
  /// sigue pendiente.
  List<Either<Failure, BrebChargeState>> statuses = [];
  final statusChecks = <String>[];
  final cancelled = <String>[];

  Either<Failure, List<BrebReceivedPayment>> unassigned = const Right([]);
  int unassignedLoads = 0;
  Either<Failure, Unit> assignResult = const Right(unit);
  final assigned = <({String chargeId, String paymentId})>[];

  Either<Failure, String> preview = const Right('000201-QR-DE-PRUEBA-1000');
  final previews = <({String template, double amount})>[];
  Either<Failure, BrebInboundAddress> address = const Right(BrebInboundAddress(
      email: 'pagos-ag0123456789ab@pagos.agendity.co',
      slug: 'ag0123456789ab'));
  Either<Failure, List<BrebReceivedEmail>> emails = const Right([]);
  int emailLoads = 0;

  static T _next<T>(List<T> queue) =>
      queue.length > 1 ? queue.removeAt(0) : queue.first;

  @override
  Future<Either<Failure, BrebCharge>> createCharge({
    required String appointmentId,
    required double amount,
  }) async {
    created.add((appointmentId: appointmentId, amount: amount));
    return _next(charges);
  }

  @override
  Future<Either<Failure, BrebChargeState>> getChargeStatus(
      String chargeId) async {
    statusChecks.add(chargeId);
    if (statuses.isEmpty) {
      return const Right(BrebChargeState(status: BrebChargeStatus.pending));
    }
    return _next(statuses);
  }

  @override
  Future<Either<Failure, Unit>> cancelCharge(String chargeId) async {
    cancelled.add(chargeId);
    return const Right(unit);
  }

  @override
  Future<Either<Failure, List<BrebReceivedPayment>>>
      getUnassignedPayments() async {
    unassignedLoads++;
    return unassigned;
  }

  @override
  Future<Either<Failure, Unit>> assignPayment({
    required String chargeId,
    required String paymentId,
  }) async {
    assigned.add((chargeId: chargeId, paymentId: paymentId));
    return assignResult;
  }

  @override
  Future<Either<Failure, String>> previewQr({
    required String template,
    required double amount,
  }) async {
    previews.add((template: template, amount: amount));
    return preview;
  }

  @override
  Future<Either<Failure, BrebInboundAddress>> getInboundAddress() async =>
      address;

  @override
  Future<Either<Failure, List<BrebReceivedEmail>>> getRecentEmails() async {
    emailLoads++;
    return emails;
  }
}

/// Lo último que la app copió al portapapeles (y silencia la vibración).
class ClipboardSpy {
  String? text;

  /// `true` = el navegador no deja copiar.
  bool denied = false;

  void install() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        if (denied) throw PlatformException(code: 'copy_fail');
        text = (call.arguments as Map)['text'] as String?;
      }
      return null;
    });
  }

  void remove() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  }
}
