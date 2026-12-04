import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import '../../theme/app_colors.dart';
import '../../widgets/data_table_widget.dart';
import '../../widgets/glassmorphism.dart';
import '../../providers/product_provider.dart';
import '../../providers/auth_provider.dart';
import '../../models/product.dart';
import 'product_form_screen.dart';
import '../../utils/responsive.dart';

class ProductsScreen extends StatelessWidget {
  const ProductsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<ProductProvider>();
    final auth = context.read<AuthProvider>();
    final canManage = auth.isLoggedIn ? auth.hasPermission('products') : true;
    final isWide = MediaQuery.of(context).size.width >= 768;
    final theme = Theme.of(context);
    final onSurface = theme.colorScheme.onSurface;
    final onSurfaceDim = onSurface.withValues(alpha: 0.6);

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: context.responsivePadding,
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Produits',
                        style: Theme.of(context).textTheme.displaySmall,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${provider.products.length} produits enregistrés',
                        style: Theme.of(context).textTheme.bodyLarge,
                      ),
                    ],
                  ),
                ),
                if (canManage) ...[
                  IconButton(
                    icon: Icon(Icons.sync_rounded, size: context.iconMd),
                    color: onSurfaceDim,
                    tooltip: 'Rafraîchir',
                    onPressed: () => context.read<ProductProvider>().refreshFromCloud(),
                  ),
                  ElevatedButton.icon(
                    onPressed: () => _showForm(context),
                    icon: Icon(Icons.add_rounded, size: context.iconSm),
                    label: const Text('Nouveau produit'),
                  ),
                ],
              ],
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(
              context.horizontalPadding.left,
              4,
              context.horizontalPadding.right,
              0,
            ),
            child: _buildSearchField(context),
          ),
          const SizedBox(height: 8),
          Padding(
            padding: context.horizontalPadding,
            child: _buildStatsRow(provider, context),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: provider.isLoading
                ? const Center(child: CircularProgressIndicator())
                : provider.products.isEmpty
                ? _buildEmptyState(context)
                : provider.filteredProducts.isEmpty
                    ? _buildNoResult(context)
                    : _buildProductList(context, provider, isWide, canManage),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchField(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return TextField(
      onChanged: (v) => context.read<ProductProvider>().setSearchQuery(v),
      style: TextStyle(fontSize: context.fontSizeMd, color: theme.colorScheme.onSurface),
      decoration: InputDecoration(
        hintText: 'Rechercher un produit (nom ou code-barres)…',
        hintStyle: TextStyle(fontSize: context.fontSizeMd),
        prefixIcon: const Icon(Icons.search_rounded, size: 20),
        suffixIcon: context.watch<ProductProvider>().searchQuery.isEmpty
            ? null
            : IconButton(
                icon: const Icon(Icons.clear_rounded, size: 18),
                onPressed: () => context.read<ProductProvider>().setSearchQuery(''),
              ),
        isDense: true,
        filled: true,
        fillColor: isDark
            ? const Color(0xFF1E1E36).withValues(alpha: 0.85)
            : Colors.white,
        contentPadding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: isDark ? const Color(0xFF2A2A45) : AppColors.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: isDark ? const Color(0xFF2A2A45) : AppColors.border),
        ),
      ),
    );
  }

  Widget _buildNoResult(BuildContext context) {
    final theme = Theme.of(context);
    final onSurfaceDim = theme.colorScheme.onSurface.withValues(alpha: 0.6);
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.search_off_rounded, size: 48, color: onSurfaceDim.withValues(alpha: 0.4)),
          const SizedBox(height: 12),
          Text(
            'Aucun produit trouvé',
            style: TextStyle(
              fontSize: context.fontSizeLg,
              fontWeight: FontWeight.w600,
              color: theme.colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Essayez un autre nom ou code-barres',
            style: TextStyle(fontSize: context.fontSizeMd, color: onSurfaceDim),
          ),
        ],
      ),
    );
  }

  Widget _buildStatsRow(ProductProvider provider, BuildContext context) {
    return Wrap(
      spacing: context.isMobile ? 6 : 12,
      runSpacing: context.isMobile ? 6 : 12,
      children: [
        _statChip(
          Icons.inventory_2_rounded,
          '${provider.products.length}',
          'Total',
          context: context,
        ),
        _statChip(
          Icons.warning_amber_rounded,
          '${provider.lowStockCount}',
          'Stock bas',
          color: AppColors.warning,
          context: context,
        ),
        _statChip(
          Icons.block_rounded,
          '${provider.outOfStockCount}',
          'Rupture',
          color: AppColors.error,
          context: context,
        ),
        _statChip(
          Icons.account_balance_wallet_rounded,
          NumberFormat.currency(
            locale: 'fr',
            symbol: 'FCFA',
            decimalDigits: 0,
          ).format(provider.totalCapital),
          'Capital',
          isCompact: false,
          context: context,
        ),
      ],
    );
  }

  Widget _statChip(
    IconData icon,
    String value,
    String label, {
    Color color = AppColors.primary,
    bool isCompact = true,
    required BuildContext context,
  }) {
    final theme = Theme.of(context);
    final onSurface = theme.colorScheme.onSurface;
    final onSurfaceDim = onSurface.withValues(alpha: 0.6);
    final isDark = theme.brightness == Brightness.dark;
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: context.isMobile ? 8 : 12,
        vertical: context.isMobile ? 6 : 8,
      ),
      decoration: BoxDecoration(
        color: isDark
            ? const Color(0xFF1E1E36).withValues(alpha: 0.85)
            : Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isDark ? const Color(0xFF2A2A45) : AppColors.border,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: context.iconSm, color: color),
          const SizedBox(width: 6),
          Text(
            value,
            style: TextStyle(
              fontSize: isCompact ? context.fontSizeMd : context.fontSizeSm,
              fontWeight: FontWeight.w600,
              color: onSurface,
            ),
          ),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(fontSize: context.fontSizeSm, color: onSurfaceDim),
          ),
        ],
      ),
    );
  }

  Widget _buildProductList(
    BuildContext context,
    ProductProvider provider,
    bool isWide,
    bool canManage,
  ) {
    final theme = Theme.of(context);
    final onSurface = theme.colorScheme.onSurface;
    final onSurfaceDim = onSurface.withValues(alpha: 0.6);
    if (isWide) {
      return Padding(
        padding: context.horizontalPadding,
        child: SingleChildScrollView(
          child: DataTableWidget(
          columns: [
            AppDataColumn(label: 'Produit', flex: 3),
            AppDataColumn(label: 'Prix', flex: 2),
            AppDataColumn(label: 'Stock', flex: 2),
            AppDataColumn(label: 'Capital', flex: 2),
            AppDataColumn(label: '', flex: 1),
          ],
          rows: provider.filteredProducts.map((product) {
            return AppDataRow(
              cells: [
                Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(
                        Icons.inventory_2_rounded,
                        size: context.iconMd,
                        color: AppColors.primary,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          product.name,
                          style: TextStyle(
                            fontSize: context.fontSizeMd,
                            fontWeight: FontWeight.w500,
                            color: onSurface,
                          ),
                        ),
                        if (product.barcode != null)
                          Text(
                            product.barcode!,
                            style: TextStyle(
                              fontSize: context.fontSizeSm,
                              color: onSurfaceDim,
                            ),
                          ),
                        if (product.packagesCount != null && product.packagesCount! > 0)
                          Text(
                            '${product.packagesCount} unités/balle',
                            style: TextStyle(
                              fontSize: 11,
                              color: AppColors.success,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
                Text(
                  NumberFormat.currency(
                    locale: 'fr',
                    symbol: 'FCFA',
                    decimalDigits: 0,
                  ).format(product.price),
                  style: TextStyle(
                    fontSize: context.fontSizeMd,
                    fontWeight: FontWeight.w500,
                    color: onSurface,
                  ),
                ),
                Text(
                  '${product.stockQuantity.toStringAsFixed(0)} b (${(product.stockQuantity * (product.packagesCount ?? 1)).toStringAsFixed(0)} u)',
                  style: TextStyle(
                    fontSize: context.fontSizeMd,
                    fontWeight: FontWeight.w500,
                    color: product.minStock != null &&
                            product.stockQuantity <= product.minStock!
                        ? AppColors.error
                        : onSurface,
                  ),
                ),
                Text(
                  NumberFormat.currency(
                    locale: 'fr',
                    symbol: 'FCFA',
                    decimalDigits: 0,
                  ).format(provider.productCapital(product)),
                  style: TextStyle(
                    fontSize: context.fontSizeMd,
                    fontWeight: FontWeight.w600,
                    color: AppColors.primary,
                  ),
                ),
                if (canManage)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: Icon(Icons.edit_rounded, size: context.iconSm),
                        color: onSurfaceDim,
                        onPressed: () => _showForm(context, product: product),
                      ),
                      IconButton(
                        icon: Icon(Icons.delete_rounded, size: context.iconSm),
                        color: AppColors.error,
                        onPressed: () => _confirmDelete(context, product),
                      ),
                    ],
                  ),
              ],
            );
          }).toList(),
        ),
      ),
    );
    }

    return ListView.builder(
      padding: context.horizontalPadding,
      itemCount: provider.filteredProducts.length,
      itemBuilder: (context, index) {
        final product = provider.filteredProducts[index];
        return GlassCard(
          margin: const EdgeInsets.only(bottom: 8),
          glowColor: AppColors.primary,
          glowOpacity: 0.04,
          child: Row(
            children: [
              Container(
                width: context.isMobile ? 40 : 48,
                height: context.isMobile ? 40 : 48,
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.inventory_2_rounded,
                  size: context.iconMd,
                  color: AppColors.primary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      product.name,
                      style: TextStyle(
                        fontSize: context.fontSizeMd,
                        fontWeight: FontWeight.w500,
                        color: onSurface,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      NumberFormat.currency(
                        locale: 'fr',
                        symbol: 'FCFA',
                        decimalDigits: 0,
                      ).format(product.price),
                      style: TextStyle(
                        fontSize: context.fontSizeSm,
                        color: onSurfaceDim,
                      ),
                    ),
                    if (product.packagesCount != null && product.packagesCount! > 0) ...[
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          Icon(Icons.inventory_2_rounded, size: 12, color: AppColors.success),
                          const SizedBox(width: 4),
                          Text(
                            '${product.packagesCount} balles',
                            style: TextStyle(fontSize: 11, color: AppColors.success, fontWeight: FontWeight.w500),
                          ),
                          if (product.packageTiers.isNotEmpty) ...[
                            const SizedBox(width: 6),
                            Text(
                              '${product.packageTiers.length} palier(s)',
                              style: TextStyle(fontSize: 11, color: AppColors.success),
                            ),
                          ],
                        ],
                      ),
                    ],
                    if (product.fixedDiscount != null && product.fixedDiscount! > 0)
                      Text(
                        '-${NumberFormat.currency(locale: 'fr', symbol: '', decimalDigits: 0).format(product.fixedDiscount!)} FCFA remise',
                        style: TextStyle(fontSize: 11, color: AppColors.warning),
                      ),
                    const SizedBox(height: 4),
                    Text(
                      'Stock: ${product.stockQuantity.toStringAsFixed(0)} b (${(product.stockQuantity * (product.packagesCount ?? 1)).toStringAsFixed(0)} u)',
                      style: TextStyle(
                        fontSize: context.fontSizeSm,
                        color: product.minStock != null &&
                                product.stockQuantity <= product.minStock!
                            ? AppColors.error
                            : onSurfaceDim,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Capital: ${NumberFormat.currency(locale: 'fr', symbol: 'FCFA', decimalDigits: 0).format(provider.productCapital(product))}',
                      style: TextStyle(
                        fontSize: context.fontSizeSm,
                        fontWeight: FontWeight.w600,
                        color: AppColors.primary,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              if (canManage) ...[
                IconButton(
                  icon: Icon(Icons.edit_rounded, size: context.iconSm),
                  color: onSurfaceDim,
                  onPressed: () => _showForm(context, product: product),
                ),
                IconButton(
                  icon: Icon(Icons.delete_rounded, size: context.iconSm),
                  color: AppColors.error,
                  onPressed: () => _confirmDelete(context, product),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildEmptyState(BuildContext context) {
    final theme = Theme.of(context);
    final onSurface = theme.colorScheme.onSurface;
    final onSurfaceDim = onSurface.withValues(alpha: 0.6);
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.inventory_2_rounded,
            size: context.isMobile ? 48 : 64,
            color: onSurfaceDim.withValues(alpha: 0.3),
          ),
          SizedBox(height: context.isMobile ? 12 : 16),
          Text(
            'Aucun produit',
            style: TextStyle(
              fontSize: context.fontSizeLg,
              fontWeight: FontWeight.w600,
              color: onSurface,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Ajoutez votre premier produit pour commencer',
            style: TextStyle(fontSize: context.fontSizeMd, color: onSurfaceDim),
          ),
          const SizedBox(height: 24),
          ElevatedButton.icon(
            onPressed: () => _showForm(context),
            icon: const Icon(Icons.add_rounded),
            label: const Text('Ajouter un produit'),
          ),
        ],
      ),
    );
  }

  void _confirmDelete(BuildContext context, Product product) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Supprimer le produit'),
        content: Text('Supprimer "${product.name}" ?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Annuler'),
          ),
          TextButton(
            onPressed: () {
              context.read<ProductProvider>().deleteProduct(product.id);
              Navigator.pop(ctx);
            },
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );
  }

  void _showForm(BuildContext context, {Product? product}) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => ProductFormScreen(product: product),
      ),
    );
  }
}
