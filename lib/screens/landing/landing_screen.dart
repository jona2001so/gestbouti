import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../auth/login_screen.dart';
import '../settings/configuration_screen.dart';
import '../legal/privacy_policy_screen.dart';
import '../legal/terms_screen.dart';
import '../../theme/app_colors.dart';
import '../../models/subscription_plan.dart';

class LandingScreen extends StatefulWidget {
  const LandingScreen({super.key});

  @override
  State<LandingScreen> createState() => _LandingScreenState();
}

class _LandingScreenState extends State<LandingScreen> {
  final ScrollController _scrollController = ScrollController();
  bool _isScrolled = false;
  bool _mobileMenuOpen = false;

  final GlobalKey _heroKey = GlobalKey();
  final GlobalKey _featuresKey = GlobalKey();
  final GlobalKey _pricingKey = GlobalKey();
  final GlobalKey _downloadKey = GlobalKey();
  final GlobalKey _aboutKey = GlobalKey();

  static const String _playStoreUrl =
      'https://play.google.com/store/apps/details?id=com.gestboutique.app';
  static const String _ipaPath = '/downloads/gestboutique.ipa';

  static String _downloadUrl(String path) {
    if (kIsWeb) {
      return '${Uri.base.origin}$path';
    }
    return 'https://gest-boutique.com$path';
  }
  static const String appVersion = '1.0.0';

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  void _onScroll() {
    final scrolled = _scrollController.offset > 20;
    if (scrolled != _isScrolled) {
      setState(() => _isScrolled = scrolled);
    }
  }

  void _scrollToSection(GlobalKey key) {
    setState(() => _mobileMenuOpen = false);
    final ctx = key.currentContext;
    if (ctx != null) {
      Scrollable.ensureVisible(
        ctx,
        duration: const Duration(milliseconds: 600),
        curve: Curves.easeInOut,
      );
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  bool get _isMobile => MediaQuery.of(context).size.width < 768;
  bool get _isTablet =>
      MediaQuery.of(context).size.width >= 768 &&
      MediaQuery.of(context).size.width < 1200;
  bool get _isDesktop => MediaQuery.of(context).size.width >= 1200;

  double get _maxWidth => _isDesktop ? 1200 : double.infinity;

  EdgeInsets get _horizontalPadding =>
      EdgeInsets.symmetric(horizontal: _isMobile ? 16 : 32);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.backgroundLight,
      body: Stack(
        children: [
          // Fond d'écran fixe : l'image ne défile pas, le contenu glisse par-dessus.
          Positioned.fill(
            child: Image.asset(
              'assets/hero_manager.jpg',
              fit: BoxFit.cover,
              alignment: Alignment.center,
              filterQuality: FilterQuality.high,
              errorBuilder: (_, __, ___) =>
                  Container(color: AppColors.backgroundLight),
            ),
          ),
          // Voile clair pour garantir la lisibilité du texte.
          // (couche blanche retirée à la demande : l'image est affichée nette)
          SingleChildScrollView(
            controller: _scrollController,
            child: Column(
              children: [
                SizedBox(height: _isMobile ? 64 : 80),
                _buildHero(),
                _buildPartners(),
                _buildFeatures(),
                _buildUserSolutions(),
                _buildDownloadApp(),
                _buildCtaBanner(),
                _buildBenefits(),
                _buildFooter(),
              ],
            ),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: _buildHeader(),
          ),
          if (_mobileMenuOpen) _buildMobileMenu(),
        ],
      ),
    );
  }

  // ─── HEADER ───────────────────────────────────────────────────────────────

