import 'package:login_signup/core/utils/date_codec.dart';
import 'package:login_signup/core/utils/json_read.dart';
import 'package:login_signup/features/breb/domain/entities/breb_charge.dart';
import 'package:login_signup/features/breb/domain/entities/breb_inbound_address.dart';
import 'package:login_signup/features/breb/domain/entities/breb_received_email.dart';
import 'package:login_signup/features/breb/domain/entities/breb_received_payment.dart';

/// Lectores de las respuestas de `/payments/breb/*` (camelCase, salvo
/// `recent-emails`, que devuelve las filas tal cual, en snake_case). Solo
/// lectura: los cuerpos de las peticiones los arma el datasource.

/// Un instante del contrato (`expiresAt`) como `DateTime` UTC; `null` si
/// falta o no es una fecha. No pasa por `DateCodec`: no es una hora del
/// negocio, es el instante contra el que corre la cuenta atrás.
DateTime? _instant(Object? value) {
  final text = JsonRead.asOptionalString(value);
  return text == null ? null : DateTime.tryParse(text)?.toUtc();
}

abstract final class BrebChargeModel {
  /// `{chargeId, amount, requestedAmount, llaves:[{id,label,llave,qrPayload}],
  /// expiresAt}`. Sin `chargeId` no es una respuesta válida
  /// (`FormatException` → `ServerFailure`). Si falta `amount` o
  /// `requestedAmount` se usa [requested] (lo que pidió la app).
  static BrebCharge fromJson(Map<String, dynamic>? json,
      {required double requested}) {
    final id = JsonRead.asOptionalString(json?['chargeId']);
    if (id == null) {
      throw const FormatException('Cobro Bre-B sin id');
    }
    return BrebCharge(
      id: id,
      amount: JsonRead.asDouble(json?['amount'], fallback: requested),
      requestedAmount:
          JsonRead.asDouble(json?['requestedAmount'], fallback: requested),
      keys: [
        for (final row in JsonRead.asMapList(json?['llaves']))
          if (JsonRead.asOptionalString(row['llave']) case final llave?)
            BrebChargeKey(
              id: JsonRead.asString(row['id']),
              label: JsonRead.asString(row['label'], fallback: 'Llave'),
              llave: llave,
              qrPayload: JsonRead.asOptionalString(row['qrPayload']),
            ),
      ],
      expiresAt: _instant(json?['expiresAt']),
    );
  }
}

abstract final class BrebChargeStateModel {
  /// `{status, payerName, expiresAt}`.
  static BrebChargeState fromJson(Map<String, dynamic>? json) =>
      BrebChargeState(
        status: BrebChargeStatus.fromApi(json?['status']),
        payerName: JsonRead.asString(json?['payerName']),
        expiresAt: _instant(json?['expiresAt']),
      );
}

abstract final class BrebReceivedPaymentModel {
  /// `{id, amount, payerName, bankLabel, reference, receivedAt}`.
  static BrebReceivedPayment fromJson(Map<String, dynamic> json) =>
      BrebReceivedPayment(
        id: JsonRead.asString(json['id']),
        amount: JsonRead.asDouble(json['amount']),
        payerName: JsonRead.asOptionalString(json['payerName']),
        bankLabel: JsonRead.asOptionalString(json['bankLabel']),
        reference: JsonRead.asOptionalString(json['reference']),
        receivedAt: DateCodec.tryDecode(json['receivedAt']),
      );

  /// Filas sin `id` se descartan (no se podrían asignar).
  static List<BrebReceivedPayment> listFromJson(Object? json) => [
        for (final row in JsonRead.asMapList(json))
          if (JsonRead.asOptionalString(row['id']) != null) fromJson(row),
      ];
}

abstract final class BrebInboundAddressModel {
  /// `{email, slug}`. Sin `email` no es una respuesta válida.
  static BrebInboundAddress fromJson(Map<String, dynamic>? json) {
    final email = JsonRead.asOptionalString(json?['email']);
    if (email == null) {
      throw const FormatException('Dirección Bre-B sin correo');
    }
    return BrebInboundAddress(
        email: email, slug: JsonRead.asString(json?['slug']));
  }
}

abstract final class BrebReceivedEmailModel {
  /// Fila de `breb_unmatched_emails`: `{id, reason, raw_amount,
  /// raw_reference, raw_payer_name, raw_body, bank_label, llave,
  /// resolved_charge_id, resolved_at, created_at}`. `raw_amount` es un
  /// decimal de Postgres (llega como texto) o `null`.
  static BrebReceivedEmail fromJson(Map<String, dynamic> json) {
    final rawReason = JsonRead.asString(json['reason']);
    final amount = json['raw_amount'];
    return BrebReceivedEmail(
      id: JsonRead.asString(json['id']),
      rawReason: rawReason,
      reason: BrebEmailReason.fromApi(rawReason),
      amount: amount == null ? null : JsonRead.asDouble(amount),
      reference: JsonRead.asOptionalString(json['raw_reference']),
      payerName: JsonRead.asOptionalString(json['raw_payer_name']),
      bankLabel: JsonRead.asOptionalString(json['bank_label']),
      llave: JsonRead.asOptionalString(json['llave']),
      // Sin recortar: se muestra tal como llegó.
      rawBody: json['raw_body'] is String ? json['raw_body'] as String : '',
      resolvedChargeId: JsonRead.asOptionalString(json['resolved_charge_id']),
      createdAt: DateCodec.tryDecode(json['created_at']),
    );
  }

  static List<BrebReceivedEmail> listFromJson(Object? json) =>
      [for (final row in JsonRead.asMapList(json)) fromJson(row)];
}
