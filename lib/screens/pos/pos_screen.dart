import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import '../../theme/app_colors.dart';
import '../../providers/product_provider.dart';
import '../../providers/pos_provider.dart';
import '../../providers/client_provider.dart';
import '../../providers/order_provider.dart';
import '../../providers/auth_provider.dart';
import '../../providers/settings_provider.dart';
import '../../models/order.dart';
import '../../models/product.dart';
import '../../utils/constants.dart';
import '../../utils/responsive.dart';
import '../../utils/print_utils.dart';
import '../../utils/thermal_ticket_utils.dart';
import 'product_card.dart';

final nf = NumberFormat.currency(locale: 'fr', symbol: 'FCFA', decimalDigits: 0);

class PosScreen extends StatefulWidget {
  const PosScreen({super.key});

  @override
  State<PosScreen> createState() => _PosScreenState();
}

class _PosScreenState extends State<PosScreen> {
  bool _cartOpen = false;

  void _handleProductOption(PosProvider posProvider, Product product, ProductOptionResult result) {
    switch (result.option) {
      case ProductOption.detail:
        posProvider.addToCart(product, sellByPackage: false);
        break;
      case ProductOption.package:
        posProvider.addToCart(product, sellByPackage: true);
        break;
      case ProductOption.packageTier:
        if (result.tierQuantity != null) {
          posProvider.addToCartDetailTier(
            product,
            result.tierQuantity!,
            tierFixedPrice: result.tierPrice,
          );
        }
        break;
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.read<ProductProvider>().setSearchQuery('');
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final productProvider = context.watch<ProductProvider>();
    final posProvider = context.watch<PosProvider>();
    final w = MediaQuery.of(context).size.width;
    final isDesktop = w >= Constants.tabletBreakpoint;
    final isTablet = w >= Constants.mobileBreakpoint && !isDesktop;
    final isMobile = !isDesktop && !isTablet;
    final isLandscape = context.isLandscape;
    final theme = Theme.of(context);
    final onSurface = theme.colorScheme.onSurface;
    final onSurfaceDim = onSurface.withValues(alpha: 0.6);
    final isDark = theme.brightness == Brightness.dark;

    final crossAxisCount = isDesktop ? 4 : (isTablet ? 3 : (isMobile && isLandscape ? 3 : 2));

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: isMobile
          ? _buildMobileLayout(
              context, theme, onSurface, onSurfaceDim, isDark,
              productProvider, posProvider, crossAxisCount,
              isLandscape: isLandscape,
            )
          : _buildDesktopLayout(
              context, theme, onSurface, onSurfaceDim, isDark,
              productProvider, posProvider, crossAxisCount,
              isTablet: isTablet,
            ),
    );
  }