  Widget _buildHeader() {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      decoration: BoxDecoration(
        color: _isScrolled ? AppColors.card.withOpacity(0.97) : AppColors.card,
        boxShadow: _isScrolled
            ? [
                BoxShadow(
                  color: Colors.black.withOpacity(0.06),
                  blurRadius: 12,
                  offset: const Offset(0, 2),
                ),
              ]
            : [],
      ),
      child: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: _maxWidth),
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: _isMobile ? 16 : 32,
                vertical: 12,
              ),
              child: Row(
                children: [
                  _buildLogo(),
                  const Spacer(),
                  if (_isDesktop) ..._buildNavLinks(),
                  if (_isDesktop) const SizedBox(width: 24),
                  if (_isDesktop) _buildAuthButtons(),
                  if (!_isDesktop)
                    IconButton(
                      icon: Icon(
                        _mobileMenuOpen ? Icons.close : Icons.menu,
                        color: AppColors.textPrimary,
                      ),
                      onPressed: () =>
                          setState(() => _mobileMenuOpen = !_mobileMenuOpen),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLogoBox({double size = 40, double radius = 12}) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(radius),
      ),
      clipBehavior: Clip.antiAlias,
      child: Image.asset(
        'assets/bt.png',
        fit: BoxFit.cover,
      ),
    );
  }

  Widget _buildLogo() {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _buildLogoBox(),
        const SizedBox(width: 10),
        const Text(
          'Gest-Boutique',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w800,
            color: AppColors.textPrimary,
            letterSpacing: -0.5,
          ),
        ),
      ],
    );
  }

  List<Widget> _buildNavLinks() {
    final items = [
      {'label': 'Accueil', 'key': _heroKey},
      {'label': 'Fonctionnalités', 'key': _featuresKey},
      {'label': 'Tarifs', 'key': _pricingKey},
      {'label': 'À propos', 'key': _aboutKey},
    ];
    return items
        .map(
          (item) => Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                onTap: () => _scrollToSection(item['key'] as GlobalKey),
                child: Text(
                  item['label'] as String,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
            ),
          ),
        )
        .toList();
  }

  Widget _buildAuthButtons() {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        TextButton(
          onPressed: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                  builder: (_) => const LoginScreen(showLoginForm: true)),
            );
          },
          child: const Text(
            'Se connecter',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimary,
            ),
          ),
        ),
        const SizedBox(width: 8),
        ElevatedButton(
          onPressed: () {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const ConfigurationScreen()),
            );
          },
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.primary,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            elevation: 0,
          ),
          child: const Text(
            'Créer mon compte',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }

  Widget _buildMobileMenu() {
    return GestureDetector(
      onTap: () => setState(() => _mobileMenuOpen = false),
      child: Container(
        color: Colors.black.withOpacity(0.3),
        child: SafeArea(
          child: Align(
            alignment: Alignment.topRight,
            child: Container(
              margin: const EdgeInsets.only(top: 64, right: 16),
              width: 280,
              decoration: BoxDecoration(
                color: AppColors.card,
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.1),
                    blurRadius: 24,
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                const SizedBox(height: 8),
                ...[
                  {'label': 'Accueil', 'key': _heroKey},
                  {'label': 'Fonctionnalités', 'key': _featuresKey},
                  {'label': 'Tarifs', 'key': _pricingKey},
                  {'label': 'À propos', 'key': _aboutKey},
                ].map(
                  (item) => ListTile(
                    title: Text(
                      item['label'] as String,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    onTap: () => _scrollToSection(item['key'] as GlobalKey),
                  ),
                ),
                  const Divider(height: 1),
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton(
                            onPressed: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                    builder: (_) =>
                                        const LoginScreen(showLoginForm: true)),
                              );
                            },
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.primary,
                              side: const BorderSide(color: AppColors.primary),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                              padding:
                                  const EdgeInsets.symmetric(vertical: 12),
                            ),
                            child: const Text('Se connecter'),
                          ),
                        ),
                        const SizedBox(height: 8),
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton(
                            onPressed: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                    builder: (_) =>
                                        const ConfigurationScreen()),
                              );
                            },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.primary,
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                              padding:
                                  const EdgeInsets.symmetric(vertical: 12),
                            ),
                            child: const Text('Créer mon compte'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ─── HERO ─────────────────────────────────────────────────────────────────

  Widget _buildHero() {
    return Container(
      key: _heroKey,
      color: Colors.transparent,
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: _maxWidth),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: _isMobile ? 16 : 32,
              vertical: _isMobile ? 40 : 72,
            ),
            child: Column(
              children: [
                _isDesktop
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: _buildHeroLeft()),
                          const SizedBox(width: 64),
                          Expanded(child: _buildHeroRight()),
                        ],
                      )
                    : Column(
                        children: [
                          _buildHeroLeft(),
                          const SizedBox(height: 40),
                          _buildHeroRight(),
                        ],
                      ),
                const SizedBox(height: 56),
                _buildHeroStats(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeroLeft() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Gérez votre boutique simplement, vendez plus efficacement.',
          style: TextStyle(
            fontSize: _isMobile ? 30 : 44,
            fontWeight: FontWeight.w800,
            color: Colors.white,
            shadows: const [Shadow(color: Color(0x88000000), blurRadius: 8)],
            height: 1.15,
            letterSpacing: -0.5,
          ),
        ),
        const SizedBox(height: 20),
        Text(
          'Tout ce dont vous avez besoin pour gérer vos ventes, stocks, clients et finances depuis une plateforme unique et intuitive.',
          style: TextStyle(
            fontSize: _isMobile ? 15 : 16,
            color: Colors.white.withOpacity(0.85),
            shadows: const [Shadow(color: Color(0x77000000), blurRadius: 7)],
            height: 1.6,
          ),
        ),
        const SizedBox(height: 32),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            ElevatedButton.icon(
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) => const ConfigurationScreen()),
                );
              },
              icon: const Icon(Icons.rocket_launch, size: 18),
              label: const Text(
                'Commencer gratuitement',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                padding: EdgeInsets.symmetric(
                  horizontal: _isMobile ? 20 : 28,
                  vertical: 16,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                elevation: 0,
              ),
            ),
            OutlinedButton.icon(
              onPressed: () async {
                final uri = Uri.parse(
                  'https://web.facebook.com/people/GestBoutique/61594368814496/',
                );
                try {
                  await launchUrl(uri, mode: LaunchMode.externalApplication);
                } catch (_) {}
              },
              icon: const Icon(Icons.play_circle_outline, size: 18),
              label: const Text(
                'Voir la démonstration',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
              ),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.primary,
                side: const BorderSide(color: AppColors.primary, width: 1.5),
                padding: EdgeInsets.symmetric(
                  horizontal: _isMobile ? 20 : 28,
                  vertical: 16,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildHeroRight() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_isDesktop) ...[
              _buildDashboardSidebar(),
              const SizedBox(width: 16),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.primary.withOpacity(0.08),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Text(
                          'Tableau de bord',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppColors.primary,
                          ),
                        ),
                      ),
                      const Spacer(),
                      Icon(Icons.more_horiz, color: AppColors.textSecondary, size: 20),
                    ],
                  ),
                  const SizedBox(height: 16),
                  _buildDashboardStats(),
                  const SizedBox(height: 16),
                  _buildBarChart(),
                  const SizedBox(height: 16),
                  _buildRecentSales(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDashboardSidebar() {
    final items = [
      _SidebarItem(Icons.dashboard_outlined, 'Tableau de bord', true),
      _SidebarItem(Icons.point_of_sale_outlined, 'Ventes', false),
      _SidebarItem(Icons.inventory_2_outlined, 'Produits', false),
      _SidebarItem(Icons.warehouse_outlined, 'Stock', false),
      _SidebarItem(Icons.people_outline, 'Clients', false),
      _SidebarItem(Icons.bar_chart_outlined, 'Rapports', false),
      _SidebarItem(Icons.settings_outlined, 'Paramètres', false),
    ];

    return Container(
      width: 160,
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.backgroundLight,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: items
            .map(
              (item) => Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: item.active ? AppColors.primary.withOpacity(0.08) : null,
                  border: item.active
                      ? Border(
                          right: BorderSide(color: AppColors.primary, width: 2),
                        )
                      : null,
                ),
                child: Row(
                  children: [
                    Icon(
                      item.icon,
                      size: 16,
                      color: item.active ? AppColors.primary : AppColors.textSecondary,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      item.label,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight:
                            item.active ? FontWeight.w600 : FontWeight.w500,
                        color: item.active ? AppColors.primary : AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            )
            .toList(),
      ),
    );
  }

  Widget _buildDashboardStats() {
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        _buildMiniStat('CA', '1 250 000 FCFA', Icons.trending_up, const Color(0xFF10B981)),
        _buildMiniStat('Ventes', '128', Icons.shopping_bag_outlined, AppColors.primary),
        _buildMiniStat('Produits', '1 245', Icons.inventory_2_outlined, Colors.orange),
        _buildMiniStat('Stock faible', '18', Icons.warning_amber, Colors.red),
      ],
    );
  }

  Widget _buildMiniStat(
      String label, String value, IconData icon, Color color) {
    return Container(
      width: _isDesktop ? 130 : (_isTablet ? 140 : double.infinity),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withOpacity(0.06),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(height: 8),
          Text(
            value,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(fontSize: 10, color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }

  Widget _buildBarChart() {
    final bars = [0.4, 0.65, 0.5, 0.8, 0.55, 0.7, 0.9];
    final days = ['Lun', 'Mar', 'Mer', 'Jeu', 'Ven', 'Sam', 'Dim'];
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.backgroundLight,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                'Ventes de la semaine',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 3,
                ),
                decoration: BoxDecoration(
                  color: AppColors.primary.withOpacity(0.08),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: const Text(
                  'Cette semaine',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: AppColors.primary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 80,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: List.generate(bars.length, (i) {
                return Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Container(
                          height: bars[i] * 65,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: i == 6
                                  ? [AppColors.primary, AppColors.secondary]
                                  : [
                                      AppColors.primary.withOpacity(0.25),
                                      AppColors.secondary.withOpacity(0.15),
                                    ],
                            ),
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          days[i],
                          style: TextStyle(
                            fontSize: 9,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRecentSales() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Ventes récentes',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(height: 8),
        _buildSaleRow('Produit A', '25 000 FCFA', 'Il y a 2h'),
        const Divider(height: 14, color: AppColors.border),
        _buildSaleRow('Produit B', '18 500 FCFA', 'Il y a 3h'),
        const Divider(height: 14, color: AppColors.border),
        _buildSaleRow('Produit C', '42 000 FCFA', 'Il y a 5h'),
      ],
    );
  }

  Widget _buildSaleRow(String name, String amount, String time) {
    return Row(
      children: [
        Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            color: AppColors.primary.withOpacity(0.08),
            borderRadius: BorderRadius.circular(8),
          ),
          child: const Icon(Icons.shopping_bag_outlined,
              size: 14, color: AppColors.primary),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
              Text(
                time,
                style: TextStyle(fontSize: 10, color: AppColors.textSecondary),
              ),
            ],
          ),
        ),
        Text(
          amount,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: AppColors.primary,
          ),
        ),
      ],
    );
  }

  Widget _buildHeroStats() {
    final stats = [
      _StatItem('+1000', 'boutiques'),
      _StatItem('99,9%', 'disponibilité'),
      _StatItem('+50 000', 'produits'),
      _StatItem('Support', '24/7'),
    ];

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: _isMobile ? 16 : 32,
        vertical: 24,
      ),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: _isMobile
          ? Wrap(
              spacing: 24,
              runSpacing: 16,
              alignment: WrapAlignment.center,
              children: stats
                  .map((s) => _buildStatChip(s.value, s.label))
                  .toList(),
            )
          : Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: stats
                  .map((s) => _buildStatChip(s.value, s.label))
                  .toList(),
            ),
    );
  }

  Widget _buildStatChip(String value, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          value,
          style: const TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w800,
            color: AppColors.primary,
          ),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w500,
            color: AppColors.textSecondary,
          ),
        ),
      ],
    );
  }

  // ─── PARTNERS ─────────────────────────────────────────────────────────────

  Widget _buildPartners() {
    final partners = [
      'Boutique Mama',
      'Chez Tanti',
      'Mini Market',
      'Super Shop',
      'Fashion Plus',
      'Gros Détail',
    ];
    return Container(
      color: Colors.transparent,
      padding: EdgeInsets.symmetric(vertical: _isMobile ? 40 : 56),
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: _maxWidth),
          child: Column(
            children: [
              Text(
                'Ils nous font confiance',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: Colors.white.withOpacity(0.9),
            shadows: const [Shadow(color: Color(0x77000000), blurRadius: 7)],
                  letterSpacing: 0.5,
                ),
              ),
              const SizedBox(height: 28),
              SizedBox(
                height: 60,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: _horizontalPadding,
                  itemCount: partners.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 20),
                  itemBuilder: (context, i) {
                    return Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 14,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.backgroundLight,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.border, width: 0.5),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.storefront_outlined,
                            size: 20,
                            color: AppColors.textSecondary,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            partners[i],
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ─── FEATURES ─────────────────────────────────────────────────────────────

  Widget _buildFeatures() {
    final features = [
      _FeatureData(
        Icons.account_balance_wallet_outlined,
        'Paiements',
        'Acceptez les paiements par mobile money, carte bancaire et espèces. Suivi en temps réel.',
      ),
      _FeatureData(
        Icons.calendar_today_outlined,
        'Échéances',
        'Gérez les paiements échelonnés et les rappels automatiques pour vos clients.',
      ),
      _FeatureData(
        Icons.description_outlined,
        'Reçus',
        'Générez des reçus professionnels et envoyez-les par SMS ou WhatsApp.',
      ),
      _FeatureData(
        Icons.bar_chart_outlined,
        'Rapports',
        'Analysez vos performances avec des rapports détaillés et des graphiques clairs.',
      ),
      _FeatureData(
        Icons.notifications_outlined,
        'Notifications',
        'Recevez des alertes sur les stocks bas, les échéances et les ventes importantes.',
      ),
      _FeatureData(
        Icons.shield_outlined,
        'Sécurité',
        'Vos données sont protégées par un chiffrement de niveau bancaire.',
      ),
    ];

    return Container(
      key: _featuresKey,
      color: Colors.transparent,
      padding: EdgeInsets.symmetric(
        vertical: _isMobile ? 48 : 80,
        horizontal: _isMobile ? 16 : 32,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: _maxWidth),
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: AppColors.primary.withOpacity(0.08),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Text(
                  'FONCTIONNALITÉS',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primary,
                    letterSpacing: 0.8,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Tout ce dont vous avez besoin',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: _isMobile ? 26 : 36,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
            shadows: const [Shadow(color: Color(0x77000000), blurRadius: 7)],
                  letterSpacing: -0.3,
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: 520,
                child: Text(
                  'Une suite complète d\'outils pour gérer chaque aspect de votre boutique.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 16,
                    color: Colors.white.withOpacity(0.85),
            shadows: const [Shadow(color: Color(0x77000000), blurRadius: 7)],
                    height: 1.5,
                  ),
                ),
              ),
              const SizedBox(height: 48),
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: _isMobile ? 1 : (_isTablet ? 2 : 3),
                  mainAxisSpacing: 20,
                  crossAxisSpacing: 20,
                  childAspectRatio: _isMobile ? 2.2 : 1.6,
                ),
                itemCount: features.length,
                itemBuilder: (context, i) {
                  final f = features[i];
                  return _buildFeatureCard(f.icon, f.title, f.description);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFeatureCard(IconData icon, String title, String description) {
    return Container(
      padding: EdgeInsets.all(_isMobile ? 16 : 24),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border, width: 0.5),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.03),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  AppColors.primary.withOpacity(0.1),
                  AppColors.secondary.withOpacity(0.1),
                ],
              ),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, size: 20, color: AppColors.primary),
          ),
          const SizedBox(height: 12),
          Text(
            title,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            description,
            style: TextStyle(
              fontSize: 13,
              color: AppColors.textSecondary,
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }

  // ─── USER SOLUTIONS ───────────────────────────────────────────────────────

  Widget _buildUserSolutions() {
    final plans = [
      _PlanDisplay(
        type: PlanType.soloStandard,
        icon: Icons.storefront_outlined,
        color: AppColors.primary,
        accroche:
            'L\'essentiel pour structurer votre inventaire, gérer vos clients et suivre vos ventes.',
        description:
            'Idéal pour les petits commerces indépendants, boutiques et petits snacks qui souhaitent organiser leur stock et obtenir une vue claire sur leurs performances financières sans complexité.',
        features: [
          'Gestion des produits, catégories et menus',
          'Suivi du stock en temps réel (marchandises, ingrédients, boissons)',
          'Fichier et historique clients',
          'Rapports d\'activité et de ventes détaillés',
        ],
        examples: [
          'Boutique de vêtements, cosmétiques ou mini-alimentation : suivi des articles en rayon et alertes de réapprovisionnement.',
          'Fast-food ou glacier : gestion de l\'inventaire des produits frais et des boissons en réserve.',
        ],
      ),
      _PlanDisplay(
        type: PlanType.soloPro,
        icon: Icons.point_of_sale_outlined,
        color: const Color(0xFF10B981),
        accroche:
            'Encaissez au comptoir, gérez les devis et imprimez les factures de livraison à la volée !',
        description:
            'Conçu pour les commerces et restaurants très actifs nécessitant un système d\'encaissement rapide (POS) avec émission immédiate de devis et impression de factures/tickets.',
        features: [
          'Tout le contenu du plan Solo Standard',
          'Point de vente (POS) tactile et rapide',
          'Facturation, devis et tickets de caisse',
          'Historique complet des ventes et commandes',
          'Impression directe tickets/factures (thermiques A5/80mm, Bluetooth/USB)',
        ],
        examples: [
          'Supérette, quincaillerie ou magasin d\'électronique : encaissement rapide avec impression de factures d\'achat.',
          'Restaurant & service de livraison : la facture est générée et imprimée pour que le livreur l\'emporte et encaisse chez le client.',
        ],
      ),
      _PlanDisplay(
        type: PlanType.soloProDb,
        icon: Icons.cloud_done_outlined,
        color: const Color(0xFFF97316),
        accroche:
            'Centralisez vos données dans le cloud et supervisez votre caissier/secrétaire à distance.',
        description:
            'Idéal pour les propriétaires qui confient la caisse ou la gestion quotidienne à un(e) employé(e) tout en gardant un contrôle total à distance et en temps réel grâce à la synchronisation cloud.',
        features: [
          'Tout le contenu du plan Solo Pro',
          'Base de données en ligne synchronisée en temps réel (Cloud)',
          'Gestion avancée des rôles (Secrétaire/Caissier vs Surveillant/Gérant)',
          'Inclus : 1 accès Secrétaire/Caissier + 1 accès Surveillant/Gérant',
        ],
        examples: [
          'Grande boutique ou dépôt : le secrétaire enregistre les ventes et imprime les factures pendant que le promoteur contrôle la caisse sur son smartphone.',
          'Restaurant gastronomique ou pizzeria : la caissière saisit les commandes et le gérant supervise à distance le chiffre d\'affaires et les écarts de caisse.',
        ],
      ),
      _PlanDisplay(
        type: PlanType.soloProMulti,
        icon: Icons.apartment_outlined,
        color: const Color(0xFF8B5CF6),
        recommended: true,
        accroche:
            'La solution globale pour piloter un réseau de boutiques ou une chaîne de restaurants.',
        description:
            'La formule ultime pour les entreprises disposant de plusieurs points de vente ou d\'une grande équipe. Pilotez l\'ensemble de vos établissements depuis un tableau de bord unique.',
        features: [
          'Tout le contenu du plan Solo Pro + DB',
          'Gestion multi-boutiques / multi-restaurants',
          'Accès multi-secrétaires, multi-caissiers et multi-surveillants',
          'Inclus : jusqu\'à 4 accès Secrétaires/Caissiers + Surveillants',
        ],
        examples: [
          'Réseau de magasins ou grossiste : gestion centralisée des stocks et factures de 3 boutiques réparties en ville.',
          'Enseigne de restauration multi-sites : suivi des ventes et des stocks sur plusieurs succursales ou points relais.',
        ],
      ),
    ];

    return Container(
      key: _pricingKey,
      color: Colors.transparent,
      padding: EdgeInsets.symmetric(
        vertical: _isMobile ? 48 : 80,
        horizontal: _isMobile ? 16 : 32,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: _maxWidth),
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: AppColors.primary.withOpacity(0.08),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Text(
                  'TARIFS',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primary,
                    letterSpacing: 0.8,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Nos formules d\'abonnement',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: _isMobile ? 26 : 36,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
            shadows: const [Shadow(color: Color(0x77000000), blurRadius: 7)],
                  letterSpacing: -0.3,
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: 560,
                child: Text(
                  'Des offres adaptées à votre activité, sans engagement. '
                  'Commencez par 14 jours gratuits.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 16,
                    color: Colors.white.withOpacity(0.85),
            shadows: const [Shadow(color: Color(0x77000000), blurRadius: 7)],
                    height: 1.5,
                  ),
                ),
              ),
              const SizedBox(height: 48),
              LayoutBuilder(
                builder: (context, constraints) {
                  final cols = constraints.maxWidth >= 1000
                      ? 4
                      : (constraints.maxWidth >= 620 ? 2 : 1);
                  const spacing = 16.0;
                  final cardWidth =
                      (constraints.maxWidth - spacing * (cols - 1)) / cols;
                  return Wrap(
                    spacing: spacing,
                    runSpacing: spacing,
                    children: plans
                        .map(
                          (p) => SizedBox(
                            width: cardWidth,
                            child: _buildSolutionCard(p),
                          ),
                        )
                        .toList(),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSolutionCard(_PlanDisplay data) {
    final plan = SubscriptionPlan.fromType(data.type);
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: data.recommended ? data.color : AppColors.border,
          width: data.recommended ? 1.6 : 0.5,
        ),
        boxShadow: [
          BoxShadow(
            color: data.recommended
                ? data.color.withOpacity(0.12)
                : Colors.black.withOpacity(0.03),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: data.color.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(data.icon, size: 22, color: data.color),
              ),
              const Spacer(),
              if (data.recommended)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: data.color,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Text(
                    'RECOMMANDÉ',
                    style: TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                      letterSpacing: 0.5,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            plan.name,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Flexible(
                child: Text(
                  plan.formattedFee,
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: data.color,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              const Padding(
                padding: EdgeInsets.only(bottom: 3),
                child: Text(
                  '/mois',
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          const Text(
            '14 jours d\'essai gratuit',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: AppColors.success,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            data.accroche,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimary,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            data.description,
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.textSecondary,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 16),
          const Divider(height: 1),
          const SizedBox(height: 14),
          const Text(
            'Inclus :',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 8),
          ...data.features.map(
            (f) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.check_circle, size: 16, color: data.color),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      f,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.textPrimary,
                        height: 1.35,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          const Text(
            'Exemples :',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 8),
          ...data.examples.map(
            (e) => Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 5),
                    child: Container(
                      width: 4,
                      height: 4,
                      decoration: BoxDecoration(
                        color: data.color,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      e,
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.textSecondary,
                        height: 1.35,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const ConfigurationScreen(),
                  ),
                );
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: data.color,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              child: const Text(
                'Choisir ce plan',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ─── DOWNLOAD APP ──────────────────────────────────────────────────────────

  Widget _buildDownloadApp() {
    return Container(
      key: _downloadKey,
      width: double.infinity,
      color: Colors.transparent,
      padding: EdgeInsets.symmetric(
        vertical: _isMobile ? 48 : 72,
        horizontal: _isMobile ? 16 : 32,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: _maxWidth),
          child: _isDesktop
              ? Row(
                  children: [
                    Expanded(child: _buildDownloadInfo()),
                    const SizedBox(width: 64),
                    Expanded(child: _buildDownloadPhone()),
                  ],
                )
              : Column(
                  children: [
                    _buildDownloadPhone(),
                    const SizedBox(height: 40),
                    _buildDownloadInfo(),
                  ],
                ),
        ),
      ),
    );
  }

  Widget _buildDownloadInfo() {
    return Column(
      crossAxisAlignment:
          _isDesktop ? CrossAxisAlignment.start : CrossAxisAlignment.center,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: AppColors.primary.withOpacity(0.08),
            borderRadius: BorderRadius.circular(20),
          ),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.smartphone, size: 16, color: AppColors.primary),
              SizedBox(width: 6),
              Text(
                'Application Android & iPhone',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppColors.primary,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        Text(
          'Gérez votre boutique\n depuis votre téléphone',
          textAlign: _isDesktop ? TextAlign.left : TextAlign.center,
          style: TextStyle(
            fontSize: _isMobile ? 26 : 34,
            fontWeight: FontWeight.w800,
            color: Colors.white,
            shadows: const [Shadow(color: Color(0x77000000), blurRadius: 7)],
            letterSpacing: -0.3,
            height: 1.2,
          ),
        ),
        const SizedBox(height: 16),
        Text(
          'Disponible sur Android et iPhone. Gérez vos ventes, stocks et clients\nen déplacement, même sans connexion.',
          textAlign: _isDesktop ? TextAlign.left : TextAlign.center,
          style: TextStyle(
            fontSize: 16,
            color: Colors.white.withOpacity(0.85),
            shadows: const [Shadow(color: Color(0x77000000), blurRadius: 7)],
            height: 1.6,
          ),
        ),
        const SizedBox(height: 32),
        Wrap(
          alignment: _isDesktop ? WrapAlignment.start : WrapAlignment.center,
          spacing: 16,
          runSpacing: 12,
          children: [
            _buildPlayStoreBadge(),
            _buildDownloadButton(
              icon: Icons.phone_iphone,
              label: 'Version iPhone',
              primary: true,
              onTap: _showIphoneDialog,
            ),
            _buildDownloadButton(
              icon: Icons.info_outline,
              label: 'En savoir plus',
              primary: false,
              onTap: () => _scrollToSection(_aboutKey),
            ),
          ],
        ),
        const SizedBox(height: 24),
        Row(
          mainAxisAlignment:
              _isDesktop ? MainAxisAlignment.start : MainAxisAlignment.center,
          children: [
            _buildDownloadFeature(Icons.check_circle, 'Gratuit'),
            const SizedBox(width: 20),
            _buildDownloadFeature(Icons.check_circle, 'Sans publicité'),
            const SizedBox(width: 20),
            _buildDownloadFeature(Icons.check_circle, 'Mise à jour auto'),
          ],
        ),
        const SizedBox(height: 12),
        Text(
          'Version $appVersion',
          textAlign: _isDesktop ? TextAlign.left : TextAlign.center,
          style: TextStyle(
            fontSize: 13,
            color: Colors.white.withOpacity(0.7),
            shadows: const [Shadow(color: Color(0x77000000), blurRadius: 7)],
          ),
        ),
      ],
    );
  }

  Widget _buildDownloadFeature(IconData icon, String text) {
    return Row(
      children: [
        Icon(icon, size: 16, color: AppColors.success),
        const SizedBox(width: 6),
        Text(
          text,
          style: TextStyle(
            fontSize: 13,
            color: Colors.white.withOpacity(0.85),
            shadows: const [Shadow(color: Color(0x77000000), blurRadius: 7)],
          ),
        ),
      ],
    );
  }

  /// Badge « Disponible sur Google Play » : ouvre la fiche Play Store.
  Widget _buildPlayStoreBadge() {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: () => _openExternal(_playStoreUrl),
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 8, 20, 8),
          decoration: BoxDecoration(
            color: Colors.black,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFFA6A6A6), width: 1),
            boxShadow: const [
              BoxShadow(color: Color(0x33000000), blurRadius: 12, offset: Offset(0, 4)),
            ],
          ),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(width: 24, height: 27, child: CustomPaint(painter: _PlayLogoPainter())),
              SizedBox(width: 10),
              Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'DISPONIBLE SUR',
                    style: TextStyle(fontSize: 10, letterSpacing: 0.6, color: Colors.white, height: 1.1),
                  ),
                  Text(
                    'Google Play',
                    style: TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                      height: 1.15,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDownloadButton({
    required IconData icon,
    required String label,
    required bool primary,
    required VoidCallback onTap,
  }) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          decoration: BoxDecoration(
            color: primary ? AppColors.primary : AppColors.card,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: primary ? AppColors.primary : AppColors.border,
              width: 1.5,
            ),
            boxShadow: primary
                ? [
                    BoxShadow(
                      color: AppColors.primary.withOpacity(0.25),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 20,
                color: primary ? Colors.white : AppColors.primary,
              ),
              const SizedBox(width: 8),
              Text(
                label,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: primary ? Colors.white : AppColors.primary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDownloadPhone() {
    return Center(
      child: Container(
        width: 240,
        height: 480,
        decoration: BoxDecoration(
          color: AppColors.textPrimary,
          borderRadius: BorderRadius.circular(32),
          border: Border.all(color: AppColors.border, width: 2),
          boxShadow: [
            BoxShadow(
              color: AppColors.primary.withOpacity(0.15),
              blurRadius: 40,
              offset: const Offset(0, 20),
            ),
          ],
        ),
        child: Stack(
          children: [
            Positioned(
              top: 8,
              left: 0,
              right: 0,
              child: Center(
                child: Container(
                  width: 80,
                  height: 24,
                  decoration: BoxDecoration(
                    color: AppColors.darkBackground,
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
            Positioned(
              top: 40,
              left: 12,
              right: 12,
              bottom: 12,
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [AppColors.primary, AppColors.dark],
                  ),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _buildLogoBox(size: 72, radius: 18),
                    const SizedBox(height: 16),
                    const Text(
                      'Gest-Boutique',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.2),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Text(
                        'Bientôt disponible',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// L'IPA n'est pas signée par Apple : on explique comment l'installer et on
  /// propose aussi l'app web (fonctionne sur tous les iPhone, sans installation).
  void _showIphoneDialog() {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.phone_iphone, color: AppColors.primary),
            SizedBox(width: 8),
            Text('Version iPhone'),
          ],
        ),
        content: const SingleChildScrollView(
          child: Text(
            'Option 1 — Le plus simple (tous les iPhone) :\n'
            '1. Ouvrez gest-boutique.com/app dans Safari\n'
            '2. Touchez « Partager » puis « Sur l\'écran d\'accueil »\n'
            'L\'application s\'ouvre alors comme une vraie app.\n\n'
            'Option 2 — Fichier iPhone (IPA) :\n'
            'Ce fichier n\'est pas publié sur l\'App Store. Il s\'installe '
            'depuis un ordinateur avec Sideloadly ou AltStore et votre '
            'identifiant Apple (à réinstaller tous les 7 jours avec un '
            'identifiant gratuit).',
            style: TextStyle(height: 1.5),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Fermer'),
          ),
          ElevatedButton.icon(
            onPressed: () {
              Navigator.pop(ctx);
              _openDownload(_ipaPath);
            },
            icon: const Icon(Icons.download_rounded),
            label: const Text('Télécharger l\'IPA'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _openDownload(String path) => _openExternal(_downloadUrl(path));

  Future<void> _openExternal(String url) async {
    final uri = Uri.parse(url);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Impossible de lancer le téléchargement.'),
            backgroundColor: AppColors.error,
          ),
        );
      }
    }
  }

  // ─── CTA BANNER ───────────────────────────────────────────────────────────

  Widget _buildCtaBanner() {
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.primary, AppColors.secondary],
        ),
      ),
      padding: EdgeInsets.symmetric(
        vertical: _isMobile ? 48 : 72,
        horizontal: _isMobile ? 16 : 32,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: _maxWidth),
          child: Column(
            children: [
              Text(
                'Prêt à simplifier votre gestion ?',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: _isMobile ? 26 : 38,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
            shadows: const [Shadow(color: Color(0x77000000), blurRadius: 7)],
                  letterSpacing: -0.3,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Rejoignez des milliers de commerçants qui font confiance à Gest-Boutique.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 16,
                  color: Colors.white.withOpacity(0.85),
            shadows: const [Shadow(color: Color(0x77000000), blurRadius: 7)],
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 32),
              ElevatedButton.icon(
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => const ConfigurationScreen()),
                  );
                },
                icon: const Icon(Icons.person_add_outlined, size: 18),
                label: const Text(
                  'Créer mon compte',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: AppColors.primary,
                  padding: EdgeInsets.symmetric(
                    horizontal: _isMobile ? 28 : 36,
                    vertical: 18,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  elevation: 0,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'Gratuit pendant 14 jours • Sans engagement',
                style: TextStyle(
                  fontSize: 14,
                  color: Colors.white.withOpacity(0.75),
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ─── BENEFITS ─────────────────────────────────────────────────────────────

  Widget _buildBenefits() {
    final items = [
      _BenefitData(Icons.bolt_outlined, 'Installation rapide',
          'Mise en place en moins de 5 minutes'),
      _BenefitData(Icons.handshake_outlined, 'Accompagnement',
          'Une équipe dédiée pour vous aider'),
      _BenefitData(Icons.system_update_outlined, 'Mises à jour',
          'Nouvelles fonctionnalités chaque mois'),
      _BenefitData(Icons.devices_outlined, 'Accessible partout',
          'Sur ordinateur, tablette et mobile'),
    ];

    return Container(
      key: _aboutKey,
      color: Colors.transparent,
      padding: EdgeInsets.symmetric(
        vertical: _isMobile ? 40 : 64,
        horizontal: _isMobile ? 16 : 32,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: _maxWidth),
          child: _isMobile
              ? Wrap(
                  spacing: 24,
                  runSpacing: 24,
                  alignment: WrapAlignment.center,
                  children:
                      items.map((item) => _buildBenefitItem(item)).toList(),
                )
              : Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children:
                      items.map((item) => _buildBenefitItem(item)).toList(),
                ),
        ),
      ),
    );
  }

  Widget _buildBenefitItem(_BenefitData data) {
    return SizedBox(
      width: _isMobile ? double.infinity : 220,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  AppColors.primary.withOpacity(0.1),
                  AppColors.secondary.withOpacity(0.1),
                ],
              ),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(data.icon, size: 22, color: AppColors.primary),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  data.title,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  data.subtitle,
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.white.withOpacity(0.85),
            shadows: const [Shadow(color: Color(0x77000000), blurRadius: 7)],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ─── FOOTER ───────────────────────────────────────────────────────────────

  Widget _buildFooter() {
    return Container(
      color: AppColors.darkBackground,
      padding: EdgeInsets.symmetric(
        vertical: _isMobile ? 40 : 56,
        horizontal: _isMobile ? 16 : 32,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: _maxWidth),
          child: Column(
            children: [
              _isDesktop
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(flex: 2, child: _buildFooterBrand()),
                        Expanded(
                            child: _buildFooterColumn('Produit', [
                          'Fonctionnalités',
                          'Tarifs',
                          'Intégrations',
                          'API',
                        ])),
                        Expanded(
                            child: _buildFooterColumn('Ressources', [
                          'Documentation',
                          'Blog',
                          'Tutoriels',
                          'Communauté',
                        ])),
                        Expanded(
                            child: _buildFooterColumn('Société', [
                          'À propos',
                          'Contact',
                          'Carrières',
                          'Politique de confidentialité',
                          'Conditions d\'utilisation',
                        ], onTaps: _legalFooterTaps())),
                        Expanded(child: _buildFooterNewsletter()),
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildFooterBrand(),
                        const SizedBox(height: 32),
                        _buildFooterColumn('Produit', [
                          'Fonctionnalités',
                          'Tarifs',
                          'Intégrations',
                          'API',
                        ]),
                        const SizedBox(height: 24),
                        _buildFooterColumn('Ressources', [
                          'Documentation',
                          'Blog',
                          'Tutoriels',
                          'Communauté',
                        ]),
                        const SizedBox(height: 24),
                        _buildFooterColumn('Société', [
                          'À propos',
                          'Contact',
                          'Carrières',
                          'Politique de confidentialité',
                          'Conditions d\'utilisation',
                        ], onTaps: _legalFooterTaps()),
                        const SizedBox(height: 24),
                        _buildFooterNewsletter(),
                      ],
                    ),
              const SizedBox(height: 40),
              Divider(color: Colors.white.withOpacity(0.1), height: 1),
              const SizedBox(height: 24),
              _isDesktop
                  ? Row(
                      children: [
                        Text(
                          '© 2026 Gest-Boutique. Tous droits réservés.',
                          style: TextStyle(
                            fontSize: 13,
                            color: Colors.white.withOpacity(0.5),
                          ),
                        ),
                        const Spacer(),
                        _buildSocialIcon(Icons.language),
                        const SizedBox(width: 12),
                        _buildSocialIcon(Icons.facebook, url: 'https://www.facebook.com/profile.php?id=61594368814496'),
                        const SizedBox(width: 12),
                        _buildSocialIcon(Icons.chat_bubble_outline),
                      ],
                    )
                  : Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            _buildSocialIcon(Icons.language),
                            const SizedBox(width: 12),
                            _buildSocialIcon(Icons.facebook, url: 'https://www.facebook.com/profile.php?id=61594368814496'),
                            const SizedBox(width: 12),
                            _buildSocialIcon(Icons.chat_bubble_outline),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Text(
                          '© 2026 Gest-Boutique. Tous droits réservés.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13,
                            color: Colors.white.withOpacity(0.5),
                          ),
                        ),
                      ],
                    ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFooterBrand() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildLogoBox(size: 36, radius: 10),
            const SizedBox(width: 10),
            const Text(
              'Gest-Boutique',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: Colors.white,
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        SizedBox(
          width: 280,
          child: Text(
            'La solution complète pour gérer votre boutique. Ventes, stocks, clients et finances, tout est centralisé.',
            style: TextStyle(
              fontSize: 14,
              color: Colors.white.withOpacity(0.6),
              height: 1.6,
            ),
          ),
        ),
      ],
    );
  }

  Map<String, VoidCallback> _legalFooterTaps() {
    return {
      'Politique de confidentialité': () => _openLegal(const PrivacyPolicyScreen()),
      'Conditions d\'utilisation': () => _openLegal(const TermsScreen()),
    };
  }

  void _openLegal(Widget screen) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => screen),
    );
  }

  Widget _buildFooterColumn(String title, List<String> items,
      {Map<String, VoidCallback>? onTaps}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 16),
        ...items.map(
          (item) => Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                onTap: onTaps?[item] ?? () {},
                child: Text(
                  item,
                  style: TextStyle(
                    fontSize: 14,
                    color: Colors.white.withOpacity(0.55),
                    fontWeight: FontWeight.w400,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildFooterNewsletter() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Newsletter',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 12),
        Text(
          'Recevez nos dernières actualités et conseils.',
          style: TextStyle(
            fontSize: 14,
            color: Colors.white.withOpacity(0.55),
          ),
        ),
        const SizedBox(height: 16),
        Container(
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.08),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  style: const TextStyle(color: Colors.white, fontSize: 14),
                  decoration: InputDecoration(
                    hintText: 'Votre email',
                    hintStyle: TextStyle(
                      color: Colors.white.withOpacity(0.4),
                      fontSize: 14,
                    ),
                    border: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                  ),
                ),
              ),
              Container(
                margin: const EdgeInsets.all(4),
                child: ElevatedButton(
                  onPressed: () {},
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    elevation: 0,
                  ),
                  child: const Icon(Icons.arrow_forward, size: 18),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSocialIcon(IconData icon, {String? url}) {
    return GestureDetector(
      onTap: url == null
          ? null
          : () async {
              final uri = Uri.parse(url);
              if (await canLaunchUrl(uri)) {
                await launchUrl(uri, mode: LaunchMode.externalApplication);
              }
            },
      child: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.08),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(icon, size: 18, color: Colors.white.withOpacity(0.6)),
      ),
    );
  }
}

// ─── DATA CLASSES ───────────────────────────────────────────────────────────

class _FeatureData {
  final IconData icon;
  final String title;
  final String description;
  _FeatureData(this.icon, this.title, this.description);
}

class _PlanDisplay {
  final PlanType type;
  final IconData icon;
  final Color color;
  final String accroche;
  final String description;
  final List<String> features;
  final List<String> examples;
  final bool recommended;

  _PlanDisplay({
    required this.type,
    required this.icon,
    required this.color,
    required this.accroche,
    required this.description,
    required this.features,
    required this.examples,
    this.recommended = false,
  });
}

class _BenefitData {
  final IconData icon;
  final String title;
  final String subtitle;
  _BenefitData(this.icon, this.title, this.subtitle);
}

class _SidebarItem {
  final IconData icon;
  final String label;
  final bool active;
  _SidebarItem(this.icon, this.label, this.active);
}

class _StatItem {
  final String value;
  final String label;
  _StatItem(this.value, this.label);
}

/// Logo « Play » (triangle aux couleurs de Google Play).
class _PlayLogoPainter extends CustomPainter {
  const _PlayLogoPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final top = Offset.zero, bottom = Offset(0, h), tip = Offset(w, h / 2);
    final mid = Offset(w * 0.55, h / 2);
    final up = Offset(w * 0.78, h * 0.37), down = Offset(w * 0.78, h * 0.63);
    void tri(List<Offset> pts, Color color) {
      final path = Path()..moveTo(pts[0].dx, pts[0].dy);
      for (final p in pts.skip(1)) {
        path.lineTo(p.dx, p.dy);
      }
      canvas.drawPath(path..close(), Paint()..color = color);
    }

    tri([top, bottom, mid], const Color(0xFF00C3FF)); // bleu
    tri([top, mid, up], const Color(0xFF00E676)); // vert
    tri([bottom, mid, down], const Color(0xFFFF3D4D)); // rouge
    tri([mid, up, tip, down], const Color(0xFFFFC400)); // jaune
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
