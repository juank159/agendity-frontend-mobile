import 'package:login_signup/core/utils/deep_equality.dart';

/// Una llave Bre-B del negocio (Nequi, Bancolombia…), tal como la guarda
/// `business_settings.breb.llaves` (D.11, réplica de Menú Plat).
class BrebLlave {
  /// Estable: lo genera la app al crear la llave (`BrebSettingsRules.newId`)
  /// para editar o borrar una sola. No es el id de una fila.
  final String id;

  /// Nombre para quien cobra: "Nequi", "Bancolombia negocio".
  final String label;

  /// La llave tal cual se le da al cliente: "@milocal", un celular…
  final String llave;

  /// Texto del QR que dio el banco (plantilla EMV); con él el servidor arma
  /// el QR con el monto de cada cobro. Vacío = sin QR (solo la llave).
  final String qrTemplate;

  const BrebLlave({
    required this.id,
    this.label = '',
    this.llave = '',
    this.qrTemplate = '',
  });

  bool get hasQrTemplate => qrTemplate.trim().isNotEmpty;

  BrebLlave copyWith({String? label, String? llave, String? qrTemplate}) =>
      BrebLlave(
        id: id,
        label: label ?? this.label,
        llave: llave ?? this.llave,
        qrTemplate: qrTemplate ?? this.qrTemplate,
      );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is BrebLlave &&
          other.id == id &&
          other.label == label &&
          other.llave == llave &&
          other.qrTemplate == qrTemplate;

  @override
  int get hashCode => Object.hash(id, label, llave, qrTemplate);

  @override
  String toString() => 'BrebLlave($id, $label, $llave)';
}

/// Configuración de Bre-B del negocio (`breb` de `GET`/`PATCH /settings`):
/// sus llaves, en el orden en que se muestran al cliente (TODAS a la vez), y
/// la opción "que suene todo pago".
class BrebSettings {
  final List<BrebLlave> llaves;

  /// "Que suene todo pago": avisar cada pago Bre-B que llegue al correo del
  /// negocio, tenga o no un cobro abierto en la app.
  final bool notifyAllPayments;

  const BrebSettings({
    this.llaves = const [],
    this.notifyAllPayments = false,
  });

  /// Sin configurar: ninguna llave y solo avisa el pago del cobro abierto.
  static const empty = BrebSettings();

  /// Con al menos una llave se puede cobrar por Bre-B.
  bool get hasLlaves => llaves.isNotEmpty;

  BrebSettings copyWith({List<BrebLlave>? llaves, bool? notifyAllPayments}) =>
      BrebSettings(
        llaves: llaves ?? this.llaves,
        notifyAllPayments: notifyAllPayments ?? this.notifyAllPayments,
      );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is BrebSettings &&
          other.notifyAllPayments == notifyAllPayments &&
          DeepEquality.lists(other.llaves, llaves);

  @override
  int get hashCode => Object.hash(notifyAllPayments, Object.hashAll(llaves));

  @override
  String toString() =>
      'BrebSettings(llaves: $llaves, notifyAllPayments: $notifyAllPayments)';
}
