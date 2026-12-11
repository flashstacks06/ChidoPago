import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'core/theme.dart';
import 'data/tech_link.dart';
import 'features/account/account_screen.dart';
import 'features/appointments/appointment_screen.dart';
import 'features/appointments/report_screen.dart';
import 'features/appointments/tech_appointments_screen.dart';
import 'features/auth/login_screen.dart';
import 'features/auth/register_screen.dart';
import 'features/bank/bank_screen.dart';
import 'features/home/home_screen.dart';
import 'features/modules/module_screen.dart';
import 'features/modules/modules_screen.dart';
import 'features/payments/payment_screen.dart';
import 'features/payments/payments_screen.dart';
import 'features/shell.dart';
import 'data/models.dart';
import 'features/tech/tech_config_screen.dart';
import 'features/tech/tech_new_module_screen.dart';
import 'features/tech/tech_remote_screen.dart';
import 'features/tech/tech_scan_screen.dart';
import 'state/app_state.dart';

GoRouter buildRouter(AppState state, TechLink link) => GoRouter(
      initialLocation: '/inicio',
      refreshListenable: state,
      redirect: (context, route) {
        final loc = route.matchedLocation;
        final onAuth = loc == '/login' || loc == '/registro';
        if (!state.loggedIn) return onAuth ? null : '/login';
        // Dos roles con la misma app: el técnico solo ve sus pantallas y el dueño nunca ve las del técnico.
        final inTech = loc.startsWith('/tecnico');
        if (state.isTech) return inTech ? null : '/tecnico';
        if (inTech) return '/inicio';
        return onAuth ? '/inicio' : null;
      },
      routes: [
        GoRoute(path: '/login', builder: (_, _) => const LoginScreen()),
        GoRoute(path: '/registro', builder: (_, _) => const RegisterScreen()),
        GoRoute(path: '/tecnico', builder: (_, _) => TechScanScreen(link: link)),
        GoRoute(
          path: '/tecnico/citas',
          builder: (c, _) => TechAppointmentsScreen(
            island: (sel) => techIsland(
              selected: sel,
              onTap: (i) {
                if (i == 3) {
                  techAccountSheet(c);
                } else if (i != 1) {
                  c.go('/tecnico');
                }
              },
            ),
          ),
        ),
        GoRoute(path: '/tecnico/nuevo', builder: (_, _) => const TechNewModuleScreen()),
        GoRoute(path: '/tecnico/modulo-remoto', builder: (_, s) => TechRemoteScreen(module: s.extra! as ManagedModule)),
        GoRoute(path: '/tecnico/modulo', builder: (_, s) => TechConfigScreen(link: link, module: s.extra! as TechModule)),
        GoRoute(path: '/cuenta-banco', builder: (_, _) => const BankScreen()),
        GoRoute(path: '/pago/:folio', builder: (_, s) => PaymentScreen(folio: int.parse(s.pathParameters['folio']!))),
        GoRoute(path: '/modulo/:id/reportar', builder: (_, s) => ReportScreen(moduleId: s.pathParameters['id']!, replaces: s.uri.queryParameters['replaces'])),
        GoRoute(path: '/cita/:id', builder: (_, s) => AppointmentScreen(id: s.pathParameters['id']!)),
        GoRoute(path: '/modulo/:id', builder: (_, s) => ModuleScreen(id: s.pathParameters['id']!)),
        StatefulShellRoute.indexedStack(
          builder: (_, _, shell) => AppShell(shell: shell),
          branches: [
            StatefulShellBranch(routes: [GoRoute(path: '/inicio', builder: (_, _) => const HomeScreen())]),
            StatefulShellBranch(routes: [
              GoRoute(path: '/pagos', builder: (_, s) => PaymentsScreen(initialFilter: s.extra as String?)),
            ]),
            StatefulShellBranch(routes: [GoRoute(path: '/modulos', builder: (_, _) => const ModulesScreen())]),
            StatefulShellBranch(routes: [GoRoute(path: '/cuenta', builder: (_, _) => const AccountScreen())]),
          ],
        ),
      ],
    );

class ChidoPagoApp extends StatefulWidget {
  ChidoPagoApp({super.key, required this.state, TechLink? techLink}) : techLink = techLink ?? BleTechLink();
  final AppState state;
  final TechLink techLink;
  @override
  State<ChidoPagoApp> createState() => _ChidoPagoAppState();
}

class _ChidoPagoAppState extends State<ChidoPagoApp> {
  late final GoRouter _router = buildRouter(widget.state, widget.techLink);

  @override
  void dispose() {
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: widget.state, builder: (context, _) => _app(context));

  Widget _app(BuildContext context) {
    // El modo oscuro sigue al del teléfono; el técnico siempre ve el taller en oscuro.
    final tech = widget.state.isTech;
    final dark = tech || MediaQuery.platformBrightnessOf(context) == Brightness.dark;
    C.dark = dark;
    return AppScope(
      state: widget.state,
      child: MaterialApp.router(
        title: 'ChidoPago',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(dark: tech),
        darkTheme: buildTheme(dark: true),
        themeMode: tech ? ThemeMode.dark : ThemeMode.system,
        // Al cambiar de modo se reconstruye todo el árbol para que ningún widget conserve colores viejos.
        builder: (context, child) => KeyedSubtree(key: ValueKey(dark), child: child!),
        routerConfig: _router,
      ),
    );
  }
}
