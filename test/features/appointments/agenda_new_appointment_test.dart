import 'package:dartz/dartz.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:login_signup/core/config/theme_config.dart';
import 'package:login_signup/core/errors/failures.dart';
import 'package:login_signup/core/utils/business_time_zone.dart';
import 'package:login_signup/features/appointments/domain/entities/appointment_entity.dart';
import 'package:login_signup/features/appointments/domain/entities/appointment_queries.dart';
import 'package:login_signup/features/appointments/domain/repositories/appointments_repository.dart';
import 'package:login_signup/features/appointments/domain/usecases/get_appointments_usecase.dart';
import 'package:login_signup/features/appointments/presentation/controllers/appointments_controller.dart';
import 'package:login_signup/features/appointments/presentation/widgets/appointment_calendar.dart';
import 'package:login_signup/features/appointments/presentation/widgets/appointment_tile.dart';
import 'package:login_signup/features/subscriptions/domain/repositories/subscription_repository.dart';
import 'package:login_signup/features/subscriptions/domain/usecases/check_subscription_limits_usecase.dart';
import 'package:syncfusion_flutter_calendar/calendar.dart';

/// Agenda en memoria: responde solo el rango pedido, como la base local.
class _Repo implements AppointmentsRepository {
  final agenda = <AppointmentEntity>[];

  @override
  Future<Either<Failure, List<AppointmentEntity>>> getAppointments(
          AppointmentsRange range) async =>
      Right([
        for (final a in agenda)
          if (range.contains(a.startInstant)) a,
      ]);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Subscription implements SubscriptionRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

AppointmentEntity _appointment(String id, DateTime start) => AppointmentEntity(
      id: id,
      client: AppointmentClient(id: 'c$id', name: 'Cliente $id', lastname: ''),
      professionalId: 'e1',
      services: const [
        AppointmentServiceLine(serviceId: 's1', name: 'Corte', price: 20000),
      ],
      startTime: start,
      endTime: start.add(const Duration(hours: 1)),
      totalPrice: 20000,
    );

/// Cita nueva: aparece al momento, a la vista, sin cambiar de vista ni
/// actualizar a mano.
void main() {
  // Miércoles por la mañana, en un celular (algo más ancho: la letra de los tests lo es).
  final now = DateTime(2030, 1, 9, 8);
  final originalClock = BusinessTimeZone.clock;
  late _Repo repo;
  late AppointmentsController agenda;

  setUpAll(() => initializeDateFormatting('es'));
  setUp(() {
    Get.testMode = true;
    BusinessTimeZone.clock = () => BusinessTimeZone.toInstant(now);
    repo = _Repo();
    agenda = Get.put(AppointmentsController(
      getAppointmentsUseCase: GetAppointmentsUseCase(repo),
      checkSubscriptionLimitsUseCase:
          CheckSubscriptionLimitsUseCase(_Subscription()),
    ));
  });
  tearDown(() {
    BusinessTimeZone.clock = originalClock;
    Get.reset();
  });

  Future<void> pumpAgenda(WidgetTester tester) async {
    tester.view.physicalSize = const Size(480, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(GetMaterialApp(
      theme: ThemeConfig.lightTheme,
      home: const Scaffold(body: AppointmentCalendar()),
    ));
    await tester.pumpAndSettle();
  }

  Future<void> create(WidgetTester tester, String id, DateTime start) async {
    final created = _appointment(id, start);
    repo.agenda.add(created);
    agenda.focusOn(created);
    await tester.pumpAndSettle();
  }

  /// La tarjeta está pintada y dentro de la pantalla (no más abajo).
  void expectOnScreen(String id) => expect(
      find.byKey(ValueKey('tile-$id')).hitTestable(), findsOneWidget);

  Future<void> goTo(WidgetTester tester, CalendarView view) async {
    agenda.changeView(view);
    await tester.pumpAndSettle();
  }

  testWidgets('Día: aparece aunque su hora esté lejos de la de ahora',
      (tester) async {
    await pumpAgenda(tester);
    await create(tester, 'tarde', DateTime(2030, 1, 9, 18));
    expect(agenda.currentView.value, CalendarView.day);
    expectOnScreen('tarde');

    await create(tester, 'manana', DateTime(2030, 1, 9, 10));
    expectOnScreen('manana');
  });

  testWidgets('Semana: aparece sin salir de la semana', (tester) async {
    await pumpAgenda(tester);
    await goTo(tester, CalendarView.week);
    await create(tester, 'viernes', DateTime(2030, 1, 11, 16));
    expect(agenda.currentView.value, CalendarView.week);
    expectOnScreen('viernes');
  });

  testWidgets('Mes u otro día: se abre su día con la cita a la vista',
      (tester) async {
    await pumpAgenda(tester);
    await goTo(tester, CalendarView.month);
    await create(tester, 'mes', DateTime(2030, 1, 22, 17));
    expect(agenda.currentView.value, CalendarView.day);
    expect(agenda.selectedDate.value.day, 22);
    expectOnScreen('mes');

    await create(tester, 'otro', DateTime(2030, 1, 25, 9));
    expect(agenda.selectedDate.value.day, 25);
    expectOnScreen('otro');
  });

  testWidgets('se pinta sin esperar a que se vuelva a leer la agenda',
      (tester) async {
    await pumpAgenda(tester);
    final created = _appointment('ya', DateTime(2030, 1, 9, 15));
    agenda.focusOn(created);
    expect(agenda.visibleAppointments, [created]);
  });

  testWidgets('pasar por Semana y Mes y volver a Día no cambia de día',
      (tester) async {
    await pumpAgenda(tester);
    for (final view in [CalendarView.week, CalendarView.month]) {
      await goTo(tester, view);
      await goTo(tester, CalendarView.day);
      expect(agenda.selectedDate.value.day, now.day, reason: '$view');
      expect(agenda.showsToday, isTrue);
    }
    // Un día elegido también se conserva.
    agenda.showDay(DateTime(2030, 1, 15));
    await tester.pumpAndSettle();
    await goTo(tester, CalendarView.month);
    await goTo(tester, CalendarView.day);
    expect(agenda.selectedDate.value.day, 15);
  });

  testWidgets('volver al mes de hoy elige hoy; otro mes, el día 1',
      (tester) async {
    await pumpAgenda(tester);
    await goTo(tester, CalendarView.month);
    agenda.step(1);
    await tester.pumpAndSettle();
    expect(agenda.selectedDate.value, DateTime(2030, 2, 1));
    agenda.step(-1);
    await tester.pumpAndSettle();
    expect(agenda.selectedDate.value.day, now.day);
  });
}