  Widget _buildMobileLayout(
    BuildContext context,
    ThemeData theme,
    Color onSurface,
    Color onSurfaceDim,
    bool isDark,
    ProductProvider productProvider,
    PosProvider posProvider,
    int crossAxisCount, {
    bool isLandscape = false,
  }) {
    final cardAspect = isLandscape ? 0.75 : 0.6;
    final bottomPadding = isLandscape ? 8.0 : 80.0;

    return Stack(
      children: [
        Column(
          children: [
            _buildMobileHeader(context, theme, onSurface, onSurfaceDim, posProvider, isLandscape: isLandscape),
            Expanded(
              child: GridView.builder(
                padding: EdgeInsets.fromLTRB(10, isLandscape ? 4 : 6, 10, bottomPadding),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: crossAxisCount,
                  crossAxisSpacing: isLandscape ? 6 : 8,
                  mainAxisSpacing: isLandscape ? 6 : 8,
                  childAspectRatio: cardAspect,
                ),
                itemCount: productProvider.filteredProducts.length,
                itemBuilder: (context, index) {
                  final product = productProvider.filteredProducts[index];
                  return ProductCard(
                    product: product,
                    onOptionSelected: (result) => _handleProductOption(posProvider, product, result),
                  );
                },
              ),
            ),
          ],
        ),
        if (_cartOpen) _buildMobileCartOverlay(context, theme, onSurface, onSurfaceDim, isDark, posProvider, isLandscape: isLandscape),
        if (!_cartOpen) _buildFloatingCartButton(context, posProvider),
      ],
    );
  }

  Widget _buildMobileHeader(
    BuildContext context,
    ThemeData theme,
    Color onSurface,
    Color onSurfaceDim,
    PosProvider posProvider, {
    bool isLandscape = false,
  }) {
    return Container(
      padding: EdgeInsets.fromLTRB(12, isLandscape ? 4 : 10, 12, isLandscape ? 4 : 8),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        border: Border(bottom: BorderSide(color: theme.dividerColor)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Container(
                  height: isLandscape ? 34 : 40,
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surface,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: theme.dividerColor.withValues(alpha: 0.3)),
                  ),
                  child: TextField(
                    style: TextStyle(fontSize: isLandscape ? 12 : 14, color: onSurface),
                    decoration: InputDecoration(
                      hintText: 'Rechercher...',
                      hintStyle: TextStyle(color: onSurfaceDim, fontSize: isLandscape ? 11 : 13),
                      prefixIcon: Icon(Icons.search_rounded, size: isLandscape ? 16 : 18, color: onSurfaceDim),
                      border: InputBorder.none,
                      contentPadding: EdgeInsets.symmetric(vertical: isLandscape ? 6 : 10),
                    ),
                    onChanged: (v) => context.read<ProductProvider>().setSearchQuery(v),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              _buildCartBadge(context, posProvider, compact: true),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCartBadge(BuildContext context, PosProvider posProvider, {bool compact = false}) {
    return GestureDetector(
      onTap: () => setState(() => _cartOpen = !_cartOpen),
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: compact ? 10 : 14, vertical: compact ? 8 : 10),
        decoration: BoxDecoration(
          gradient: LinearGradient(colors: [AppColors.primary, AppColors.dark]),
          borderRadius: BorderRadius.circular(10),
          boxShadow: [BoxShadow(color: AppColors.primary.withValues(alpha: 0.3), blurRadius: 6, offset: const Offset(0, 2))],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.shopping_cart_rounded, color: Colors.white, size: compact ? 18 : 20),
            if (posProvider.cartCount > 0) ...[
              const SizedBox(width: 6),
              Text(
                '${posProvider.cartCount}',
                style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: compact ? 13 : 14),
              ),
              const SizedBox(width: 4),
              Text(
                NumberFormat.currency(locale: 'fr', symbol: '', decimalDigits: 0).format(posProvider.subtotal),
                style: TextStyle(color: Colors.white70, fontSize: compact ? 11 : 12),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildFloatingCartButton(BuildContext context, PosProvider posProvider) {
    return Positioned(
      right: 16,
      bottom: 16,
      child: GestureDetector(
        onTap: () => setState(() => _cartOpen = true),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: [AppColors.primary, AppColors.dark]),
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(color: AppColors.primary.withValues(alpha: 0.4), blurRadius: 12, offset: const Offset(0, 4)),
            ],
          ),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Icon(Icons.shopping_cart_rounded, color: Colors.white, size: 26),
              if (posProvider.cartCount > 0)
                Positioned(
                  top: -6,
                  right: -6,
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: const BoxDecoration(color: Colors.red, shape: BoxShape.circle),
                    child: Text(
                      '${posProvider.cartCount}',
                      style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMobileCartOverlay(
    BuildContext context,
    ThemeData theme,
    Color onSurface,
    Color onSurfaceDim,
    bool isDark,
    PosProvider posProvider, {
    bool isLandscape = false,
  }) {
    if (isLandscape) {
      return Positioned.fill(
        child: GestureDetector(
          onTap: () => setState(() => _cartOpen = false),
          child: Container(
            color: Colors.black54,
            child: Align(
              alignment: Alignment.centerRight,
              child: GestureDetector(
                onTap: () {},
                child: Container(
                  width: MediaQuery.of(context).size.width * 0.5,
                  height: double.infinity,
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surface,
                    borderRadius: const BorderRadius.horizontal(left: Radius.circular(16)),
                    boxShadow: [BoxShadow(color: Colors.black26, blurRadius: 16)],
                  ),
                  child: Column(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                        decoration: BoxDecoration(
                          border: Border(bottom: BorderSide(color: theme.dividerColor)),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.shopping_cart_rounded, size: 18, color: onSurface),
                            const SizedBox(width: 6),
                            Text('Panier', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: onSurface)),
                            const Spacer(),
                            Text('${posProvider.cartCount} article(s)', style: TextStyle(fontSize: 11, color: onSurfaceDim)),
                            if (posProvider.cart.isNotEmpty) ...[
                              const SizedBox(width: 8),
                              InkWell(onTap: () => posProvider.clearCart(), child: Text('Vider', style: TextStyle(fontSize: 11, color: AppColors.error))),
                            ],
                            const SizedBox(width: 4),
                            IconButton(
                              onPressed: () => setState(() => _cartOpen = false),
                              icon: Icon(Icons.close_rounded, size: 18, color: onSurfaceDim),
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: posProvider.cart.isEmpty
                            ? Center(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.add_shopping_cart_rounded, size: 32, color: onSurfaceDim.withValues(alpha: 0.3)),
                                    const SizedBox(height: 6),
                                    Text('Panier vide', style: TextStyle(fontSize: 12, color: onSurfaceDim)),
                                  ],
                                ),
                              )
                            : ListView.builder(
                                padding: const EdgeInsets.all(8),
                                itemCount: posProvider.cart.length,
                                itemBuilder: (context, index) => _buildCompactCartItem(context, theme, onSurface, onSurfaceDim, isDark, posProvider, index),
                              ),
                      ),
                      _buildCartFooter(context, theme, onSurface, onSurfaceDim, posProvider),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Positioned.fill(
      child: GestureDetector(
        onTap: () => setState(() => _cartOpen = false),
        child: Container(
          color: Colors.black54,
          child: Align(
            alignment: Alignment.bottomCenter,
            child: GestureDetector(
              onTap: () {},
              child: Container(
                height: MediaQuery.of(context).size.height * 0.65,
                decoration: BoxDecoration(
                  color: theme.colorScheme.surface,
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
                  boxShadow: [BoxShadow(color: Colors.black26, blurRadius: 16)],
                ),
                child: Column(
                  children: [
                    Container(
                      margin: const EdgeInsets.only(top: 8),
                      width: 36,
                      height: 4,
                      decoration: BoxDecoration(
                        color: theme.dividerColor,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      decoration: BoxDecoration(
                        border: Border(bottom: BorderSide(color: theme.dividerColor)),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.shopping_cart_rounded, size: 20, color: onSurface),
                          const SizedBox(width: 8),
                          Text(
                            'Panier',
                            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: onSurface),
                          ),
                          const Spacer(),
                          Text(
                            '${posProvider.cartCount} article(s)',
                            style: TextStyle(fontSize: 13, color: onSurfaceDim),
                          ),
                          if (posProvider.cart.isNotEmpty) ...[
                            const SizedBox(width: 12),
                            InkWell(
                              onTap: () => posProvider.clearCart(),
                              child: Text('Vider', style: TextStyle(fontSize: 13, color: AppColors.error)),
                            ),
                          ],
                          const SizedBox(width: 8),
                          IconButton(
                            onPressed: () => setState(() => _cartOpen = false),
                            icon: Icon(Icons.close_rounded, size: 22, color: onSurfaceDim),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: posProvider.cart.isEmpty
                          ? Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.add_shopping_cart_rounded, size: 40, color: onSurfaceDim.withValues(alpha: 0.3)),
                                  const SizedBox(height: 8),
                                  Text('Panier vide', style: TextStyle(fontSize: 14, color: onSurfaceDim)),
                                ],
                              ),
                            )
                          : ListView.builder(
                              padding: const EdgeInsets.all(10),
                              itemCount: posProvider.cart.length,
                              itemBuilder: (context, index) => _buildCompactCartItem(context, theme, onSurface, onSurfaceDim, isDark, posProvider, index),
                            ),
                    ),
                    _buildCartFooter(context, theme, onSurface, onSurfaceDim, posProvider),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCompactCartItem(
    BuildContext context,
    ThemeData theme,
    Color onSurface,
    Color onSurfaceDim,
    bool isDark,
    PosProvider posProvider,
    int index,
  ) {
    final item = posProvider.cart[index];

    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF16162A) : AppColors.background,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.product.name,
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: onSurface),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: item.sellByPackage
                                ? AppColors.success.withValues(alpha: 0.15)
                                : AppColors.primary.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            item.modeLabel,
                            style: TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.w600,
                              color: item.sellByPackage ? AppColors.success : AppColors.primary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          item.priceInfo,
                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.success),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          '${posProvider.availableBales(item.product, excludeIndex: index)} b / ${posProvider.availableStock(item.product, excludeIndex: index)} u',
                          style: TextStyle(fontSize: 9, color: onSurfaceDim),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (item.sellByPackage)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _buildQtyButton(
                      icon: Icons.remove_rounded,
                      color: theme.dividerColor,
                      iconColor: onSurface,
                      onTap: () => posProvider.updateQuantity(index, item.quantity - 1),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Text('${item.quantity}', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: onSurface)),
                    ),
                    _buildQtyButton(
                      icon: Icons.add_rounded,
                      color: AppColors.primary,
                      iconColor: Colors.white,
                      onTap: () => posProvider.updateQuantity(index, item.quantity + 1),
                    ),
                  ],
                )
              else
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Text('${item.quantity}', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: onSurface)),
                ),
              const SizedBox(width: 6),
              InkWell(
                onTap: () => posProvider.removeFromCart(index),
                child: Icon(Icons.close_rounded, size: 16, color: AppColors.error.withValues(alpha: 0.7)),
              ),
            ],
          ),
          if (item.sellByPackage &&
              item.product.manualDiscountMax != null &&
              item.product.manualDiscountMax! > 0) ...[
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Row(
                children: [
                  Text(
                    'Remise:',
                    style: TextStyle(fontSize: 11, color: onSurfaceDim),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: TextField(
                      keyboardType: TextInputType.number,
                      style: TextStyle(fontSize: 12, color: onSurface),
                      decoration: InputDecoration(
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(6),
                          borderSide: BorderSide(color: theme.dividerColor),
                        ),
                        hintText: '0',
                      ),
                      onChanged: (v) {
                        final val = double.tryParse(v);
                        if (val != null) posProvider.setManualDiscount(index, val);
                      },
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'max ${NumberFormat.currency(locale: 'fr', symbol: '', decimalDigits: 0).format(item.product.manualDiscountMax!)}',
                    style: TextStyle(fontSize: 10, color: onSurfaceDim),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildQtyButton({required IconData icon, required Color color, required Color iconColor, required VoidCallback onTap}) {
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(4)),
        child: Icon(icon, size: 14, color: iconColor),
      ),
    );
  }

  Widget _buildDesktopLayout(
    BuildContext context,
    ThemeData theme,
    Color onSurface,
    Color onSurfaceDim,
    bool isDark,
    ProductProvider productProvider,
    PosProvider posProvider,
    int crossAxisCount, {
    bool isTablet = false,
  }) {
    return Row(
      children: [
        Expanded(
          flex: isTablet ? 2 : 3,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(isTablet ? 12 : 16, 12, isTablet ? 12 : 16, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Point de vente',
                      style: Theme.of(context).textTheme.displaySmall?.copyWith(
                        fontSize: isTablet ? 20 : null,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      style: TextStyle(fontSize: isTablet ? 13 : 14, color: onSurface),
                      decoration: InputDecoration(
                        hintText: 'Rechercher un produit...',
                        hintStyle: TextStyle(fontSize: isTablet ? 12 : 13),
                        prefixIcon: Icon(Icons.search_rounded, size: isTablet ? 18 : 20, color: onSurfaceDim),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(color: theme.dividerColor),
                        ),
                        filled: true,
                        fillColor: theme.colorScheme.surface,
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: isTablet ? 8 : 10,
                        ),
                      ),
                      onChanged: (v) => productProvider.setSearchQuery(v),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: GridView.builder(
                  padding: EdgeInsets.all(isTablet ? 8 : 16),
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: crossAxisCount,
                    crossAxisSpacing: isTablet ? 8 : 14,
                    mainAxisSpacing: isTablet ? 8 : 14,
                    childAspectRatio: isTablet ? 0.65 : 0.75,
                  ),
                  itemCount: productProvider.filteredProducts.length,
                  itemBuilder: (context, index) {
                    final product = productProvider.filteredProducts[index];
                    return ProductCard(
                      product: product,
                      onOptionSelected: (result) => _handleProductOption(posProvider, product, result),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
        SizedBox(
          width: isTablet ? 280 : 340,
          child: _buildCartPanel(context, theme, onSurface, onSurfaceDim, isDark, posProvider),
        ),
      ],
    );
  }

  Widget _buildCartPanel(
    BuildContext context,
    ThemeData theme,
    Color onSurface,
    Color onSurfaceDim,
    bool isDark,
    PosProvider posProvider,
  ) {
    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        border: Border(
          left: BorderSide(color: theme.dividerColor),
          top: BorderSide(color: theme.dividerColor),
        ),
      ),
      child: Column(
        children: [
          Container(
            padding: context.responsivePadding,
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: theme.dividerColor)),
            ),
            child: Row(
              children: [
                Icon(Icons.shopping_cart_rounded, size: context.iconMd, color: onSurface),
                const SizedBox(width: 8),
                Text(
                  'Panier',
                  style: TextStyle(fontSize: context.fontSizeLg, fontWeight: FontWeight.w600, color: onSurface),
                ),
                const Spacer(),
                Text(
                  '${posProvider.cartCount} article(s)',
                  style: TextStyle(fontSize: context.fontSizeSm, color: onSurfaceDim),
                ),
                if (posProvider.cart.isNotEmpty) ...[
                  const SizedBox(width: 8),
                  InkWell(
                    onTap: () => posProvider.clearCart(),
                    child: Text('Vider', style: TextStyle(fontSize: context.fontSizeSm, color: AppColors.error)),
                  ),
                ],
              ],
            ),
          ),
          Expanded(
            child: posProvider.cart.isEmpty
                ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.add_shopping_cart_rounded, size: context.iconLg, color: onSurfaceDim.withValues(alpha: 0.3)),
                        const SizedBox(height: 12),
                        Text('Panier vide', style: TextStyle(fontSize: context.fontSizeMd, color: onSurfaceDim)),
                      ],
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.all(12),
                    itemCount: posProvider.cart.length,
                    itemBuilder: (context, index) {
                      final item = posProvider.cart[index];
                      final maxManual = item.product.manualDiscountMax;
                      return Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: isDark ? const Color(0xFF16162A) : AppColors.background,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    item.product.name,
                                    style: TextStyle(fontSize: context.fontSizeMd, fontWeight: FontWeight.w500, color: onSurface),
                                  ),
                                ),
                                InkWell(
                                  onTap: () => posProvider.removeFromCart(index),
                                  child: Icon(Icons.close_rounded, size: context.iconSm, color: AppColors.error),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Row(
                              children: [
                                GestureDetector(
                                  onTap: () => posProvider.toggleSellMode(index),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: item.sellByPackage
                                          ? AppColors.success.withValues(alpha: 0.15)
                                          : AppColors.primary.withValues(alpha: 0.15),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: Text(
                                      item.modeLabel,
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w600,
                                        color: item.sellByPackage ? AppColors.success : AppColors.primary,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    item.priceInfo,
                                    style: TextStyle(fontSize: context.fontSizeSm, fontWeight: FontWeight.w600, color: AppColors.success),
                                  ),
                                ),
                                if (item.sellByPackage)
                                  Row(
                                    children: [
                                      InkWell(
                                        onTap: () => posProvider.updateQuantity(index, item.quantity - 1),
                                        child: Container(
                                          padding: const EdgeInsets.all(4),
                                          decoration: BoxDecoration(color: theme.dividerColor, borderRadius: BorderRadius.circular(4)),
                                          child: Icon(Icons.remove_rounded, size: context.iconSm, color: onSurface),
                                        ),
                                      ),
                                      Padding(
                                        padding: const EdgeInsets.symmetric(horizontal: 12),
                                        child: Text('${item.quantity}', style: TextStyle(fontSize: context.fontSizeMd, fontWeight: FontWeight.w600, color: onSurface)),
                                      ),
                                      InkWell(
                                        onTap: () => posProvider.updateQuantity(index, item.quantity + 1),
                                        child: Container(
                                          padding: const EdgeInsets.all(4),
                                          decoration: BoxDecoration(color: AppColors.primary, borderRadius: BorderRadius.circular(4)),
                                          child: Icon(Icons.add_rounded, size: context.iconSm, color: Colors.white),
                                        ),
                                      ),
                                    ],
                                  )
                                else
                                  Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: 12),
                                    child: Text('${item.quantity}', style: TextStyle(fontSize: context.fontSizeMd, fontWeight: FontWeight.w600, color: onSurface)),
                                  ),
                              ],
                            ),
                            if (item.sellByPackage && maxManual != null && maxManual > 0)
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Row(
                                  children: [
                                    Text('Remise:', style: TextStyle(fontSize: 10, color: onSurfaceDim)),
                                    const SizedBox(width: 4),
                                    SizedBox(
                                      width: 70,
                                      height: 28,
                                      child: TextField(
                                        keyboardType: TextInputType.number,
                                        style: TextStyle(fontSize: 11, color: onSurface),
                                        decoration: InputDecoration(
                                          isDense: true,
                                          contentPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(4), borderSide: BorderSide(color: theme.dividerColor)),
                                          hintText: '0',
                                        ),
                                        onChanged: (v) {
                                          final val = double.tryParse(v);
                                          if (val != null) posProvider.setManualDiscount(index, val);
                                        },
                                      ),
                                    ),
                                    Text(
                                      ' max ${NumberFormat.currency(locale: 'fr', symbol: '', decimalDigits: 0).format(maxManual)}',
                                      style: TextStyle(fontSize: 10, color: onSurfaceDim),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
          _buildCartFooter(context, theme, onSurface, onSurfaceDim, posProvider),
        ],
      ),
    );
  }

  Widget _buildCartFooter(
    BuildContext context,
    ThemeData theme,
    Color onSurface,
    Color onSurfaceDim,
    PosProvider posProvider,
  ) {
    return Container(
      padding: context.responsivePadding,
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: theme.dividerColor)),
      ),
      child: Column(
        children: [
          if (posProvider.totalDiscount > 0) ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Sous-total', style: TextStyle(fontSize: context.fontSizeSm, color: onSurfaceDim)),
                Text(
                  NumberFormat.currency(locale: 'fr', symbol: 'FCFA', decimalDigits: 0).format(posProvider.totalBeforeDiscount),
                  style: TextStyle(fontSize: context.fontSizeSm, color: onSurfaceDim),
                ),
              ],
            ),
            if (posProvider.totalAutoDiscount > 0)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Remise auto', style: TextStyle(fontSize: context.fontSizeSm, color: AppColors.success)),
                    Text(
                      '-${NumberFormat.currency(locale: 'fr', symbol: 'FCFA', decimalDigits: 0).format(posProvider.totalAutoDiscount)}',
                      style: TextStyle(fontSize: context.fontSizeSm, color: AppColors.success),
                    ),
                  ],
                ),
              ),
            if (posProvider.totalFixedDiscount > 0)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Remise fixe', style: TextStyle(fontSize: context.fontSizeSm, color: AppColors.primary)),
                    Text(
                      '-${NumberFormat.currency(locale: 'fr', symbol: 'FCFA', decimalDigits: 0).format(posProvider.totalFixedDiscount)}',
                      style: TextStyle(fontSize: context.fontSizeSm, color: AppColors.primary),
                    ),
                  ],
                ),
              ),
            if (posProvider.totalTierDiscount > 0)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Remise palier', style: TextStyle(fontSize: context.fontSizeSm, color: AppColors.success)),
                    Text(
                      '-${NumberFormat.currency(locale: 'fr', symbol: 'FCFA', decimalDigits: 0).format(posProvider.totalTierDiscount)}',
                      style: TextStyle(fontSize: context.fontSizeSm, color: AppColors.success),
                    ),
                  ],
                ),
              ),
            if (posProvider.totalManualDiscount > 0)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Remise manuelle', style: TextStyle(fontSize: context.fontSizeSm, color: AppColors.warning)),
                    Text(
                      '-${NumberFormat.currency(locale: 'fr', symbol: 'FCFA', decimalDigits: 0).format(posProvider.totalManualDiscount)}',
                      style: TextStyle(fontSize: context.fontSizeSm, color: AppColors.warning),
                    ),
                  ],
                ),
              ),
            const Divider(height: 12),
          ],
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Total', style: TextStyle(fontSize: context.fontSizeLg, color: onSurfaceDim)),
              Text(
                NumberFormat.currency(locale: 'fr', symbol: 'FCFA', decimalDigits: 0).format(posProvider.subtotal),
                style: TextStyle(fontSize: context.fontSizeXl, fontWeight: FontWeight.bold, color: onSurface),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: posProvider.cart.isEmpty ? null : () => _checkout(context),
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: Text('Payer', style: TextStyle(fontSize: context.fontSizeLg)),
            ),
          ),
        ],
      ),
    );
  }

  void _showPostSaleDialog(
    BuildContext context,
    Order order,
    String companyName, {
    String? logoBase64,
  }) {
    final settings = context.read<SettingsProvider>();

    if (settings.autoPrint) {
      _printBasedOnType(context, settings, order, companyName, logoBase64: logoBase64);
    }

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Vente enregistrée'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
            Row(
              children: [
                Icon(Icons.check_circle_rounded, color: AppColors.success, size: context.iconLg),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        order.orderNumber,
                        style: TextStyle(fontSize: context.fontSizeLg, fontWeight: FontWeight.w600, color: Theme.of(context).colorScheme.onSurface),
                      ),
                      if (order.customerName != null && order.customerName!.isNotEmpty)
                        Text(
                          order.customerName!,
                          style: TextStyle(fontSize: context.fontSizeSm, color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6)),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            const Divider(height: 1),
            const SizedBox(height: 8),
            ...order.items.map(
              (item) => Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 3,
                      child: Text(
                        item.productName,
                        style: TextStyle(fontSize: context.fontSizeSm),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Expanded(
                      flex: 1,
                      child: Text(
                        '${_qtyLabel(item.quantity)} × ${nf.format(item.unitPrice)}',
                        textAlign: TextAlign.right,
                        style: TextStyle(fontSize: context.fontSizeSm),
                      ),
                    ),
                    Expanded(
                      flex: 1,
                      child: Text(
                        nf.format(item.totalPrice),
                        textAlign: TextAlign.right,
                        style: TextStyle(fontSize: context.fontSizeSm, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            const Divider(height: 1),
            const SizedBox(height: 8),
            _factureRow('Total', nf.format(order.total), bold: true),
            if (order.amountPaid > 0)
              _factureRow('Montant payé', nf.format(order.amountPaid)),
            _factureRow(
              order.amountDue > 0
                  ? 'Reste à payer'
                  : (order.amountPaid > order.total ? 'Avance / crédit' : 'Payé en totalité'),
              order.amountDue > 0
                  ? nf.format(order.amountDue)
                  : (order.amountPaid > order.total ? nf.format(order.amountPaid - order.total) : nf.format(0)),
              amountDue: order.amountDue,
            ),
             const SizedBox(height: 8),
           ],
         ),
       ),
       actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx, rootNavigator: true).pop(),
            child: const Text('Fermer'),
          ),
          if (settings.invoiceType == InvoiceType.ticket58 || settings.invoiceType == InvoiceType.ticket80) ...[
            OutlinedButton.icon(
              onPressed: () async {
                try {
                  final success = await ThermalTicketUtils.printThermalTicket(
                    order,
                    companyName,
                    width: settings.ticketWidth,
                    comment: settings.ticketComment,
                    macAddress: settings.printerMacAddress,
                  );
                  if (ctx.mounted) {
                    ScaffoldMessenger.of(ctx).showSnackBar(
                      SnackBar(
                        content: Text(success ? 'Ticket envoyé' : 'Connexion imprimante échouée'),
                        backgroundColor: success ? AppColors.success : AppColors.error,
                      ),
                    );
                  }
                } catch (_) {
                  if (ctx.mounted) {
                    ScaffoldMessenger.of(ctx).showSnackBar(
                      const SnackBar(content: Text('Erreur d\'impression'), backgroundColor: AppColors.error),
                    );
                  }
                }
              },
              icon: Icon(Icons.bluetooth_rounded, size: context.iconSm),
              label: const Text('Ticket BT'),
            ),
            const SizedBox(width: 4),
            OutlinedButton.icon(
              onPressed: () async {
                try {
                  await ThermalTicketUtils.printTicketPdf(
                    order,
                    companyName,
                    width: settings.ticketWidth,
                    comment: settings.ticketComment,
                  );
                } catch (_) {
                  if (ctx.mounted) {
                    ScaffoldMessenger.of(ctx).showSnackBar(
                      const SnackBar(content: Text('Erreur d\'impression'), backgroundColor: AppColors.error),
                    );
                  }
                }
              },
              icon: Icon(Icons.receipt_rounded, size: context.iconSm),
              label: const Text('Ticket PDF'),
            ),
            const SizedBox(width: 4),
            OutlinedButton.icon(
              onPressed: () async {
                try {
                  final success = await ThermalTicketUtils.printThermalDeliveryNote(
                    order,
                    companyName,
                    width: settings.ticketWidth,
                    comment: settings.ticketComment,
                    macAddress: settings.printerMacAddress,
                  );
                  if (ctx.mounted) {
                    ScaffoldMessenger.of(ctx).showSnackBar(
                      SnackBar(
                        content: Text(success ? 'Bon de livraison envoyé' : 'Connexion imprimante échouée'),
                        backgroundColor: success ? AppColors.success : AppColors.error,
                      ),
                    );
                  }
                } catch (_) {
                  if (ctx.mounted) {
                    ScaffoldMessenger.of(ctx).showSnackBar(
                      const SnackBar(content: Text('Erreur d\'impression'), backgroundColor: AppColors.error),
                    );
                  }
                }
              },
              icon: Icon(Icons.local_shipping_rounded, size: context.iconSm),
              label: const Text('Livraison BT'),
            ),
            const SizedBox(width: 4),
            OutlinedButton.icon(
              onPressed: () async {
                try {
                  await ThermalTicketUtils.printDeliveryNotePdf(
                    order,
                    companyName,
                    width: settings.ticketWidth,
                    comment: settings.ticketComment,
                  );
                } catch (_) {
                  if (ctx.mounted) {
                    ScaffoldMessenger.of(ctx).showSnackBar(
                      const SnackBar(content: Text('Erreur d\'impression'), backgroundColor: AppColors.error),
                    );
                  }
                }
              },
              icon: Icon(Icons.local_shipping_rounded, size: context.iconSm),
              label: const Text('Livraison PDF'),
            ),
          ],
          if (settings.invoiceType == InvoiceType.factureA4) ...[
             ElevatedButton.icon(
               onPressed: () async {
                 try {
                   await printInvoice(order, companyName, logoBase64: logoBase64, comment: settings.ticketComment);
                 } catch (e) {
                   if (context.mounted) {
                     ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Erreur impression: $e'), backgroundColor: AppColors.error));
                   }
                 }
               },
               icon: Icon(Icons.description_rounded, size: context.iconSm),
               label: const Text('Facture A5'),
             ),
            const SizedBox(width: 4),
             ElevatedButton.icon(
               onPressed: () async {
                 try {
                   await printDeliveryNote(order, companyName, logoBase64: logoBase64, comment: settings.ticketComment);
                 } catch (e) {
                   if (context.mounted) {
                     ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Erreur impression: $e'), backgroundColor: AppColors.error));
                   }
                 }
               },
               icon: Icon(Icons.local_shipping_rounded, size: context.iconSm),
               label: const Text('Bon de livraison'),
             ),
          ],
        ],
      ),
    );
  }

  Future<void> _printBasedOnType(
    BuildContext context,
    SettingsProvider settings,
    Order order,
    String companyName, {
    String? logoBase64,
  }) async {
    void notify(String msg, {required bool ok}) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(msg),
          backgroundColor: ok ? AppColors.success : AppColors.error,
        ),
      );
    }

    switch (settings.invoiceType) {
      case InvoiceType.ticket58:
      case InvoiceType.ticket80:
        final mac = settings.printerMacAddress;
        if (mac == null || mac.isEmpty) {
          notify('Aucune imprimante configurée : impression auto ignorée', ok: false);
          return;
        }
        final ok = await ThermalTicketUtils.printThermalTicket(
          order,
          companyName,
          width: settings.ticketWidth,
          comment: settings.ticketComment,
          macAddress: mac,
        ).catchError((_) => false);
        notify(
          ok ? 'Ticket envoyé à l\'imprimante' : 'Imprimante non connectée : ticket non imprimé',
          ok: ok,
        );
        break;
      case InvoiceType.factureA4:
        try {
          await printInvoice(
            order,
            companyName,
            logoBase64: logoBase64,
            comment: settings.ticketComment,
          );
        } catch (e) {
          notify('Erreur impression facture : $e', ok: false);
        }
        break;
    }
  }

  void _checkout(BuildContext context) {
    final clientProvider = context.read<ClientProvider>();
    final total = context.read<PosProvider>().subtotal;
    String? selectedName;
    int? selectedId;
    PaymentStatus payStatus = PaymentStatus.paid;
    final amountCtrl = TextEditingController(text: total.toStringAsFixed(0));

    double parseAmount(String text) {
      final cleaned = text.replaceAll(' ', '').replaceAll('\u00A0', '').replaceAll('FCFA', '').replaceAll(',', '.');
      return double.tryParse(cleaned) ?? 0;
    }

    final dialog = showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final showAmount = payStatus == PaymentStatus.partial;
          final entered = showAmount || payStatus == PaymentStatus.unpaid ? parseAmount(amountCtrl.text) : total;
          final rest = total - entered;
          return AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            title: const Text('Confirmer la vente'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Client (optionnel) :',
                    style: TextStyle(fontSize: context.fontSizeMd, color: Theme.of(ctx).colorScheme.onSurface.withValues(alpha: 0.6)),
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<int?>(
                    value: selectedId,
                    decoration: const InputDecoration(
                      hintText: 'Sélectionner un client',
                      border: OutlineInputBorder(),
                      contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    ),
                    isExpanded: true,
                    items: [
                      const DropdownMenuItem<int?>(value: null, child: Text('Aucun')),
                      ...clientProvider.clients.map(
                        (c) => DropdownMenuItem<int?>(value: c.id, child: Text(c.name, overflow: TextOverflow.ellipsis)),
                      ),
                    ],
                    onChanged: (v) {
                      setDialogState(() {
                        selectedId = v;
                        selectedName = null;
                        if (v != null) {
                          for (final c in clientProvider.clients) {
                            if (c.id == v) {
                              selectedName = c.name;
                              break;
                            }
                          }
                        }
                      });
                    },
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Montant total : ${nf.format(total)}',
                    style: TextStyle(fontSize: context.fontSizeMd, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Mode de paiement :',
                    style: TextStyle(fontSize: context.fontSizeMd, color: Theme.of(ctx).colorScheme.onSurface.withValues(alpha: 0.6)),
                  ),
                  const SizedBox(height: 8),
                  _paymentRadio(ctx, 'Payé intégralement', PaymentStatus.paid, payStatus, (s) { setDialogState(() { payStatus = s; amountCtrl.text = total.toStringAsFixed(0); }); }),
                  _paymentRadio(ctx, 'Paiement partiel', PaymentStatus.partial, payStatus, (s) { setDialogState(() { payStatus = s; }); }),
                  _paymentRadio(ctx, 'Non payé (dette)', PaymentStatus.unpaid, payStatus, (s) { setDialogState(() { payStatus = s; amountCtrl.text = '0'; }); }),
                  if (showAmount) ...[
                    const SizedBox(height: 12),
                    TextField(
                      controller: amountCtrl,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      onChanged: (_) => setDialogState(() {}),
                      decoration: InputDecoration(
                        labelText: 'Montant payé',
                        prefixText: 'FCFA ',
                        border: const OutlineInputBorder(),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  if (payStatus == PaymentStatus.paid)
                    Text('Payé en totalité', style: TextStyle(fontSize: context.fontSizeMd, color: AppColors.success))
                  else if (rest > 0)
                    Text(
                      'Reste à payer : ${nf.format(rest)} FCFA',
                      style: TextStyle(fontSize: context.fontSizeMd, fontWeight: FontWeight.w700, color: AppColors.error),
                    )
                  else if (rest < 0)
                    Text(
                      'Avance / crédit client : ${nf.format(-rest)} FCFA',
                      style: TextStyle(fontSize: context.fontSizeMd, fontWeight: FontWeight.w700, color: AppColors.success),
                    )
                  else
                    Text('Soldé', style: TextStyle(fontSize: context.fontSizeMd, color: AppColors.success)),
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Annuler')),
              ElevatedButton(
                onPressed: () {
                  double paid = total;
                  if (payStatus == PaymentStatus.partial) {
                    paid = parseAmount(amountCtrl.text);
                    if (paid <= 0) {
                      ScaffoldMessenger.of(ctx).showSnackBar(
                        const SnackBar(content: Text('Saisissez un montant valide'), backgroundColor: AppColors.error),
                      );
                      return;
                    }
                    if (paid > total) {
                      ScaffoldMessenger.of(ctx).showSnackBar(
                        SnackBar(content: Text('Le montant payé ne peut pas dépasser ${nf.format(total)} FCFA'), backgroundColor: AppColors.error),
                      );
                      return;
                    }
                    if (paid >= total) payStatus = PaymentStatus.paid;
                  } else if (payStatus == PaymentStatus.unpaid) {
                    paid = 0;
                  }
                  if (ctx.mounted) Navigator.pop(ctx);
                  if (context.mounted) {
                    _showSalePreview(
                      context,
                      customerName: selectedName,
                      customerId: selectedId,
                      payStatus: payStatus,
                      paid: paid,
                    );
                  }
                },
                child: const Text('Continuer'),
              ),
            ],
          );
        },
      ),
    );
    dialog.then((_) => amountCtrl.dispose());
  }

  String _qtyLabel(double qty) {
    return qty == qty.roundToDouble() ? qty.toStringAsFixed(0) : qty.toStringAsFixed(2);
  }

  Future<void> _showSalePreview(
    BuildContext context, {
    required String? customerName,
    required int? customerId,
    required PaymentStatus payStatus,
    required double paid,
  }) async {
    final posProvider = context.read<PosProvider>();
    final cartItems = List<CartItem>.from(posProvider.cart);
    final total = posProvider.subtotal;
    final rest = total - paid;
    final clientProvider = context.read<ClientProvider>();
    final auth = context.read<AuthProvider>();
    final orderProvider = context.read<OrderProvider>();
    final settings = context.read<SettingsProvider>();

    final statusLabel = switch (payStatus) {
      PaymentStatus.paid => 'Payé intégralement',
      PaymentStatus.partial => 'Paiement partiel',
      PaymentStatus.unpaid => 'Non payé (dette)',
      PaymentStatus.deposit => 'Avance / Dépôt',
    };

    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Aperçu de la facture'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (customerName != null && customerName.isNotEmpty)
                _factureRow('Client', customerName),
              const SizedBox(height: 8),
              const Divider(height: 1),
              const SizedBox(height: 8),
              ...cartItems.map(
                (item) {
                  final balesSold = item.sellByPackage
                      ? (item.tierBaleCount != null
                          ? (item.tierBaleCount! * item.quantity).toDouble()
                          : item.quantity.toDouble())
                      : item.quantity.toDouble();
                  final unitPrice = balesSold > 0 ? item.totalPrice / balesSold : 0;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          flex: 3,
                          child: Text(
                            item.product.name,
                            style: TextStyle(fontSize: context.fontSizeSm),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        Expanded(
                          flex: 1,
                          child: Text(
                            '${_qtyLabel(balesSold)} × ${nf.format(unitPrice)}',
                            textAlign: TextAlign.right,
                            style: TextStyle(fontSize: context.fontSizeSm),
                          ),
                        ),
                        Expanded(
                          flex: 1,
                          child: Text(
                            nf.format(item.totalPrice),
                            textAlign: TextAlign.right,
                            style: TextStyle(fontSize: context.fontSizeSm, fontWeight: FontWeight.w600),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
              const SizedBox(height: 8),
              const Divider(height: 1),
              const SizedBox(height: 8),
              _factureRow('Montant total', nf.format(total), bold: true),
              _factureRow('Montant payé', nf.format(paid)),
              _factureRow(
                rest > 0
                    ? 'Reste à payer'
                    : (paid > total ? 'Avance / crédit' : 'Payé en totalité'),
                rest > 0 ? nf.format(rest) : nf.format(paid > total ? paid - total : 0),
                amountDue: rest,
              ),
              const SizedBox(height: 8),
              Text(
                'Mode de paiement : $statusLabel',
                style: TextStyle(
                  fontSize: context.fontSizeSm,
                  color: Theme.of(ctx).colorScheme.onSurface.withValues(alpha: 0.6),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx, rootNavigator: true).pop(),
            child: const Text('Annuler'),
          ),
          ElevatedButton(
            onPressed: () async {
              try {
                await posProvider.checkout(
                  customerName: customerName,
                  customerId: customerId,
                  sellerName: auth.currentLogin.isNotEmpty ? auth.currentLogin : null,
                  paymentStatus: payStatus,
                  amountPaid: paid,
                  clientProvider: customerId != null ? clientProvider : null,
                );
                if (ctx.mounted) Navigator.of(ctx, rootNavigator: true).pop();
                if (context.mounted) {
                  final lastOrder = orderProvider.orders.isNotEmpty ? orderProvider.orders.first : null;
                  if (lastOrder != null) {
                    _showPostSaleDialog(context, lastOrder, settings.companyName, logoBase64: settings.logoBase64);
                  }
                }
              } catch (e) {
                if (ctx.mounted) {
                  ScaffoldMessenger.of(ctx).showSnackBar(
                    SnackBar(content: Text(e.toString()), backgroundColor: AppColors.error),
                  );
                }
              }
            },
            child: const Text('Valider'),
          ),
        ],
      ),
    );
  }

  Widget _factureRow(String label, String value, {bool bold = false, double? amountDue}) {
    final Color color;
    if (amountDue != null && amountDue > 0) {
      color = AppColors.error;
    } else if (amountDue != null && amountDue < 0) {
      color = AppColors.success;
    } else {
      color = Theme.of(context).colorScheme.onSurface;
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: context.fontSizeMd,
              fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
              color: amountDue != null ? color : Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: context.fontSizeMd,
              fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
              color: amountDue != null ? color : Theme.of(context).colorScheme.onSurface,
            ),
          ),
        ],
      ),
    );
  }

  Widget _paymentRadio(
    BuildContext ctx,
    String label,
    PaymentStatus thisStatus,
    PaymentStatus currentStatus,
    void Function(PaymentStatus) onSelect,
  ) {
    final selected = thisStatus == currentStatus;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: InkWell(
        onTap: () => onSelect(thisStatus),
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: selected ? AppColors.primary.withValues(alpha: 0.1) : null,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: selected ? AppColors.primary : Theme.of(ctx).dividerColor.withValues(alpha: 0.3),
            ),
          ),
          child: Row(
            children: [
              Icon(
                selected ? Icons.radio_button_checked_rounded : Icons.radio_button_unchecked_rounded,
                size: 18,
                color: selected ? AppColors.primary : Theme.of(ctx).colorScheme.onSurface.withValues(alpha: 0.5),
              ),
              const SizedBox(width: 10),
              Text(label, style: TextStyle(fontSize: context.fontSizeMd)),
            ],
          ),
        ),
      ),
    );
  }
}