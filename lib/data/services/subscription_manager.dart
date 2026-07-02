import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';
import 'package:in_app_purchase_storekit/in_app_purchase_storekit.dart';
import 'package:in_app_purchase_storekit/store_kit_2_wrappers.dart';
import 'package:in_app_purchase_storekit/store_kit_wrappers.dart';
import 'quota_service.dart';
import 'session_service.dart';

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
  static const String _expectedMonthlyPriceLabel = '¥9.90';
  static const String _expectedYearlyPriceLabel = '¥49.90';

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
        final idSubType = _productSubType(p.id);
        final periodSubType = _appStoreSubscriptionType(p);
        final subType =
            (p.id == _iosMonthlyProductId || p.id == _iosYearlyProductId)
            ? idSubType
            : periodSubType ?? idSubType;
        if (periodSubType != null && periodSubType != idSubType) {
          debugPrint(
            '[SubscriptionManager] Product config mismatch ${p.id}: id=$idSubType, period=$periodSubType, price=${p.price}. Using product ID.',
          );
        }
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

  String? _appStoreSubscriptionType(ProductDetails product) {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
      if (product is AppStoreProductDetails) {
        final period = product.skProduct.subscriptionPeriod;
        if (period == null) return null;
        return _subscriptionPeriodType(
          unit: period.unit,
          units: period.numberOfUnits,
        );
      }
      if (product is AppStoreProduct2Details) {
        final period = product.sk2Product.subscription?.subscriptionPeriod;
        if (period == null) return null;
        return _subscriptionPeriodType(unit: period.unit, units: period.value);
      }
    }
    return null;
  }

  String? _subscriptionPeriodType({required Object unit, required int units}) {
    if (units == 1 &&
        (unit == SKSubscriptionPeriodUnit.year ||
            unit == SK2SubscriptionPeriodUnit.year)) {
      return 'yearly';
    }
    if (units == 12 &&
        (unit == SKSubscriptionPeriodUnit.month ||
            unit == SK2SubscriptionPeriodUnit.month)) {
      return 'yearly';
    }
    if (units == 1 &&
        (unit == SKSubscriptionPeriodUnit.month ||
            unit == SK2SubscriptionPeriodUnit.month)) {
      return 'monthly';
    }
    return null;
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
    if (!SessionService.instance.isLoggedIn) {
      debugPrint(
        '[SubscriptionManager] Ignoring purchase update while signed out: ${purchase.productID}',
      );
      if (purchase.pendingCompletePurchase) {
        _completePurchaseSilently(purchase);
      }
      return;
    }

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
    if (p == null) return _expectedMonthlyPriceLabel;
    if (_looksLikeYearlyPrice(p)) {
      debugPrint(
        '[SubscriptionManager] Monthly product ${p.id} returned ${p.price}. Expected $_expectedMonthlyPriceLabel. Check App Store Connect pricing.',
      );
      return _expectedMonthlyPriceLabel;
    }
    return p.price;
  }

  String getYearlyPrice() {
    final p = _yearlyProduct;
    if (p == null) return _expectedYearlyPriceLabel;
    return p.price;
  }

  bool _looksLikeYearlyPrice(ProductDetails product) {
    if (product.id != _iosMonthlyProductId) return false;
    return product.rawPrice >= 20;
  }

  Future<bool> subscribeMonthly() => _subscribe(_monthlyProduct);
  Future<bool> subscribeYearly() => _subscribe(_yearlyProduct);

  Future<bool> _subscribe(ProductDetails? product) async {
    if (!SessionService.instance.isLoggedIn) {
      debugPrint('[SubscriptionManager] Cannot subscribe while signed out');
      return false;
    }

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
