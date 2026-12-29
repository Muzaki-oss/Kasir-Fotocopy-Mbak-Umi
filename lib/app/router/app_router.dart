import 'package:go_router/go_router.dart';

import '../../features/cashier/presentation/cashier_page.dart';
import '../../features/dashboard/presentation/dashboard_page.dart';
import '../../features/printer/presentation/printer_settings_page.dart';
import '../../features/products/presentation/products_page.dart';
import '../../features/splash/presentation/splash_page.dart';
import '../../features/transactions/presentation/transactions_page.dart';
import 'app_shell.dart';

GoRouter createAppRouter({String initialLocation = '/splash'}) {
  return GoRouter(
    initialLocation: initialLocation,
    routes: [
      GoRoute(path: '/splash', builder: (_, _) => const SplashPage()),
      ShellRoute(
        builder: (context, state, child) =>
            AppShell(location: state.uri.path, child: child),
        routes: [
          GoRoute(path: '/dashboard', builder: (_, _) => const DashboardPage()),
          GoRoute(
            path: '/cashier',
            builder: (_, state) => CashierPage(
              initialTypeFilter: state.uri.queryParameters['type'],
              autoOpenScanner: state.uri.queryParameters['scan'] == '1',
            ),
          ),
          GoRoute(
            path: '/products',
            builder: (_, state) => ProductsPage(
              autoOpenScanner: state.uri.queryParameters['scan'] == '1',
            ),
          ),
          GoRoute(
            path: '/transactions',
            builder: (_, _) => const TransactionsPage(),
          ),
          GoRoute(
            path: '/printer',
            builder: (_, _) => const PrinterSettingsPage(),
          ),
        ],
      ),
    ],
  );
}
