import 'dart:convert';

class DiscountTier {
  int minQuantity;
  double discountAmount;

  DiscountTier({required this.minQuantity, required this.discountAmount});

  Map<String, dynamic> toJson() => {
        'minQuantity': minQuantity,
        'discountAmount': discountAmount,
      };

  factory DiscountTier.fromJson(Map<String, dynamic> json) => DiscountTier(
        minQuantity: (json['minQuantity'] as num?)?.toInt() ?? 0,
        discountAmount: (json['discountAmount'] as num?)?.toDouble() ?? 0,
      );
}

class PackageTier {
  int minQuantity;
  double fixedPrice;
  double? costPrice;

  PackageTier({required this.minQuantity, required this.fixedPrice, this.costPrice});

  Map<String, dynamic> toJson() => {
        'minQuantity': minQuantity,
        'fixedPrice': fixedPrice,
        if (costPrice != null) 'costPrice': costPrice,
      };

  factory PackageTier.fromJson(Map<String, dynamic> json) => PackageTier(
        minQuantity: (json['minQuantity'] as num?)?.toInt() ?? 0,
        fixedPrice: (json['fixedPrice'] as num?)?.toDouble() ?? 0,
        costPrice: (json['costPrice'] as num?)?.toDouble(),
      );
}

class Product {
  int id = 0;
  late String name;
  String? description;
  String? barcode;
  late double price;
  double? costPrice;
  int? categoryId;
  late double stockQuantity;
  late double detailStock;
  double? minStock;
  String? imagePath;
  bool isActive = true;
  DateTime? createdAt;
  DateTime? updatedAt;
  List<DiscountTier> discountTiers = [];
  List<PackageTier> packageTiers = [];
  double? manualDiscountMax;
  double? fixedDiscount;
  int? packagesCount;

  Product() {
    createdAt = DateTime.now();
    updatedAt = DateTime.now();
    stockQuantity = 0;
    detailStock = 0;
    price = 0;
  }

  String get discountTiersJson =>
      jsonEncode(discountTiers.map((t) => t.toJson()).toList());

  static List<DiscountTier> discountTiersFromJson(String? json) {
    if (json == null || json.isEmpty) return [];
    try {
      final list = jsonDecode(json) as List;
      return list.map((e) => DiscountTier.fromJson(e)).toList();
    } catch (_) {
      return [];
    }
  }

  String get packageTiersJson =>
      jsonEncode(packageTiers.map((t) => t.toJson()).toList());

  static List<PackageTier> packageTiersFromJson(String? json) {
    if (json == null || json.isEmpty) return [];
    try {
      final list = jsonDecode(json) as List;
      return list.map((e) => PackageTier.fromJson(e)).toList();
    } catch (_) {
      return [];
    }
  }
}
