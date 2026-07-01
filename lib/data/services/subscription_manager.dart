import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';
import 'quota_service.dart';

enum SubscriptionEventType {
  purchaseStarted,
  purchasePending,
  purchaseSucceeded,
  purchaseRestored,
  purchaseCancelled,
  purchaseFailed,
  restoreStarted,
}

class SubscriptionEvent {
  final SubscriptionEventType type;
  final String? subscriptionType;
  final String? message;

  const SubscriptionEvent(this.type, {this.subscriptionType, this.message});
}

class SubscriptionManager {
  SubscriptionManager._();
  static final SubscriptionManager instance = SubscriptionManager._();

  /// App Store Connect subscription product IDs.
  static const String _iosMonthlyProductId = 'onesay_premium_monthly';
  static const String _iosYearlyProductId = 'onesay_premium_yearly';

  /// Legacy Google Play product ID. Android is not the current shipping target,
  /// but keeping this path avoids breaking old development builds.
  static const String _androidProductId = 'subscribe';

  bool _isConnected = false;

  ProductDetails? _monthlyProduct;
  ProductDetails? _yearlyProduct;

  bool get isConnected => _isConnected;
  ProductDetails? get monthlyProduct => _monthlyProduct;
  ProductDetails? get yearlyProduct => _yearlyProduct;

  StreamSubscription<List<PurchaseDetails>>? _purchaseSub;

  void Function(bool isPremium, String? subType)? onSubscriptionChanged;
  void Function(SubscriptionEvent event)? onSubscriptionEvent;

  Future<void> init() async {
    _purchaseSub = InAppPurchase.instance.purchaseStream.listen(
      _onPurchaseUpdated,
    );

    final available = await InAppPurchase.instance.isAvailable();
    if (!available) {
      debugPrint('[SubscriptionManager] Store purchase API not available');
      return;
    }

    try {
      final result = await InAppPurchase.instance.queryProductDetails(
        _queryProductIds(),
      );

      for (final p in result.productDetails) {
        final subType = _productSubType(p.id);
        if (subType == 'yearly') {
          _yearlyProduct = p;
        } else if (subType == 'monthly') {
          _monthlyProduct = p;
        }
      }

      _isConnected = true;
      debugPrint(
        '[SubscriptionManager] Connected. monthly=${_monthlyProduct != null}, yearly=${_yearlyProduct != null}, missing=${result.notFoundIDs}',
      );

      await InAppPurchase.instance.restorePurchases(applicationUserName: null);
    } catch (e) {
      debugPrint('[SubscriptionManager] Init error: $e');
    }
  }

