import 'package:login_signup/core/utils/plain_text.dart';

/// Cliente del negocio. Es único por teléfono dentro del negocio; el email es
/// opcional (2.20).
///
/// - [id] es `null` en un cliente que aún no existe (alta o import).
/// - [email] `null` = sin email.
/// - [phone] tal como lo guarda el backend; las altas y ediciones lo envían
///   normalizado (`ClientRules.normalizePhone`).
/// - [birthday] es un día de calendario (`DateTime(y, m, d)` local), no un
///   instante.
/// - [isFromDevice]: lo marca el backend en los importados de los contactos.
/// - El negocio (`owner_id`) no viaja: el backend lo saca del token.
class ClientEntity {
  final String? id;
  final String name;
  final String lastname;
  final String? email;
  final String phone;
  final String? image;
  final String? address;
  final bool isFromDevice;
  final String? deviceContactId;
  final DateTime? lastVisit;
  final bool isActive;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final String? notes;
  final DateTime? birthday;
  final bool showNotes;

  /// Consentimiento para mensajes automáticos de WhatsApp (Fase 11, D-21,
  /// Ley 1581): **todo** envío lo exige. `null` = no se conoce o no se toca:
  /// un formulario que no muestra la casilla nunca da de baja a nadie. Solo
  /// se envía cuando cambia (`true` lo registra; `false` es la baja).
  final bool? whatsappOptIn;
  final DateTime? whatsappOptInAt;
  final DateTime? whatsappOptOutAt;

  /// De dónde salió el consentimiento (11.06, prueba para la Ley 1581):
  /// [ConsentSource.app], [ConsentSource.web] o [ConsentSource.link].
  final String? whatsappOptInSource;

  const ClientEntity({
    this.id,
    required this.name,
    this.lastname = '',
    this.email,
    required this.phone,
    this.image,
    this.address,
    this.isFromDevice = false,
    this.deviceContactId,
    this.lastVisit,
    this.isActive = true,
    this.createdAt,
    this.updatedAt,
    this.notes,
    this.birthday,
    this.showNotes = false,
    this.whatsappOptIn,
    this.whatsappOptInAt,
    this.whatsappOptOutAt,
    this.whatsappOptInSource,
  });

  /// Aceptó recibir WhatsApp automáticos.
  bool get hasWhatsappConsent => whatsappOptIn == true;

  static const withoutName = 'SIN NOMBRE';

  /// Nombre y apellido separados por un espacio; [withoutName] si no tiene
  /// ninguna letra (un contacto guardado solo con su número).
  String get fullName {
    final full = lastname.isEmpty ? name : '$name $lastname';
    return full.isEmpty || hasLetters(full) ? full : withoutName;
  }

  bool get hasEmail => email != null && email!.isNotEmpty;

  /// Los campos opcionales no se pueden poner a `null` con [copyWith]: para
  /// quitar un valor se construye la entidad de nuevo.
  ClientEntity copyWith({
    String? id,
    String? name,
    String? lastname,
    String? email,
    String? phone,
    String? image,
    String? address,
    bool? isFromDevice,
    String? deviceContactId,
    DateTime? lastVisit,
    bool? isActive,
    DateTime? createdAt,
    DateTime? updatedAt,
    String? notes,
    DateTime? birthday,
    bool? showNotes,
    bool? whatsappOptIn,
  }) =>
      ClientEntity(
        id: id ?? this.id,
        name: name ?? this.name,
        lastname: lastname ?? this.lastname,
        email: email ?? this.email,
        phone: phone ?? this.phone,
        image: image ?? this.image,
        address: address ?? this.address,
        isFromDevice: isFromDevice ?? this.isFromDevice,
        deviceContactId: deviceContactId ?? this.deviceContactId,
        lastVisit: lastVisit ?? this.lastVisit,
        isActive: isActive ?? this.isActive,
        createdAt: createdAt ?? this.createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
        notes: notes ?? this.notes,
        birthday: birthday ?? this.birthday,
        showNotes: showNotes ?? this.showNotes,
        whatsappOptIn: whatsappOptIn ?? this.whatsappOptIn,
        whatsappOptInAt: whatsappOptInAt,
        whatsappOptOutAt: whatsappOptOutAt,
        whatsappOptInSource: whatsappOptInSource,
      );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ClientEntity &&
          other.id == id &&
          other.name == name &&
          other.lastname == lastname &&
          other.email == email &&
          other.phone == phone &&
          other.image == image &&
          other.address == address &&
          other.isFromDevice == isFromDevice &&
          other.deviceContactId == deviceContactId &&
          other.lastVisit == lastVisit &&
          other.isActive == isActive &&
          other.createdAt == createdAt &&
          other.updatedAt == updatedAt &&
          other.notes == notes &&
          other.birthday == birthday &&
          other.showNotes == showNotes &&
          other.whatsappOptIn == whatsappOptIn &&
          other.whatsappOptInAt == whatsappOptInAt &&
          other.whatsappOptOutAt == whatsappOptOutAt &&
          other.whatsappOptInSource == whatsappOptInSource;

  @override
  int get hashCode => Object.hash(
        id,
        name,
        lastname,
        email,
        phone,
        image,
        address,
        isFromDevice,
        deviceContactId,
        lastVisit,
        isActive,
        createdAt,
        updatedAt,
        notes,
        birthday,
        showNotes,
        whatsappOptIn,
        whatsappOptInAt,
        whatsappOptOutAt,
        whatsappOptInSource,
      );

  @override
  String toString() => 'ClientEntity($id, $fullName)';
}

/// Origen del consentimiento de WhatsApp (`whatsapp_opt_in_source`, 11.06).
abstract final class ConsentSource {
  /// Lo marcó el negocio en la app.
  static const app = 'APP';

  /// Lo aceptó el cliente al reservar por la web.
  static const web = 'WEB';

  /// Lo aceptó el cliente desde el link de consentimiento.
  static const link = 'LINK';
}
