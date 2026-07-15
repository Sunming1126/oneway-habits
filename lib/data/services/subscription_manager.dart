import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:crypto/crypto.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';
import 'package:in_app_purchase_storekit/in_app_purchase_storekit.dart';
import 'package:in_app_purchase_storekit/store_kit_2_wrappers.dart';
import 'package:in_app_purchase_storekit/store_kit_wrappers.dart';
import 'quota_service.dart';
import 'session_service.dart';

@visibleForTesting
String appleAppAccountTokenForUserId(String userId) {
  final bytes = sha256.convert(utf8.encode('onesayhabits:$userId')).bytes;
  final uuidBytes = bytes.take(16).toList(growable: false);
  // StoreKit requires a UUID. Use a stable, one-way token so Apple can bind
  // the transaction to this app account without exposing the raw user ID.
  uuidBytes[6] = (uuidBytes[6] & 0x0f) | 0x50;
  uuidBytes[8] = (uuidBytes[8] & 0x3f) | 0x80;
  final hex = uuidBytes
      .map((value) => value.toRadixString(16).padLeft(2, '0'))
      .join();
  return '${hex.substring(0, 8)}-'
      '${hex.substring(8, 12)}-'
      '${hex.substring(12, 16)}-'
      '${hex.substring(16, 20)}-'
      '${hex.substring(20, 32)}';
}

enum SubscriptionEventType {
  purchaseStarted,
  purchasePending,
  purchaseSucceeded,
  purchaseRestored,
  purchaseCancelled,
  purchaseFailed,
  restoreStarted,
  restoreNotFound,
}

class SubscriptionEvent {
  final SubscriptionEventType type;
  final String? subscriptionType;
  final String? message;
  final bool alreadySubscribed;

  const SubscriptionEvent(
    this.type, {
    this.subscriptionType,
    this.message,
    this.alreadySubscribed = false,
  });
}

class SubscriptionManager {
  SubscriptionManager._();
  static final SubscriptionManager instance = SubscriptionManager._();

  /// App Store Connect subscription product IDs.
  /// 新独立 app（habits）的订阅商品，与原 onesay app 的 onesay_premium_*
  /// 完全隔离：两 app 订阅互不影响。
  static const String _iosMonthlyProductId = 'onesayhabits_premium_monthly';
  static const String _iosYearlyProductId = 'onesayhabits_premium_yearly';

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
  DateTime? _restoreRequestedAt;
  String? _activePurchaseProductId;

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
      if (kDebugMode &&
          !kIsWeb &&
          defaultTargetPlatform == TargetPlatform.iOS) {
        debugPrint(
          '[SubscriptionManager] Sandbox: sign in at Settings > App Store > Sandbox Account. '
          'If purchase shows canceled without payment UI, the sandbox Apple ID may already be subscribed.',
        );
      }