  Set<String> _queryProductIds() {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
      return {_iosMonthlyProductId, _iosYearlyProductId};
    }
    return {_androidProductId};
  }

  void _onPurchaseUpdated(List<PurchaseDetails> results) {
    for (final result in results) {
      if (result.status == PurchaseStatus.purchased ||
          result.status == PurchaseStatus.restored) {
        _handlePurchaseDetails(result);
      } else if (result.status == PurchaseStatus.pending) {
        onSubscriptionEvent?.call(
          SubscriptionEvent(
            SubscriptionEventType.purchasePending,
            subscriptionType: _determineSubType(result),
          ),
        );
      } else if (result.status == PurchaseStatus.canceled) {
        onSubscriptionEvent?.call(
          SubscriptionEvent(
            SubscriptionEventType.purchaseCancelled,
            subscriptionType: _determineSubType(result),
          ),
        );
        if (result.pendingCompletePurchase) {
          _completePurchaseSilently(result);
        }
      } else if (result.status == PurchaseStatus.error) {
        debugPrint('[SubscriptionManager] Purchase error: ${result.error}');
        onSubscriptionEvent?.call(
          SubscriptionEvent(
            SubscriptionEventType.purchaseFailed,
            subscriptionType: _determineSubType(result),
            message: result.error?.message,
          ),
        );
        if (result.pendingCompletePurchase) {
          _completePurchaseSilently(result);
        }
      }
    }
  }

  void _completePurchaseSilently(PurchaseDetails purchase) {
    InAppPurchase.instance.completePurchase(purchase).catchError((Object e) {
      debugPrint('[SubscriptionManager] completePurchase error: $e');
    });
  }

  String _productSubType(String productId) {
    if (productId == _iosYearlyProductId ||
        productId.contains('yearly') ||
        productId.contains(':yearly')) {
      return 'yearly';
    }
    if (productId == _iosMonthlyProductId ||
        productId.contains('monthly') ||
        productId.contains(':monthly')) {
      return 'monthly';
    }
    if (productId.contains(':')) {
      return productId.split(':').last;
    }
    return 'monthly';
  }

  String _determineSubType(PurchaseDetails purchase) {
    return _productSubType(purchase.productID);
  }

  int _estimatedExpiryFor(String subType) {
    final now = DateTime.now();
    final expires = subType == 'yearly'
        ? DateTime(now.year + 1, now.month, now.day, now.hour, now.minute)
        : DateTime(now.year, now.month + 1, now.day, now.hour, now.minute);
    return expires.millisecondsSinceEpoch ~/ 1000;
  }

  Future<void> _handlePurchaseDetails(PurchaseDetails purchase) async {
    final subType = _determineSubType(purchase);

    String? purchaseToken;
    if (purchase is GooglePlayPurchaseDetails) {
      purchaseToken = purchase.billingClientPurchase.purchaseToken;
    }

    final platform = !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS
        ? 'ios'
        : 'android';
    await QuotaService.instance.applySubscription(
      isPremium: true,
      subscriptionType: subType,
      subscriptionExpiry: _estimatedExpiryFor(subType),
      purchaseToken: purchaseToken,
      platform: platform,
      productId: purchase.productID,
      purchaseId: purchase.purchaseID,
      verificationData: purchase.verificationData.serverVerificationData,
    );

    if (purchase.pendingCompletePurchase) {
      try {
        await InAppPurchase.instance.completePurchase(purchase);
      } catch (e) {
        debugPrint('[SubscriptionManager] completePurchase error: $e');
      }
    }

    onSubscriptionChanged?.call(true, subType);
    onSubscriptionEvent?.call(
      SubscriptionEvent(
        purchase.status == PurchaseStatus.restored
            ? SubscriptionEventType.purchaseRestored
            : SubscriptionEventType.purchaseSucceeded,
        subscriptionType: subType,
      ),
    );
  }

  String getMonthlyPrice() {
    final p = _monthlyProduct;
    if (p == null) return '¥9.90';
    return p.price;
  }

  String getYearlyPrice() {
    final p = _yearlyProduct;
    if (p == null) return '¥49.90';
    return p.price;
  }

  Future<bool> subscribeMonthly() => _subscribe(_monthlyProduct);
  Future<bool> subscribeYearly() => _subscribe(_yearlyProduct);

  Future<bool> _subscribe(ProductDetails? product) async {
    if (!_isConnected || product == null) {
      debugPrint(
        '[SubscriptionManager] Cannot subscribe: not connected or product unavailable',
      );
      return false;
    }

    try {
      onSubscriptionEvent?.call(
        SubscriptionEvent(
          SubscriptionEventType.purchaseStarted,
          subscriptionType: _productSubType(product.id),
        ),
      );

      final PurchaseParam param;
      if (product is GooglePlayProductDetails) {
        final offerToken = product.offerToken;
        if (offerToken == null) {
          debugPrint('[SubscriptionManager] No offerToken');
          return false;
        }
        param = GooglePlayPurchaseParam(
          productDetails: product,
          offerToken: offerToken,
        );
      } else {
        param = PurchaseParam(productDetails: product);
      }

      final success = await InAppPurchase.instance.buyNonConsumable(
        purchaseParam: param,
      );
      debugPrint('[SubscriptionManager] buyNonConsumable: $success');
      if (!success) {
        onSubscriptionEvent?.call(
          SubscriptionEvent(
            SubscriptionEventType.purchaseFailed,
            subscriptionType: _productSubType(product.id),
          ),
        );
      }
      return success;
    } catch (e) {
      debugPrint('[SubscriptionManager] buyNonConsumable error: $e');
      onSubscriptionEvent?.call(
        SubscriptionEvent(
          SubscriptionEventType.purchaseFailed,
          subscriptionType: _productSubType(product.id),
          message: '$e',
        ),
      );
      return false;
    }
  }

  Future<void> restorePurchases() async {
    onSubscriptionEvent?.call(
      const SubscriptionEvent(SubscriptionEventType.restoreStarted),
    );
    await InAppPurchase.instance.restorePurchases(applicationUserName: null);
  }

  Future<void> dispose() async {
    await _purchaseSub?.cancel();
  }
}
