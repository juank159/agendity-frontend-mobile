import 'package:login_signup/core/utils/deep_equality.dart';

/// Una llave Bre-B del negocio tal como se le muestra al cliente en un
/// cobro. El negocio puede tener varias (una por banco) y se muestran TODAS
/// para que transfiera a la que tenga a mano.
class BrebChargeKey {
  final String id;
  final String label;
  final String llave;

  /// QR ya armado con el monto de ESTE cobro; `null` si la llave no tiene
  /// plantilla de QR configurada o si la plantilla está rota (queda la llave
  /// en texto como respaldo).
  final String? qrPayload;

  const BrebChargeKey({
    required this.id,
    required this.label,
    required this.llave,
    this.qrPayload,
  });

  bool get hasQr => qrPayload != null && qrPayload!.isNotEmpty;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is BrebChargeKey &&
          other.id == id &&
          other.label == label &&
          other.llave == llave &&
          other.qrPayload == qrPayload;

  @override
  int get hashCode => Object.hash(id, label, llave, qrPayload);

  @override
  String toString() => 'BrebChargeKey($id, $label, $llave)';
}

/// Un cobro Bre-B abierto para una cita (`POST /payments/breb/charge`): queda
/// esperando el correo del banco hasta [expiresAt].
class BrebCharge {
  final String id;

  /// Monto EXACTO que debe transferir el cliente. Puede ser hasta $9 menor
  /// que lo pedido: el servidor lo ajusta hacia abajo para que no haya dos
  /// cobros pendientes del mismo valor y cada correo del banco se asigne sin
  /// confusión a su cita (el negocio absorbe la diferencia).
  final double amount;

  /// Lo que se pidió cobrar.
  final double requestedAmount;

  /// Todas las llaves del negocio: se muestran juntas al cliente.
  final List<BrebChargeKey> keys;

  /// Instante (UTC) en que el cobro vence, o `null` si el servidor no lo dio.
  /// Es un instante, no una hora del negocio: la cuenta atrás se compara con
  /// el reloj del equipo ([secondsLeft]).
  final DateTime? expiresAt;

  const BrebCharge({
    required this.id,
    required this.amount,
    required this.requestedAmount,
    this.keys = const [],
    this.expiresAt,
  });

  /// Diferencia absorbida por el negocio (0 si no hubo ajuste).
  double get adjustment {
    final difference = requestedAmount - amount;
    return difference > 0.009 ? difference : 0;
  }

  /// Segundos que faltan para que venza a la hora [now] del equipo
  /// (`DateTime.now()`); 0 si ya venció o no tiene vencimiento.
  int secondsLeft(DateTime now) {
    final expires = expiresAt;
    if (expires == null) return 0;
    final remaining = expires.difference(now).inSeconds;
    return remaining < 0 ? 0 : remaining;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is BrebCharge &&
          other.id == id &&
          other.amount == amount &&
          other.requestedAmount == requestedAmount &&
          other.expiresAt == expiresAt &&
          DeepEquality.lists(other.keys, keys);

  @override
  int get hashCode =>
      Object.hash(id, amount, requestedAmount, expiresAt, Object.hashAll(keys));

  @override
  String toString() =>
      'BrebCharge($id, amount: $amount, requested: $requestedAmount, '
      'keys: ${keys.length}, expiresAt: $expiresAt)';
}

/// Estado de un cobro Bre-B (`GET /payments/breb/status/:chargeId`).
enum BrebChargeStatus {
  /// Esperando el correo del banco.
  pending('pending'),

  /// El banco confirmó: el pago quedó registrado en la cita.
  matched('matched'),

  /// Venció sin que llegara el pago.
  expired('expired'),

  /// Lo canceló quien cobraba.
  cancelled('cancelled');

  final String apiValue;
  const BrebChargeStatus(this.apiValue);

  /// Un valor desconocido o ausente cuenta como [pending] (seguir esperando),
  /// igual que en Menú Plat.
  static BrebChargeStatus fromApi(Object? value) {
    final text = value?.toString().trim().toLowerCase();
    for (final status in values) {
      if (status.apiValue == text) return status;
    }
    return pending;
  }

  bool get isPaid => this == matched;

  /// Ya no se va a pagar: venció o se canceló.
  bool get isOver => this == expired || this == cancelled;
}

/// Lo que responde la consulta de estado de un cobro.
class BrebChargeState {
  final BrebChargeStatus status;

  /// Quien pagó, según el banco; vacío si aún no se sabe.
  final String payerName;

  /// Instante (UTC) de vencimiento, como [BrebCharge.expiresAt].
  final DateTime? expiresAt;

  const BrebChargeState({
    required this.status,
    this.payerName = '',
    this.expiresAt,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is BrebChargeState &&
          other.status == status &&
          other.payerName == payerName &&
          other.expiresAt == expiresAt;

  @override
  int get hashCode => Object.hash(status, payerName, expiresAt);

  @override
  String toString() => 'BrebChargeState(${status.apiValue}, $payerName)';
}