      if (SessionService.instance.isLoggedIn) {
        unawaited(QuotaService.instance.refreshForCurrentUser());
        unawaited(restorePurchases(silent: true));
      }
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
      debugPrint(
        '[SubscriptionManager] purchaseStream: status=${result.status}, '
        'productID=${result.productID}, purchaseID=${result.purchaseID}, '
        'pendingComplete=${result.pendingCompletePurchase}',
      );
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
        final isPremium = QuotaService.instance.status.hasActivePremium;
        debugPrint(
          '[SubscriptionManager] Purchase canceled: productID=${result.productID}, '
          'isPremium=$isPremium, activePurchase=$_activePurchaseProductId, '
          'errorCode=${result.error?.code}, errorMessage=${result.error?.message}',
        );
        if (isPremium) {
          debugPrint(
            '[SubscriptionManager] Sandbox hint: Apple ID likely already subscribed. '
            'Check Settings > Apple ID > Subscriptions, or use Restore Purchase.',
          );
        }
        onSubscriptionEvent?.call(
          SubscriptionEvent(
            SubscriptionEventType.purchaseCancelled,
            subscriptionType: _determineSubType(result),
            alreadySubscribed: isPremium,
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

  bool get _isHandlingRestoreFlow {
    final startedAt = _restoreRequestedAt;
    return startedAt != null &&
        DateTime.now().difference(startedAt) < const Duration(minutes: 2);
  }

  void _clearPurchaseFlow(PurchaseDetails purchase) {
    if (_activePurchaseProductId == purchase.productID) {
      _activePurchaseProductId = null;
    }
    if (_isHandlingRestoreFlow) {
      _restoreRequestedAt = null;
    }
  }

  Future<void> _handlePurchaseDetails(PurchaseDetails purchase) async {
    debugPrint(
      '[SubscriptionManager] _handlePurchaseDetails: productID=${purchase.productID}, '
      'status=${purchase.status}, loggedIn=${SessionService.instance.isLoggedIn}',
    );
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
    final isRestore =
        purchase.status == PurchaseStatus.restored && _isHandlingRestoreFlow;
    debugPrint(
      '[SubscriptionManager] handling: subType=$subType, isRestore=$isRestore, '
      'appleOrigTxId=${_appleOriginalTransactionId(purchase)}',
    );

    String? purchaseToken;
    if (purchase is GooglePlayPurchaseDetails) {
      purchaseToken = purchase.billingClientPurchase.purchaseToken;
    }

    final platform = !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS
        ? 'ios'
        : 'android';
    debugPrint(
      '[SubscriptionManager] calling applySubscription (platform=$platform)...',
    );
    final applied = await QuotaService.instance.applySubscription(
      isPremium: true,
      subscriptionType: subType,
      purchaseToken: purchaseToken,
      platform: platform,
      productId: purchase.productID,
      purchaseId: purchase.purchaseID,
      verificationData: purchase.verificationData.serverVerificationData,
      appleOriginalTransactionId: _appleOriginalTransactionId(purchase),
    );
    debugPrint(
      '[SubscriptionManager] applySubscription returned: applied=$applied',
    );

    if (purchase.pendingCompletePurchase) {
      try {
        await InAppPurchase.instance.completePurchase(purchase);
        debugPrint('[SubscriptionManager] completePurchase done');
      } catch (e) {
        debugPrint('[SubscriptionManager] completePurchase error: $e');
      }
    }

    if (!applied) {
      final errorMessage = QuotaService.instance.lastSubscriptionErrorMessage;
      debugPrint(
        '[SubscriptionManager] apply FAILED -> emitting '
        '${isRestore ? 'restoreNotFound' : 'purchaseFailed'}. '
        'errorMessage=$errorMessage',
      );
      _clearPurchaseFlow(purchase);
      onSubscriptionEvent?.call(
        SubscriptionEvent(
          isRestore
              ? SubscriptionEventType.restoreNotFound
              : SubscriptionEventType.purchaseFailed,
          subscriptionType: subType,
          message: errorMessage,
        ),
      );
      return;
    }

    debugPrint(
      '[SubscriptionManager] apply SUCCESS -> emitting '
      '${isRestore ? 'purchaseRestored' : 'purchaseSucceeded'}. '
      'isPremium=true, subType=$subType',
    );
    _clearPurchaseFlow(purchase);
    onSubscriptionChanged?.call(true, subType);
    onSubscriptionEvent?.call(
      SubscriptionEvent(
        isRestore
            ? SubscriptionEventType.purchaseRestored
            : SubscriptionEventType.purchaseSucceeded,
        subscriptionType: subType,
      ),
    );
  }

  String? _applicationUserName() {
    if (!SessionService.instance.isLoggedIn) return null;
    final userId = SessionService.instance.currentUserId.trim();
    if (userId.isEmpty || userId == 'anonymous') return null;
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
      return appleAppAccountTokenForUserId(userId);
    }
    return userId;
  }

  String? _appleOriginalTransactionId(PurchaseDetails purchase) {
    if (purchase is AppStorePurchaseDetails) {
      final transaction = purchase.skPaymentTransaction;
      return transaction.originalTransaction?.transactionIdentifier ??
          transaction.transactionIdentifier ??
          purchase.purchaseID;
    }
    if (purchase is SK2PurchaseDetails) {
      return purchase.purchaseID;
    }
    return null;
  }

  String getMonthlyPrice() {
    final p = _monthlyProduct;
    return p?.price ?? '—';
  }

  String getYearlyPrice() {
    final p = _yearlyProduct;
    return p?.price ?? '—';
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
      _activePurchaseProductId = product.id;
      _restoreRequestedAt = null;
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
          applicationUserName: _applicationUserName(),
          offerToken: offerToken,
        );
      } else {
        param = PurchaseParam(
          productDetails: product,
          applicationUserName: _applicationUserName(),
        );
      }

      final success = await InAppPurchase.instance.buyNonConsumable(
        purchaseParam: param,
      );
      debugPrint('[SubscriptionManager] buyNonConsumable: $success');
      if (!success) {
        _activePurchaseProductId = null;
        onSubscriptionEvent?.call(
          SubscriptionEvent(
            SubscriptionEventType.purchaseFailed,
            subscriptionType: _productSubType(product.id),
          ),
        );
      }
      return success;
    } catch (e) {
      _activePurchaseProductId = null;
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

  Future<void> restorePurchases({bool silent = false}) async {
    _restoreRequestedAt = DateTime.now();
    _activePurchaseProductId = null;
    if (!silent) {
      onSubscriptionEvent?.call(
        const SubscriptionEvent(SubscriptionEventType.restoreStarted),
      );
    }
    await InAppPurchase.instance.restorePurchases(
      applicationUserName: _applicationUserName(),
    );
  }

  Future<void> dispose() async {
    await _purchaseSub?.cancel();
  }
}
