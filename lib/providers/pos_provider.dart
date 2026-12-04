import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/product.dart';
import '../models/order.dart';
import '../models/stock_movement.dart';
import '../providers/order_provider.dart';
import '../providers/stock_provider.dart';
import '../providers/client_provider.dart';

class CartItem {
  final Product product;
  int quantity;
  double manualDiscount = 0;
  bool sellByPackage;
  double? tierFixedPrice;
  int? tierBaleCount;
  // Palier « par détail » explicitement choisi (prix total pour N unités).
  double? detailTierFixedPrice;
  int? detailTierQty;

  CartItem({
    required this.product,
    this.quantity = 1,
    this.sellByPackage = false,
    this.tierFixedPrice,
    this.tierBaleCount,
    this.detailTierFixedPrice,
    this.detailTierQty,
  });

  int get packagesCount => product.packagesCount ?? 1;

  int get totalUnits {
    if (sellByPackage) {
      if (tierBaleCount != null) return tierBaleCount! * packagesCount * quantity;
      return quantity * packagesCount;
    }
    return quantity;
  }

  int get totalPackages {
    if (sellByPackage) {
      if (tierBaleCount != null) return tierBaleCount! * quantity;
      return quantity;
    }
    return 0;
  }

  double get unitRetailPrice => product.price / packagesCount;

  double get autoDiscountPerUnit {
    if (!sellByPackage) return 0;
    if (product.discountTiers.isEmpty) return 0;
    double discount = 0;
    for (final tier in product.discountTiers) {
      if (totalPackages >= tier.minQuantity) {
        discount = tier.discountAmount;
      }
    }
    return discount;
  }

  PackageTier? get _bestPackageTier {
    if (product.packageTiers.isEmpty) return null;
    if (sellByPackage) return null;
    if (totalUnits <= 0) return null;
    PackageTier? best;
    for (final tier in product.packageTiers) {
      if (totalUnits >= tier.minQuantity) {
        // On garde le palier le plus élevé qui s'applique (indépendamment de
        // l'ordre de saisie), au lieu du dernier rencontré dans la liste.
        if (best == null || tier.minQuantity > best.minQuantity) {
          best = tier;
        }
      }
    }
    return best;
  }

  double get _unitTotal => (product.price / packagesCount) * totalUnits;

  double get fixedDiscountPerUnit {
    if (!sellByPackage) return 0;
    return product.fixedDiscount ?? 0;
  }

  double get autoDiscountTotal {
    if (!sellByPackage) return 0;
    if (tierFixedPrice != null && tierFixedPrice! > 0) return 0;
    return autoDiscountPerUnit * totalPackages;
  }

  double get fixedDiscountTotal {
    if (!sellByPackage) return 0;
    if (tierFixedPrice != null && tierFixedPrice! > 0) return 0;
    return fixedDiscountPerUnit * totalPackages;
  }

  double get normalTotal => _unitTotal;

  double get effectiveManualDiscount => sellByPackage ? manualDiscount * quantity : manualDiscount;

  double get tierDiscount {
    if (sellByPackage) return 0;
    if (detailTierFixedPrice != null && detailTierQty != null) {
      return normalTotal - totalPrice;
    }
    final best = _bestPackageTier;
    if (best == null) return 0;
    return normalTotal - totalPrice;
  }

  double get totalPrice {
    if (sellByPackage) {
      if (tierFixedPrice != null && tierFixedPrice! > 0) {
        return tierFixedPrice! * quantity;
      }
      return normalTotal - autoDiscountTotal - fixedDiscountTotal - (manualDiscount * quantity);
    }
    // Palier « détail » explicitement choisi par l'utilisateur : on applique
    // exactement le prix enregistré (proportionnel à la quantité).
    if (detailTierFixedPrice != null && detailTierQty != null && detailTierQty! > 0) {
      return (detailTierFixedPrice! / detailTierQty!) * totalUnits;
    }
    final best = _bestPackageTier;
    if (best != null) {
      final unitPrice = best.fixedPrice / best.minQuantity;
      return unitPrice * totalUnits;
    }
    return normalTotal - manualDiscount;
  }

