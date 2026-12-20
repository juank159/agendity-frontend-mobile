import 'package:dartz/dartz.dart';
import 'package:login_signup/core/errors/failures.dart';
import 'package:login_signup/features/settings/domain/entities/business_settings.dart';

/// Configuración del negocio de la sesión. Toda respuesta correcta actualiza
/// la zona del negocio de la sesión (`SessionService.applyTimeZone`), con la
/// que `DateCodec` interpreta y presenta las horas.
abstract class SettingsRepository {
  /// `GET /settings` (Owner y Employee).
  Future<Either<Failure, BusinessSettings>> getSettings();

  /// `PATCH /settings {timezone}` (solo Owner: el Employee recibe
  /// `ForbiddenFailure`). Devuelve la configuración guardada, con el nombre
  /// canónico de la zona.
  Future<Either<Failure, BusinessSettings>> updateTimeZone(String timeZone);

  /// `PATCH /settings {name}` (solo Owner).
  Future<Either<Failure, BusinessSettings>> updateName(String name);

  /// `PATCH /settings {opening_hours}` (solo Owner). `null` = sin horario.
  Future<Either<Failure, BusinessSettings>> updateOpeningHours(
      OpeningHours? hours);

  /// `PATCH /settings {theme_palette}` (solo Owner, con conexión). `null` =
  /// sin paleta del negocio.
  Future<Either<Failure, BusinessSettings>> updateThemePalette(
      AppPalette? palette);

  /// Llaves Bre-B y "que suene todo pago", **recién leídas del servidor**
  /// (`GET /settings`, con conexión): la pantalla de llaves no debe partir de
  /// una copia local vieja, porque al guardar sustituye la lista entera.
  Future<Either<Failure, BrebSettings>> getBrebSettings();

  /// `PATCH /settings {breb}` (solo Owner, con conexión). Las llaves enviadas
  /// sustituyen a las guardadas.
  Future<Either<Failure, BusinessSettings>> updateBreb(BrebSettings breb);
}
