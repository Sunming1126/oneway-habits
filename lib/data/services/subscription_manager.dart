import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';
import 'quota_service.dart';

class SubscriptionManager {
  SubscriptionManager._();
  static final SubscriptionManager instance = SubscriptionManager._();

  /// Google Play product ID — matches the subscription product in Play Console.
  static const String _productId = 'subscribe';

  bool _isConnected = false;
  /// monthly = base plan "monthly", yearly = base plan "yearly"
  GooglePlayProductDetails? _monthlyProduct;
  GooglePlayProductDetails? _yearlyProduct;

  bool get isConnected => _isConnected;
  GooglePlayProductDetails? get monthlyProduct => _monthlyProduct;
  GooglePlayProductDetails? get yearlyProduct => _yearlyProduct;

  StreamSubscription<List<PurchaseDetails>>? _purchaseSub;

  void Function(bool isPremium, String? subType)? onSubscriptionChanged;

  Future<void> init() async {
    _purchaseSub = InAppPurchase.instance.purchaseStream.listen(_onPurchaseUpdated);

    final available = await InAppPurchase.instance.isAvailable();
    if (!available) {
      debugPrint('[SubscriptionManager] Google Play not available on this device');
      return;
    }

    try {
      final result = await InAppPurchase.instance.queryProductDetails({_productId});

      for (final p in result.productDetails) {
        if (p is GooglePlayProductDetails) {
          // productID format: "subscribe:monthly" or "subscribe:yearly"
          if (p.id.contains(':yearly')) {
            _yearlyProduct = p;
          } else {
            // Default to monthly for "subscribe" or "subscribe:monthly"
            _monthlyProduct = p;
          }
        }
      }

      _isConnected = true;
      debugPrint('[SubscriptionManager] Connected. monthly=${_monthlyProduct != null}, yearly=${_yearlyProduct != null}');

      await InAppPurchase.instance.restorePurchases(applicationUserName: null);
    } catch (e) {
      debugPrint('[SubscriptionManager] Init error: $e');
    }
  }

  void _onPurchaseUpdated(List<PurchaseDetails> results) {
    for (final result in results) {
      if (result.status == PurchaseStatus.purchased ||
          result.status == PurchaseStatus.restored) {
        _handlePurchaseDetails(result);
      }
    }
  }

  /// productID format: "subscribe:monthly", "subscribe:yearly", "subscribe:oneweekmonthly"
  String _determineSubType(PurchaseDetails purchase) {
    final productId = purchase.productID;
    if (productId.contains(':')) {
      return productId.split(':').last;
    }
    return 'monthly'; // fallback
  }

  Future<void> _handlePurchaseDetails(PurchaseDetails purchase) async {
    final subType = _determineSubType(purchase);

    String? purchaseToken;
    if (purchase is GooglePlayPurchaseDetails) {
      purchaseToken = purchase.billingClientPurchase.purchaseToken;
    }

    await QuotaService.instance.applySubscription(
      isPremium: true,
      subscriptionType: subType,
      subscriptionExpiry: 0,
      purchaseToken: purchaseToken,
    );

    if (purchase.pendingCompletePurchase) {
      try {
        await InAppPurchase.instance.completePurchase(purchase);
      } catch (e) {
        debugPrint('[SubscriptionManager] completePurchase error: $e');
      }
    }

    onSubscriptionChanged?.call(true, subType);
  }

  String getMonthlyPrice() {
    final p = _monthlyProduct;
    if (p == null) return '\$9.99';
    return p.price;
  }

  String getYearlyPrice() {
    final p = _yearlyProduct;
    if (p == null) return '\$49.99';
    return p.price;
  }

  Future<bool> subscribeMonthly() => _subscribe(_monthlyProduct);
  Future<bool> subscribeYearly() => _subscribe(_yearlyProduct);

  Future<bool> _subscribe(GooglePlayProductDetails? product) async {
    if (!_isConnected || product == null) {
      debugPrint('[SubscriptionManager] Cannot subscribe: not connected or product unavailable');
      return false;
    }

    final offerToken = product.offerToken;
    if (offerToken == null) {
      debugPrint('[SubscriptionManager] No offerToken');
      return false;
    }

    try {
      final param = GooglePlayPurchaseParam(
        productDetails: product,
        offerToken: offerToken,
      );
      final success = await InAppPurchase.instance.buyNonConsumable(purchaseParam: param);
      debugPrint('[SubscriptionManager] buyNonConsumable: $success');
      return success;
    } catch (e) {
      debugPrint('[SubscriptionManager] buyNonConsumable error: $e');
      return false;
    }
  }

  Future<void> dispose() async {
    await _purchaseSub?.cancel();
  }
}