  double get profit {
    final cost = effectiveCostPrice;
    if (cost == null) return 0;
    if (sellByPackage) {
      final marge = (product.price - cost) * quantity;
      final remise = autoDiscountTotal + fixedDiscountTotal + (manualDiscount * quantity);
      return marge - remise;
    }
    final revenue = totalPrice;
    return revenue - (cost * totalUnits);
  }

  double? get effectiveCostPrice {
    if (!sellByPackage) {
      final best = _bestPackageTier;
      if (best != null && best.costPrice != null) {
        return best.costPrice! / best.minQuantity;
      }
    }
    return product.costPrice;
  }

  String get modeLabel => sellByPackage ? 'Balle' : 'Détail';

  String get priceInfo {
    if (sellByPackage) {
      if (tierFixedPrice != null && tierFixedPrice! > 0) {
        return NumberFormat.currency(locale: 'fr', symbol: 'FCFA', decimalDigits: 0).format(tierFixedPrice);
      }
      return NumberFormat.currency(locale: 'fr', symbol: 'FCFA', decimalDigits: 0).format(product.price);
    }
    if (detailTierFixedPrice != null && detailTierQty != null && detailTierQty! > 0) {
      final u = detailTierFixedPrice! / detailTierQty!;
      return '${NumberFormat.currency(locale: 'fr', symbol: 'FCFA', decimalDigits: 0).format(u)}/u';
    }
    final best = _bestPackageTier;
    if (best != null) {
      final tierUnitPrice = best.fixedPrice / best.minQuantity;
      return '${NumberFormat.currency(locale: 'fr', symbol: 'FCFA', decimalDigits: 0).format(tierUnitPrice)}/u';
    }
    return '${NumberFormat.currency(locale: 'fr', symbol: 'FCFA', decimalDigits: 0).format(unitRetailPrice)}/u';
  }
}

class PosProvider extends ChangeNotifier {
  final OrderProvider _orderProvider;
  final StockProvider _stockProvider;

  final List<CartItem> _cart = [];

  PosProvider(this._orderProvider, this._stockProvider);

  List<CartItem> get cart => _cart;
  int get cartCount => _cart.fold(0, (sum, item) => sum + item.quantity);
  double get subtotal => _cart.fold(0.0, (sum, item) => sum + item.totalPrice);
  double get totalBeforeDiscount => _cart.fold(0.0, (sum, item) => sum + item.normalTotal);
  double get totalProfit => _cart.fold(0, (sum, item) => sum + item.profit);

  double get totalAutoDiscount =>
      _cart.fold(0.0, (sum, item) => sum + item.autoDiscountTotal);
  double get totalFixedDiscount =>
      _cart.fold(0.0, (sum, item) => sum + item.fixedDiscountTotal);
  double get totalManualDiscount =>
      _cart.fold(0.0, (sum, item) => sum + item.effectiveManualDiscount);
  double get totalTierDiscount =>
      _cart.fold(0.0, (sum, item) => sum + item.tierDiscount);
  double get totalDiscount =>
      totalAutoDiscount + totalFixedDiscount + totalManualDiscount + totalTierDiscount;

  int _cartDetailUnitsUsed(int productId, {int? excludeIndex}) {
    int used = 0;
    for (int i = 0; i < _cart.length; i++) {
      if (i == excludeIndex) continue;
      if (_cart[i].product.id == productId && !_cart[i].sellByPackage) {
        used += _cart[i].quantity;
      }
    }
    return used;
  }

  int _cartBalesUsed(int productId, {int? excludeIndex}) {
    int used = 0;
    for (int i = 0; i < _cart.length; i++) {
      if (i == excludeIndex) continue;
      if (_cart[i].product.id == productId && _cart[i].sellByPackage) {
        if (_cart[i].tierBaleCount != null) {
          used += _cart[i].tierBaleCount! * _cart[i].quantity;
        } else {
          used += _cart[i].quantity;
        }
      }
    }
    return used;
  }

