import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import '../../providers/product_provider.dart';
import '../../models/product.dart';
import '../../utils/responsive.dart';
import '../../theme/app_colors.dart';

class ProductFormScreen extends StatefulWidget {
  final Product? product;
  const ProductFormScreen({super.key, this.product});

  @override
  State<ProductFormScreen> createState() => _ProductFormScreenState();
}

class _ProductFormScreenState extends State<ProductFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _descCtrl;
  late final TextEditingController _barcodeCtrl;
  late final TextEditingController _priceCtrl;
  late final TextEditingController _costCtrl;
  late final TextEditingController _stockCtrl;
  late final TextEditingController _minStockCtrl;
  late final TextEditingController _manualDiscountCtrl;
  late final TextEditingController _fixedDiscountCtrl;
  late final TextEditingController _packagesCountCtrl;
  int? _selectedCategoryId;
  bool _isSaving = false;
  final List<_TierEntry> _tiers = [];
  final List<_PkgTierEntry> _pkgTiers = [];

  @override
  void initState() {
    super.initState();
    final p = widget.product;
    _nameCtrl = TextEditingController(text: p?.name ?? '');
    _descCtrl = TextEditingController(text: p?.description ?? '');
    _barcodeCtrl = TextEditingController(text: p?.barcode ?? '');
    _priceCtrl = TextEditingController(text: p != null ? p.price.toString() : '');
    _costCtrl = TextEditingController(text: p?.costPrice?.toString() ?? '');
    _stockCtrl = TextEditingController(text: p != null ? p.stockQuantity.toString() : '');
    _minStockCtrl = TextEditingController(text: p?.minStock?.toString() ?? '');
    _manualDiscountCtrl = TextEditingController(text: p?.manualDiscountMax?.toString() ?? '');
    _fixedDiscountCtrl = TextEditingController(text: p?.fixedDiscount?.toString() ?? '');
    _packagesCountCtrl = TextEditingController(text: p?.packagesCount?.toString() ?? '');
    _selectedCategoryId = p?.categoryId;
    if (p != null) {
      for (final t in p.discountTiers) {
        _tiers.add(_TierEntry(
          quantityCtrl: TextEditingController(text: t.minQuantity.toString()),
          discountCtrl: TextEditingController(text: t.discountAmount.toString()),
        ));
      }
      for (final t in p.packageTiers) {
        _pkgTiers.add(_PkgTierEntry(
          quantityCtrl: TextEditingController(text: t.minQuantity.toString()),
          priceCtrl: TextEditingController(text: t.fixedPrice.toString()),
          costCtrl: TextEditingController(text: t.costPrice?.toString() ?? ''),
        ));
      }
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _descCtrl.dispose();
    _barcodeCtrl.dispose();
    _priceCtrl.dispose();
    _costCtrl.dispose();
    _stockCtrl.dispose();
    _minStockCtrl.dispose();
    _manualDiscountCtrl.dispose();
    _fixedDiscountCtrl.dispose();
    _packagesCountCtrl.dispose();
    for (final t in _tiers) {
      t.quantityCtrl.dispose();
      t.discountCtrl.dispose();
    }
    for (final t in _pkgTiers) {
      t.quantityCtrl.dispose();
      t.priceCtrl.dispose();
      t.costCtrl.dispose();
    }
    super.dispose();
  }

  String? _validateRequiredPositive(String? v) {
    if (v == null || v.trim().isEmpty) return 'Requis';
    final n = _parseNum(v);
    if (n == null || n <= 0) return 'Doit être > 0';
    return null;
  }

  static double? _parseNum(String v) =>
      double.tryParse(v.trim().replaceAll(' ', '').replaceAll(',', '.'));

  String? _validateCost(String? v) {
    if (v == null || v.trim().isEmpty) return null;
    final c = _parseNum(v);
    if (c == null) return 'Nombre invalide';
    if (c < 0) return 'Doit être ≥ 0';
    final p = _parseNum(_priceCtrl.text);
    if (p != null && c >= p) return 'Coût < Prix de vente';
    return null;
  }

  String? _validateStock(String? v) {
    if (v == null || v.trim().isEmpty) return 'Requis';
    final n = _parseNum(v);
    if (n == null || n < 0) return 'Doit être ≥ 0';
    return null;
  }

  String? _validatePackagesCount(String? v) {
    if (v == null || v.trim().isEmpty) return null;
    final n = int.tryParse(v.trim());
    if (n == null || n < 1) return '1 minimum';
    return null;
  }

  /// Palier « Remise par produit (balle) » : remise < prix de vente.
  String? _validateDiscountAmount(String? v) {
    if (v == null || v.trim().isEmpty) return null;
    final d = double.tryParse(v.trim().replaceAll(' ', ''));
    if (d == null || d < 0) return '≥ 0';
    final p = double.tryParse(_priceCtrl.text.trim().replaceAll(' ', ''));
    if (p != null && d >= p) return 'Remise < Prix de vente';
    return null;
  }

  /// Palier « Prix par détail » : quantité ≥ 1, prix > 0, coût < prix total.
  String? _validateTierMinQuantity(int index, String? v) {
    if (v == null || v.trim().isEmpty) {
      return _pkgTiers[index].priceCtrl.text.trim().isNotEmpty ? 'Requis' : null;
    }
    final n = int.tryParse(v.trim());
    if (n == null || n < 1) return '≥ 1';
    return null;
  }

  String? _validateTierPrice(int index, String? v) {
    if (v == null || v.trim().isEmpty) {
      return _pkgTiers[index].quantityCtrl.text.trim().isNotEmpty ? 'Requis' : null;
    }
    final p = double.tryParse(v.trim().replaceAll(' ', ''));
    if (p == null || p <= 0) return '> 0';
    final c = double.tryParse(_pkgTiers[index].costCtrl.text.trim());
    if (c != null && c >= p) return 'Coût < Prix total';
    return null;
  }

  String? _validateTierCost(int index, String? v) {
    if (v == null || v.trim().isEmpty) return null;
    final c = double.tryParse(v.trim().replaceAll(' ', ''));
    if (c == null || c < 0) return '≥ 0';
    final p = double.tryParse(_pkgTiers[index].priceCtrl.text.trim());
    if (p != null && c >= p) return 'Coût < Prix total';
    return null;
  }

  /// Remise manuelle max / remise fixe : reste inférieure au prix.
  String? _validateRemiseBelowPrice(String? v) {
    if (v == null || v.trim().isEmpty) return null;
    final d = double.tryParse(v.trim().replaceAll(' ', ''));
    if (d == null || d < 0) return '≥ 0';
    final p = double.tryParse(_priceCtrl.text.trim().replaceAll(' ', ''));
    if (p != null && d >= p) return 'Remise < Prix de vente';
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.product != null ? 'Modifier le produit' : 'Nouveau produit'),
      ),
      body: SingleChildScrollView(
        padding: context.responsivePadding,
        child: Form(
          key: _formKey,
          autovalidateMode: AutovalidateMode.onUserInteraction,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextFormField(
                controller: _nameCtrl,
                decoration: const InputDecoration(labelText: 'Nom du produit *'),
                validator: (v) => v == null || v.isEmpty ? 'Requis' : null,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _descCtrl,
                decoration: const InputDecoration(labelText: 'Description'),
                maxLines: 3,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _barcodeCtrl,
                decoration: const InputDecoration(labelText: 'Code-barres'),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _priceCtrl,
                      decoration: const InputDecoration(labelText: 'Prix de vente *'),
                      keyboardType: TextInputType.number,
                      validator: _validateRequiredPositive,
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: TextFormField(
                      controller: _costCtrl,
                      decoration: const InputDecoration(labelText: 'Prix d\'achat'),
                      keyboardType: TextInputType.number,
                      validator: _validateCost,
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                ],
              ),
              if (_priceCtrl.text.isNotEmpty && _costCtrl.text.isNotEmpty) ...[
                const SizedBox(height: 6),
                _buildMarginIndicator(),
              ],
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _stockCtrl,
                      decoration: const InputDecoration(labelText: 'Stock initial (balles) *'),
                      keyboardType: TextInputType.number,
                      validator: _validateStock,
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: TextFormField(
                      controller: _minStockCtrl,
                      decoration: const InputDecoration(labelText: 'Stock minimum (balles)'),
                      keyboardType: TextInputType.number,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Theme.of(context).cardColor,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Theme.of(context).dividerColor.withValues(alpha: 0.3)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Balle / Conditionnement',
                      style: TextStyle(fontSize: context.fontSizeMd, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Nombre d\'unités dans chaque balle',
                      style: TextStyle(fontSize: context.fontSizeSm, color: AppColors.textSecondary),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _packagesCountCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Nombre d\'unités par balle',
                        hintText: 'Ex: 12',
                      ),
                      keyboardType: TextInputType.number,
                      validator: _validatePackagesCount,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              _buildDiscountSection(context),
              const SizedBox(height: 32),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _isSaving ? null : _save,
                  child: _isSaving
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Text(widget.product != null ? 'Enregistrer' : 'Créer le produit'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDiscountSection(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Theme.of(context).dividerColor.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Réductions automatiques',
            style: TextStyle(fontSize: context.fontSizeMd, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 16),
          Text(
            'Par produit (balle)',
            style: TextStyle(fontSize: context.fontSizeSm, fontWeight: FontWeight.w600, color: AppColors.primary),
          ),
          const SizedBox(height: 2),
          Text(
            'Remise en FCFA par balle selon le nombre acheté',
            style: TextStyle(fontSize: context.fontSizeCaption, color: AppColors.textSecondary),
          ),
          const SizedBox(height: 8),
          ..._tiers.asMap().entries.map((entry) => _buildTierRow(entry.key, _tiers, 'balle')),
          if (_tiers.isNotEmpty) const SizedBox(height: 6),
          OutlinedButton.icon(
            onPressed: () => _addTier(_tiers),
            icon: const Icon(Icons.add_rounded, size: 16),
            label: const Text('Ajouter un palier'),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.primary,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              textStyle: TextStyle(fontSize: context.fontSizeSm),
            ),
          ),
          const SizedBox(height: 16),
          const Divider(),
          const SizedBox(height: 8),
          Text(
            'Prix par détail',
            style: TextStyle(fontSize: context.fontSizeSm, fontWeight: FontWeight.w600, color: AppColors.success),
          ),
          const SizedBox(height: 2),
          Text(
            'Fixer le prix total pour un nombre d\'unités',
            style: TextStyle(fontSize: context.fontSizeCaption, color: AppColors.textSecondary),
          ),
          const SizedBox(height: 8),
          ..._pkgTiers.asMap().entries.map((entry) => _buildPkgTierRow(entry.key)),
          if (_pkgTiers.isNotEmpty) const SizedBox(height: 6),
          OutlinedButton.icon(
            onPressed: _addPkgTier,
            icon: const Icon(Icons.add_rounded, size: 16),
            label: const Text('Ajouter un palier détail'),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.success,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              textStyle: TextStyle(fontSize: context.fontSizeSm),
            ),
          ),
          const SizedBox(height: 16),
          const Divider(),
          const SizedBox(height: 8),
          Text(
            'Remise manuelle (vendeur)',
            style: TextStyle(fontSize: context.fontSizeMd, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 4),
          Text(
            'Montant max qu\'un vendeur peut déduire manuellement (ex: 500 FCFA)',
            style: TextStyle(fontSize: context.fontSizeSm, color: AppColors.textSecondary),
          ),
          const SizedBox(height: 8),
          TextFormField(
            controller: _manualDiscountCtrl,
            decoration: const InputDecoration(
              labelText: 'Remise manuelle max (FCFA)',
              hintText: 'Laisser vide pour désactiver',
            ),
            keyboardType: TextInputType.number,
            validator: _validateRemiseBelowPrice,
          ),
          const SizedBox(height: 16),
          const Divider(),
          const SizedBox(height: 8),
          Text(
            'Remise fixe par produit',
            style: TextStyle(fontSize: context.fontSizeMd, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 4),
          Text(
            'Remise en FCFA toujours appliquée à ce produit (promotion permanente)',
            style: TextStyle(fontSize: context.fontSizeSm, color: AppColors.textSecondary),
          ),
          const SizedBox(height: 8),
          TextFormField(
            controller: _fixedDiscountCtrl,
            decoration: const InputDecoration(
              labelText: 'Remise fixe (FCFA)',
              hintText: 'Ex: 500',
            ),
            keyboardType: TextInputType.number,
            validator: _validateRemiseBelowPrice,
          ),
        ],
      ),
    );
  }

  Widget _buildTierRow(int index, List<_TierEntry> tiers, String unitLabel) {
    final tier = tiers[index];
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Expanded(
            child: TextFormField(
              controller: tier.quantityCtrl,
              decoration: InputDecoration(
                labelText: 'À partir de ($unitLabel)',
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
              ),
              keyboardType: TextInputType.number,
              validator: (v) {
                if ((v == null || v.trim().isEmpty) &&
                    tier.discountCtrl.text.trim().isEmpty) {
                  return null;
                }
                final n = int.tryParse(v?.trim() ?? '');
                return (n == null || n < 1) ? '≥ 1' : null;
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Text('×', style: TextStyle(color: AppColors.textSecondary, fontSize: context.fontSizeMd)),
          ),
          Expanded(
            child: TextFormField(
              controller: tier.discountCtrl,
              decoration: InputDecoration(
                labelText: 'Remise FCFA/$unitLabel',
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
              ),
              keyboardType: TextInputType.number,
              validator: (v) {
                if ((v == null || v.trim().isEmpty) &&
                    tier.quantityCtrl.text.trim().isEmpty) {
                  return null;
                }
                return _validateDiscountAmount(v);
              },
            ),
          ),
          const SizedBox(width: 4),
          IconButton(
            icon: const Icon(Icons.remove_circle_outline, color: Colors.red, size: 20),
            onPressed: () => setState(() => tiers.removeAt(index)),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
          ),
        ],
      ),
    );
  }

  Widget _buildPkgTierRow(int index) {
    final tier = _pkgTiers[index];
    final isMobile = context.isMobile;
    final quantityField = TextFormField(
      controller: tier.quantityCtrl,
      decoration: const InputDecoration(
        labelText: 'À partir de (unités)',
        hintText: 'Ex: 5',
        isDense: true,
        contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      ),
      keyboardType: TextInputType.number,
      validator: (v) => _validateTierMinQuantity(index, v),
    );
    final priceField = TextFormField(
      controller: tier.priceCtrl,
      decoration: const InputDecoration(
        labelText: 'Prix total (FCFA)',
        hintText: 'Ex: 5500',
        isDense: true,
        contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      ),
      keyboardType: TextInputType.number,
      validator: (v) => _validateTierPrice(index, v),
    );
    final costField = TextFormField(
      controller: tier.costCtrl,
      decoration: const InputDecoration(
        labelText: 'Coût (FCFA)',
        hintText: 'Ex: 4000',
        isDense: true,
        contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      ),
      keyboardType: TextInputType.number,
      validator: (v) => _validateTierCost(index, v),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (isMobile) ...[
            Expanded(
              flex: 2,
              child: Column(
                children: [
                  quantityField,
                  const SizedBox(height: 8),
                  priceField,
                ],
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              flex: 2,
              child: Column(
                children: [
                  costField,
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.bottomRight,
                    child: IconButton(
                      icon: const Icon(Icons.remove_circle_outline, color: Colors.red, size: 20),
                      onPressed: () => setState(() => _pkgTiers.removeAt(index)),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                    ),
                  ),
                ],
              ),
            ),
          ] else ...[
            Expanded(
              child: quantityField,
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Text('→', style: TextStyle(color: AppColors.success, fontSize: context.fontSizeMd, fontWeight: FontWeight.bold)),
            ),
            Expanded(
              child: priceField,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: costField,
            ),
            const SizedBox(width: 4),
            IconButton(
              icon: const Icon(Icons.remove_circle_outline, color: Colors.red, size: 20),
              onPressed: () => setState(() => _pkgTiers.removeAt(index)),
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(),
            ),
          ],
        ],
      ),
    );
  }

  void _addTier(List<_TierEntry> tiers) {
    setState(() {
      tiers.add(_TierEntry(
        quantityCtrl: TextEditingController(),
        discountCtrl: TextEditingController(),
      ));
    });
  }

  void _addPkgTier() {
    setState(() {
      _pkgTiers.add(_PkgTierEntry(
        quantityCtrl: TextEditingController(),
        priceCtrl: TextEditingController(),
        costCtrl: TextEditingController(),
      ));
    });
  }

  Widget _buildMarginIndicator() {
    final price = _parseNum(_priceCtrl.text) ?? 0;
    final cost = _parseNum(_costCtrl.text) ?? 0;
    if (price <= 0 || cost <= 0) return const SizedBox.shrink();
    final profit = price - cost;
    final margin = (profit / price * 100);
    final isGood = margin >= 20;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: (isGood ? AppColors.success : AppColors.warning).withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isGood ? Icons.trending_up_rounded : Icons.info_outline_rounded,
            size: 14,
            color: isGood ? AppColors.success : AppColors.warning,
          ),
          const SizedBox(width: 6),
          Text(
            'Bénéfice: ${NumberFormat.currency(locale: 'fr', symbol: 'FCFA', decimalDigits: 0).format(profit)} (${margin.toStringAsFixed(1)}%)',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: isGood ? AppColors.success : AppColors.warning,
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _save() async {
    if (_isSaving) return;
    if (!_formKey.currentState!.validate()) return;

    final price = _parseNum(_priceCtrl.text) ?? 0;
    final cost = _parseNum(_costCtrl.text);
    if (price <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Le prix de vente doit être supérieur à 0'),
          backgroundColor: AppColors.error,
        ),
      );
      return;
    }
    if (cost != null && cost >= price) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Le coût doit être inférieur au prix de vente'),
          backgroundColor: AppColors.error,
        ),
      );
      return;
    }

    setState(() => _isSaving = true);
    try {
      final provider = context.read<ProductProvider>();
      final product = widget.product ?? Product();
      product.name = _nameCtrl.text;
      product.description = _descCtrl.text.isNotEmpty ? _descCtrl.text : null;
      product.barcode = _barcodeCtrl.text.isNotEmpty ? _barcodeCtrl.text : null;
      product.price = _parseNum(_priceCtrl.text) ?? 0;
      product.costPrice = _parseNum(_costCtrl.text);
      product.stockQuantity = _parseNum(_stockCtrl.text) ?? 0;
      final pkgCount = int.tryParse(_packagesCountCtrl.text);
      product.packagesCount = pkgCount != null && pkgCount > 0 ? pkgCount : null;
      if (widget.product == null) {
        product.detailStock = product.packagesCount != null
            ? product.stockQuantity * product.packagesCount!
            : product.stockQuantity;
      } else if (product.detailStock <= 0) {
        product.detailStock =
            product.stockQuantity * (product.packagesCount ?? 1);
      }
      product.minStock = _parseNum(_minStockCtrl.text);
    product.categoryId = _selectedCategoryId;

    product.discountTiers = _tiers
        .where((t) =>
            t.quantityCtrl.text.isNotEmpty && t.discountCtrl.text.isNotEmpty)
        .map((t) => DiscountTier(
              minQuantity: int.tryParse(t.quantityCtrl.text) ?? 0,
              discountAmount: double.tryParse(t.discountCtrl.text) ?? 0,
            ))
        .where((t) => t.minQuantity > 0 && t.discountAmount > 0)
        .toList()
      ..sort((a, b) => a.minQuantity.compareTo(b.minQuantity));

    product.packageTiers = _pkgTiers
        .where((t) =>
            t.quantityCtrl.text.isNotEmpty && t.priceCtrl.text.isNotEmpty)
        .map((t) => PackageTier(
              minQuantity: int.tryParse(t.quantityCtrl.text) ?? 0,
              fixedPrice: double.tryParse(t.priceCtrl.text) ?? 0,
              costPrice: double.tryParse(t.costCtrl.text),
            ))
        .where((t) => t.minQuantity > 0 && t.fixedPrice > 0)
        .toList()
      ..sort((a, b) => a.minQuantity.compareTo(b.minQuantity));

    final manualMax = _parseNum(_manualDiscountCtrl.text);
    product.manualDiscountMax = manualMax != null && manualMax > 0 ? manualMax : null;

    final fixedDisc = _parseNum(_fixedDiscountCtrl.text);
    product.fixedDiscount = fixedDisc != null && fixedDisc > 0 ? fixedDisc : null;

    if (widget.product != null) {
      await provider.updateProduct(product);
    } else {
      await provider.addProduct(product);
    }
    if (!mounted) return;
    Navigator.pop(context);
  } catch (_) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Une erreur est survenue lors de l\'enregistrement'),
          backgroundColor: AppColors.error,
        ),
      );
    }
  } finally {
    if (mounted) setState(() => _isSaving = false);
  }
}
}

class _TierEntry {
  final TextEditingController quantityCtrl;
  final TextEditingController discountCtrl;
  _TierEntry({required this.quantityCtrl, required this.discountCtrl});
}

class _PkgTierEntry {
  final TextEditingController quantityCtrl;
  final TextEditingController priceCtrl;
  final TextEditingController costCtrl;
  _PkgTierEntry({required this.quantityCtrl, required this.priceCtrl, required this.costCtrl});
}
