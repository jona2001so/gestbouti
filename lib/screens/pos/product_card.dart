import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../theme/app_colors.dart';
import '../../utils/constants.dart';
import '../../widgets/glassmorphism.dart';
import '../../models/product.dart';

enum ProductOption { detail, package, packageTier }

class ProductOptionResult {
  final ProductOption option;
  final int? tierIndex;
  final int? tierQuantity;
  final double? tierPrice;
  final double? tierCost;

  const ProductOptionResult({
    required this.option,
    this.tierIndex,
    this.tierQuantity,
    this.tierPrice,
    this.tierCost,
  });
}

class ProductCard extends StatelessWidget {
  final Product product;
  final void Function(ProductOptionResult) onOptionSelected;

  const ProductCard({super.key, required this.product, required this.onOptionSelected});

  @override
  Widget build(BuildContext context) {
    final outOfStock = product.stockQuantity <= 0 && (product.detailStock ?? 0) <= 0;
    final w = MediaQuery.of(context).size.width;
    final isDesktop = w >= Constants.tabletBreakpoint;
    final isTablet = w >= Constants.mobileBreakpoint && !isDesktop;
    final isMobile = !isDesktop && !isTablet;

    final cardRadius = isMobile ? 10.0 : (isTablet ? 12.0 : 14.0);
    final padding = isMobile ? 8.0 : (isTablet ? 10.0 : 12.0);
    final nameSize = isMobile ? 12.0 : (isTablet ? 13.0 : 14.0);
    final priceSize = isMobile ? 10.0 : (isTablet ? 11.0 : 12.0);
    final btnSize = isMobile ? 9.0 : 10.0;

    final hasTiers = product.packageTiers.isNotEmpty;
    final unitPrice = product.price / (product.packagesCount ?? 1);
    final showUnitPrice = (product.packagesCount ?? 1) > 1;

    final nf = NumberFormat.currency(locale: 'fr', symbol: '', decimalDigits: 0);

    final cardContent = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          product.name,
          style: TextStyle(
            color: Colors.white,
            fontSize: nameSize,
            fontWeight: FontWeight.w600,
            height: 1.2,
          ),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        const Spacer(),
        if (!hasTiers) ...[
          Text(
            '${nf.format(product.price)} FCFA',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.8),
              fontSize: priceSize,
            ),
          ),
          if (showUnitPrice)
            Text(
              '${nf.format(unitPrice)} FCFA/u',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.6),
                fontSize: priceSize - 1,
              ),
            ),
          const SizedBox(height: 2),
          Text(
            'Appuyer pour ajouter',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.5),
              fontSize: btnSize,
            ),
          ),
        ],
        if (hasTiers) ...[
          _buildOptionBtn(
            label: 'Balle',
            price: '${nf.format(product.price)} FCFA',
            color: Colors.white,
            bgColor: Colors.white.withValues(alpha: 0.2),
            fontSize: btnSize,
            onTap: outOfStock ? null : () => onOptionSelected(const ProductOptionResult(option: ProductOption.package)),
          ),
          if (showUnitPrice)
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Text(
                '${nf.format(unitPrice)} FCFA/u',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.6),
                  fontSize: btnSize,
                ),
              ),
            ),
          const SizedBox(height: 4),
          ...List.generate(product.packageTiers.length, (i) {
            final tier = product.packageTiers[i];
            return Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: _buildOptionBtn(
                      label: '${tier.minQuantity} unités',
                price: '${nf.format(tier.fixedPrice)} FCFA',
                color: AppColors.warning,
                bgColor: AppColors.warning.withValues(alpha: 0.25),
                fontSize: btnSize,
                onTap: outOfStock ? null : () => onOptionSelected(ProductOptionResult(
                  option: ProductOption.packageTier,
                  tierIndex: i,
                  tierQuantity: tier.minQuantity,
                  tierPrice: tier.fixedPrice,
                  tierCost: tier.costPrice,
                )),
              ),
            );
          }),
        ],
      ],
    );

    return GradientCard(
      gradient: outOfStock
          ? [Colors.grey.shade200, Colors.grey.shade300]
          : [AppColors.primary, AppColors.dark],
      borderRadius: cardRadius,
      padding: EdgeInsets.all(padding),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(cardRadius),
        child: Stack(
          children: [
            if (!hasTiers && !outOfStock)
              Positioned.fill(
                  child: GestureDetector(
                    onTap: () => onOptionSelected(const ProductOptionResult(option: ProductOption.package)),
                    child: cardContent,
                ),
              ),
            if (hasTiers || outOfStock) cardContent,
            if (outOfStock)
              Positioned.fill(
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.5),
                    borderRadius: BorderRadius.circular(cardRadius),
                  ),
                  child: Center(
                    child: Text(
                      'Rupture',
                      style: TextStyle(
                        color: AppColors.error,
                        fontSize: nameSize,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildOptionBtn({
    required String label,
    required String price,
    required Color color,
    required Color bgColor,
    required double fontSize,
    VoidCallback? onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Row(
          children: [
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: color, fontSize: fontSize, fontWeight: FontWeight.w600),
              ),
            ),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                price,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.right,
                style: TextStyle(color: color, fontSize: fontSize),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