  int availableStock(Product product, {int? excludeIndex}) {
    return product.detailStock.floor() - _cartDetailUnitsUsed(product.id, excludeIndex: excludeIndex);
  }

  int availableBales(Product product, {int? excludeIndex}) {
    return product.stockQuantity.floor() - _cartBalesUsed(product.id, excludeIndex: excludeIndex);
  }

  int? _findCartItem(int productId, bool sellByPackage) {
    for (int i = 0; i < _cart.length; i++) {
      final item = _cart[i];
      if (item.product.id == productId && item.sellByPackage == sellByPackage) {
        return i;
      }
    }
    return null;
  }

  void addToCart(Product product, {bool sellByPackage = false}) {
    if (sellByPackage) {
      if (availableBales(product) >= 1) {
        final existing = _findCartItem(product.id, true);
        if (existing != null) {
          _cart[existing].quantity += 1;
        } else {
          _cart.add(CartItem(product: product, sellByPackage: true));
        }
      }
    } else {
      if (availableStock(product) >= 1) {
        final existing = _findCartItem(product.id, false);
        if (existing != null) {
          _cart[existing].quantity += 1;
        } else {
          _cart.add(CartItem(product: product, sellByPackage: false));
        }
      }
    }
    notifyListeners();
  }

  void toggleSellMode(int index) {
    final item = _cart[index];
    final newSellByPackage = !item.sellByPackage;
    if (newSellByPackage) {
      if (availableBales(item.product, excludeIndex: index) < 1) return;
    } else {
      if (availableStock(item.product, excludeIndex: index) < 1) return;
    }
    item.sellByPackage = newSellByPackage;
    item.quantity = 1;
    item.manualDiscount = 0;
    item.tierFixedPrice = null;
    item.tierBaleCount = null;
    item.detailTierFixedPrice = null;
    item.detailTierQty = null;
    notifyListeners();
  }

  void addToCartTier(Product product, int tierQuantity, double tierFixedPrice) {
    if (availableBales(product) >= tierQuantity) {
      final existing = _findCartItem(product.id, true);
      if (existing != null) {
        _cart[existing].tierFixedPrice = tierFixedPrice;
        _cart[existing].tierBaleCount = tierQuantity;
        _cart[existing].quantity = 1;
      } else {
        _cart.add(CartItem(
          product: product,
          sellByPackage: true,
          quantity: 1,
          tierFixedPrice: tierFixedPrice,
          tierBaleCount: tierQuantity,
        ));
      }
    }
    notifyListeners();
  }

  void addToCartDetailTier(Product product, int tierQuantity,
      {double? tierFixedPrice}) {
    final existing = _findCartItem(product.id, false);
    if (existing != null) {
      final freedUnits = _cart[existing].quantity;
      final avail = availableStock(product, excludeIndex: existing) + freedUnits;
      final newQty = _cart[existing].quantity + tierQuantity;
      if (newQty <= avail) {
        _cart[existing].quantity = newQty;
        _cart[existing].detailTierQty = tierQuantity;
        _cart[existing].detailTierFixedPrice = tierFixedPrice;
      }
    } else {
      if (availableStock(product) >= tierQuantity) {
        _cart.add(CartItem(
          product: product,
          sellByPackage: false,
          quantity: tierQuantity,
          detailTierQty: tierQuantity,
          detailTierFixedPrice: tierFixedPrice,
        ));
      }
    }
    notifyListeners();
  }

  void updateQuantity(int index, int quantity) {
    if (quantity <= 0) {
      _cart.removeAt(index);
    } else {
      final item = _cart[index];
      int maxQty;
      if (item.sellByPackage) {
        final availBales = availableBales(item.product, excludeIndex: index);
        if (item.tierBaleCount != null) {
          maxQty = (availBales / item.tierBaleCount!).floor().clamp(1, 9999);
        } else {
          maxQty = availBales.clamp(1, 9999);
        }
      } else {
        final avail = availableStock(item.product, excludeIndex: index);
        maxQty = avail.clamp(1, 9999);
      }
      item.quantity = quantity.clamp(1, maxQty);
      final maxDisc = item.product.manualDiscountMax;
      if (maxDisc != null && item.manualDiscount > maxDisc) {
        item.manualDiscount = maxDisc;
      }
    }
    notifyListeners();
  }

