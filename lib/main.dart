import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:app_links/app_links.dart';
import 'dart:async';
import 'app.dart';
import 'data/database_factory.dart';
import 'providers/category_provider.dart';
import 'providers/client_provider.dart';
import 'providers/product_provider.dart';
import 'providers/stock_provider.dart';
import 'providers/order_provider.dart';
import 'providers/pos_provider.dart';
import 'providers/report_provider.dart';
import 'providers/settings_provider.dart';
import 'providers/sync_provider.dart';
import 'providers/auth_provider.dart';
import 'providers/subscription_provider.dart';
import 'services/sync_service.dart';
import 'services/backend_service.dart';
import 'services/license_service.dart';
import 'services/license_verification_service.dart';
import 'services/permission_service.dart';
import 'l10n/locale_provider.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const _AppBootstrap());
}

class _AppBootstrap extends StatefulWidget {
  const _AppBootstrap();

  @override
  State<_AppBootstrap> createState() => _AppBootstrapState();
}

class _AppBootstrapState extends State<_AppBootstrap> {
  Widget? _app;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    try {
      final db = createDatabaseService();
      await db.init();

      final syncService = SyncService(db);
      await syncService.init();

      BackendService.init();

      final licenseService = LicenseService(db);
      await licenseService.init();

      final licenseVerificationService = LicenseVerificationService(db);
      await licenseVerificationService.init();

      final authProvider = AuthProvider(db, syncService);
      await authProvider.init();

      final categoryProvider = CategoryProvider(db, syncService);
      final clientProvider = ClientProvider(db, syncService);
      final productProvider = ProductProvider(db, syncService);
      final stockProvider = StockProvider(db, productProvider, syncService);
      final orderProvider = OrderProvider(db, syncService);
      final posProvider = PosProvider(orderProvider, stockProvider);
      final reportProvider = ReportProvider(orderProvider, db, syncService);
      final settingsProvider = SettingsProvider(db, syncService);
      final localeProvider = LocaleProvider(db);
      final syncProvider = SyncProvider(syncService, authProvider, licenseService);
      db.onDataChanged = () => syncProvider.notifyDataChanged();
      final subscriptionProvider = SubscriptionProvider(
        db, authProvider.currentUserId,
      );
      await subscriptionProvider.init();
      syncProvider.setSubscriptionProvider(subscriptionProvider);

      authProvider.onSyncComplete = () async {
        subscriptionProvider.setUserId(authProvider.currentUserId);
        posProvider.clearCart();
        await settingsProvider.load();
        await categoryProvider.loadCategories();
        await clientProvider.loadClients();
        await productProvider.loadProducts();
        await stockProvider.loadMovements();
        await orderProvider.loadOrdersWithItems();
        await reportProvider.refresh();
      };

      authProvider.onStoreChanged = () {
        categoryProvider.clearCache();
        clientProvider.clearCache();
        productProvider.clearCache();
        stockProvider.clearCache();
        orderProvider.clearCache();
        reportProvider.clearCache();
        settingsProvider.clearCache();
        subscriptionProvider.setUserId(authProvider.currentUserId);
        posProvider.clearCart();
        settingsProvider.load();
        categoryProvider.loadCategories();
        clientProvider.loadClients();
        productProvider.loadProducts();
        stockProvider.loadMovements();
        orderProvider.loadOrdersWithItems().then((_) => reportProvider.refresh());
      };

      BackendService.onUnauthorized = () => authProvider.forceLogout();

      subscriptionProvider.onSubscriptionActivated = ({required planType, required bool isAnnual, required DateTime expiryDate}) async {
        if (authProvider.currentUserId != null) {
          await licenseVerificationService.activateOnline(
            storeId: authProvider.currentUserId!,
            displayId: authProvider.config.displayId,
            planType: planType,
            isAnnual: isAnnual,
          );
        }
      };

      syncService.onPullComplete = () async {
        await settingsProvider.load();
        await categoryProvider.loadCategories();
        await clientProvider.loadClients();
        await productProvider.loadProducts();
        await stockProvider.loadMovements();
        await orderProvider.loadOrdersWithItems();
        await reportProvider.refresh();
      };

      if (!mounted) return;
      setState(
        () => _app = MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: categoryProvider),
            ChangeNotifierProvider.value(value: clientProvider),
            ChangeNotifierProvider.value(value: productProvider),
            ChangeNotifierProvider.value(value: stockProvider),
            ChangeNotifierProvider.value(value: orderProvider),
            ChangeNotifierProvider.value(value: posProvider),
            ChangeNotifierProvider.value(value: reportProvider),
            ChangeNotifierProvider.value(value: settingsProvider),
            ChangeNotifierProvider.value(value: syncProvider),
            ChangeNotifierProvider.value(value: subscriptionProvider),
            ChangeNotifierProvider.value(value: localeProvider),
            ChangeNotifierProvider.value(value: authProvider),
            Provider.value(value: licenseService),
            Provider.value(value: licenseVerificationService),
          ],
          child: const GestBoutiqueApp(),
        ),
      );

      _loadDataInBackground(
        localeProvider,
        categoryProvider,
        clientProvider,
        productProvider,
        stockProvider,
        orderProvider,
        settingsProvider,
        subscriptionProvider,
        authProvider,
        syncProvider,
      );

      _listenDeepLinks(subscriptionProvider);

      // Demande les autorisations runtime (Bluetooth, notifications, etc.).
      unawaited(PermissionService.requestAll());
    } catch (e) {
      if (!mounted) return;
      setState(() => _app = _ErrorScreen(e.toString()));
    }
  }

  Future<void> _loadDataInBackground(
    LocaleProvider localeProvider,
    CategoryProvider categoryProvider,
    ClientProvider clientProvider,
    ProductProvider productProvider,
    StockProvider stockProvider,
    OrderProvider orderProvider,
    SettingsProvider settingsProvider,
    SubscriptionProvider subscriptionProvider,
    AuthProvider authProvider,
    SyncProvider syncProvider,
  ) async {
    await localeProvider.load();
    await settingsProvider.load();
    await categoryProvider.loadCategories();
    await clientProvider.loadClients();
    await productProvider.loadProducts();
    await stockProvider.loadMovements();
    await orderProvider.loadOrdersWithItems();
    await subscriptionProvider.init();

    if (authProvider.isLoggedIn) {
      syncProvider.triggerSync();
    }
  }

  void _listenDeepLinks(SubscriptionProvider subscriptionProvider) {
    final appLinks = AppLinks();

    appLinks.uriLinkStream.listen((Uri? uri) {
      if (uri == null) return;
      if (uri.scheme == 'gestbouti' && uri.host == 'payment-callback') {
        final status = uri.queryParameters['status'];
        final id = uri.queryParameters['id'];
        if (status == 'approved' && id != null && id.isNotEmpty) {
          subscriptionProvider.checkPendingTransaction();
        }
      }
    }, onError: (_) {});

    appLinks.getInitialLink().then((Uri? uri) {
      if (uri == null) return;
      if (uri.scheme == 'gestbouti' && uri.host == 'payment-callback') {
        final status = uri.queryParameters['status'];
        if (status == 'approved') {
          subscriptionProvider.checkPendingTransaction();
        }
      }
    }).catchError((_) {});
  }

  @override
  Widget build(BuildContext context) {
    return _app ??
        const MaterialApp(
          debugShowCheckedModeBanner: false,
          home: Scaffold(body: Center(child: CircularProgressIndicator())),
        );
  }
}

class _ErrorScreen extends StatelessWidget {
  final String error;
  const _ErrorScreen(this.error);

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(
                  Icons.error_outline_rounded,
                  size: 64,
                  color: Color(0xFFEF5350),
                ),
                const SizedBox(height: 24),
                const Text(
                  'Erreur d\'initialisation',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF1A1A2E),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  error,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 13,
                    color: Color(0xFF6B7280),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
