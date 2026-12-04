import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/auth_provider.dart';
import '../providers/settings_provider.dart';
import '../providers/subscription_provider.dart';
import '../utils/responsive.dart';
import '../widgets/sidebar.dart';
import '../widgets/top_bar.dart';
import '../widgets/drawer_menu.dart';
import 'dashboard/dashboard_screen.dart';
import 'clients/clients_screen.dart';
import 'products/products_screen.dart';
import 'reports/reports_screen.dart';
import 'reports/report_history_screen.dart';
import 'stock/stock_screen.dart';
import 'pos/pos_screen.dart';
import 'invoices/invoices_screen.dart';
import 'settings/settings_screen.dart';
import 'auth/login_screen.dart';
import 'subscription/force_subscription_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  String _activeRoute = '/dashboard';
  bool _sidebarExpanded = true;

  List<SidebarItem> _navItems(BuildContext context) {
    final auth = context.read<AuthProvider>();
    final sub = context.read<SubscriptionProvider>();
    final isGuest = !auth.isLoggedIn;
    return [
      if (isGuest || auth.hasPermission('dashboard'))
        SidebarItem(
          icon: Icons.dashboard_rounded,
          label: 'Dashboard',
          route: '/dashboard',
        ),
      if (isGuest || (auth.hasPermission('products') && sub.canAccess('products')))
        SidebarItem(
          icon: Icons.inventory_2_rounded,
          label: 'Produits',
          route: '/products',
        ),
      if (isGuest || (auth.hasPermission('clients') && sub.canAccess('clients')))
        SidebarItem(
          icon: Icons.people_rounded,
          label: 'Clients',
          route: '/clients',
        ),
      if (isGuest || (auth.hasPermission('reports') && sub.canAccess('reports')))
        SidebarItem(
          icon: Icons.bar_chart_rounded,
          label: 'Rapports',
          route: '/reports',
        ),
      if (isGuest || (auth.hasPermission('history') && sub.canAccess('reports')))
        SidebarItem(
          icon: Icons.history_rounded,
          label: 'Historique',
          route: '/report-history',
        ),
      if (isGuest || (auth.hasPermission('stock') && sub.canAccess('stock')))
        SidebarItem(
          icon: Icons.swap_vert_rounded,
          label: 'Stock',
          route: '/stock',
        ),
      if (isGuest || (auth.hasPermission('pos') && sub.canAccess('pos')))
        SidebarItem(
          icon: Icons.point_of_sale_rounded,
          label: 'Vendre',
          route: '/pos',
        ),
      if (isGuest || (auth.hasPermission('orders') && sub.canAccess('orders')))
        SidebarItem(
          icon: Icons.description_rounded,
          label: 'Factures',
          route: '/invoices',
        ),
      if (isGuest || (auth.hasPermission('settings') && sub.canAccess('settings')))
        SidebarItem(
          icon: Icons.settings_rounded,
          label: 'Paramètres',
          route: '/settings',
        ),
      SidebarItem(
        icon: Icons.logout_rounded,
        label: 'Se déconnecter',
        route: '/logout',
      ),
    ];
  }

  final Map<String, String> _routeTitles = {
    '/dashboard': 'Tableau de bord',
    '/products': 'Produits',
    '/clients': 'Clients',
    '/reports': 'Rapports',
    '/report-history': 'Historique des rapports',
    '/stock': 'Mouvements de stock',
    '/pos': 'Point de vente',
    '/invoices': 'Factures',
    '/settings': 'Paramètres',
  };

  String _title(String fallback) => _routeTitles[_activeRoute] ?? fallback;

  Future<void> _handleRoute(String route) async {
    if (route == '/logout') {
      final auth = context.read<AuthProvider>();
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: const Text('Se d\u00E9connecter'),
          content: const Text('Voulez-vous vraiment vous d\u00E9connecter ?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Non'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: Colors.red),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Oui'),
            ),
          ],
        ),
      );
      if (ok != true || !mounted) return;
      await auth.logout();
      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const LoginScreen()),
        (route) => false,
      );
      return;
    }
    if (mounted) {
      setState(() => _activeRoute = route);
    }
  }

  Widget get _currentScreen {
    switch (_activeRoute) {
      case '/dashboard':
        return const DashboardScreen();
      case '/products':
        return const ProductsScreen();
      case '/clients':
        return const ClientsScreen();
      case '/reports':
        return const ReportsScreen();
      case '/report-history':
        return const ReportHistoryScreen();
      case '/stock':
        return const StockScreen();
      case '/pos':
        return const PosScreen();
      case '/invoices':
        return const InvoicesScreen();
      case '/settings':
        return const SettingsScreen();
      default:
        return const DashboardScreen();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sidebarExpanded = context.isWide;
  }

  @override
  Widget build(BuildContext context) {
    final companyName = context.select<SettingsProvider, String>(
      (s) => s.companyName,
    );
    final sub = context.watch<SubscriptionProvider>();
    final auth = context.watch<AuthProvider>();

    // Verrou d'abonnement : si expiré (et état chargé) et que l'utilisateur
    // est connecté, on affiche l'écran bloquant au lieu de l'application.
    // Hors session (après déconnexion), on ne bloque JAMAIS.
    if (auth.isLoggedIn && sub.isInitialized && !sub.isActive) {
      return const ForceSubscriptionScreen();
    }

    if (context.isWide) {
      return _buildDesktopLayout(companyName, sub);
    }
    return _buildMobileLayout(companyName, sub);
  }

  Widget _subscriptionBanner(SubscriptionProvider sub) {
    return const SizedBox.shrink();
  }

  Widget _buildMobileLayout(String companyName, SubscriptionProvider sub) {
    return Scaffold(
      drawer: DrawerMenu(
        items: _navItems(context)
            .map(
              (n) =>
                  DrawerMenuItem(icon: n.icon, label: n.label, route: n.route),
            )
            .toList(),
        activeRoute: _activeRoute,
        onRouteChanged: (route) {
          _handleRoute(route);
        },
        companyName: companyName,
      ),
      body: Builder(
        builder: (ctx) => SafeArea(
          child: Column(
            children: [
              TopBar(
                title: _title(companyName),
                onMenuTap: () => Scaffold.of(ctx).openDrawer(),
              ),
              _subscriptionBanner(sub),
              Expanded(child: _currentScreen),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDesktopLayout(String companyName, SubscriptionProvider sub) {
    return Scaffold(
      body: Row(
        children: [
          Sidebar(
            items: _navItems(context),
            activeRoute: _activeRoute,
            isExpanded: _sidebarExpanded,
            onToggle: (v) => setState(() => _sidebarExpanded = v),
            onRouteChanged: (route) => _handleRoute(route),
            companyName: companyName,
          ),
              Expanded(
                child: SafeArea(
                  child: Column(
                    children: [
                      TopBar(
                        title: _title(companyName),
                        onMenuTap: () =>
                            setState(() => _sidebarExpanded = !_sidebarExpanded),
                      ),
                      _subscriptionBanner(sub),
                      Expanded(child: _currentScreen),
                    ],
                  ),
                ),
              ),
        ],
      ),
    );
  }
}