  void setManualDiscount(int index, double value) {
    if (index < 0 || index >= _cart.length) return;
    final item = _cart[index];
    final maxDisc = item.product.manualDiscountMax;
    if (maxDisc != null) {
      item.manualDiscount = value.clamp(0, maxDisc);
    } else {
      item.manualDiscount = value.clamp(0, double.infinity);
    }
    notifyListeners();
  }

  void removeFromCart(int index) {
    _cart.removeAt(index);
    notifyListeners();
  }

  void clearCart() {
    _cart.clear();
    notifyListeners();
  }

  String? validateStock() {
    for (final item in _cart) {
      if (item.sellByPackage) {
        final balesAvail = availableBales(item.product, excludeIndex: _cart.indexOf(item));
        final balesNeeded = item.tierBaleCount != null
            ? item.tierBaleCount! * item.quantity
            : item.quantity;
        if (balesNeeded > balesAvail) {
          return '${item.product.name}: demandé $balesNeeded balle(s), dispo $balesAvail';
        }
      } else {
        final unitsAvail = availableStock(item.product, excludeIndex: _cart.indexOf(item));
        if (item.quantity > unitsAvail) {
          return '${item.product.name}: demandé ${item.quantity} u, dispo $unitsAvail';
        }
      }
    }
    return null;
  }

  Future<void> checkout({
    String? customerName,
    int? customerId,
    String? sellerName,
    PaymentStatus paymentStatus = PaymentStatus.paid,
    double amountPaid = 0,
    ClientProvider? clientProvider,
  }) async {
    if (_cart.isEmpty) return;

    final stockError = validateStock();
    if (stockError != null) throw Exception('Stock insuffisant: $stockError');

    final order = Order()
      ..orderNumber = 'CMD-${DateTime.now().millisecondsSinceEpoch}'
      ..status = OrderStatus.completed
      ..subtotal = subtotal + totalDiscount
      ..discount = totalDiscount
      ..total = subtotal
      ..customerName = customerName
      ..customerId = customerId
      ..sellerName = sellerName
      ..paymentStatus = paymentStatus
      ..amountPaid = amountPaid.clamp(0, subtotal);

    for (final cartItem in _cart) {
      final balesSold = cartItem.sellByPackage
          ? (cartItem.tierBaleCount != null
              ? (cartItem.tierBaleCount! * cartItem.quantity).toDouble()
              : cartItem.quantity.toDouble())
          : cartItem.quantity.toDouble();
      final orderItem = OrderItem()
        ..productId = cartItem.product.id
        ..productName = cartItem.product.name
        ..quantity = balesSold
        ..unitPrice = cartItem.totalPrice / balesSold
        ..totalPrice = cartItem.totalPrice
        ..costPrice = cartItem.effectiveCostPrice
        ..sellByPackage = cartItem.sellByPackage;
      order.items.add(orderItem);

      if (cartItem.sellByPackage) {
        final movement = StockMovement()
          ..productId = cartItem.product.id
          ..type = StockMoveType.exit
          ..quantity = balesSold
          ..reason = 'Vente balle - ${order.orderNumber}';
        await _stockProvider.addMovement(movement);
      } else {
        final movement = StockMovement()
          ..productId = cartItem.product.id
          ..type = StockMoveType.detailExit
          ..quantity = cartItem.quantity.toDouble()
          ..reason = 'Vente détail - ${order.orderNumber}';
        await _stockProvider.addMovement(movement);
      }
    }

    order.totalProfit = _cart.fold(0.0, (sum, item) => sum + item.profit);

    await _orderProvider.addOrder(order);

    if (clientProvider != null && customerId != null) {
      final clients = clientProvider.clients;
      final client = clients.where((c) => c.id == customerId).firstOrNull;
      if (client != null) {
        client.balance += order.total - amountPaid;
        await clientProvider.updateClient(client);
      }
    }

    clearCart();
  }
}
