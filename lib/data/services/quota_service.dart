import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/http.dart' as http;
import '../../core/locale/app_localizations_lookup.dart';
import 'session_service.dart';
import 'cloud_service.dart';

class SubscriptionStatus {
  static const int freeMonthlyLimit = 100;

  final bool isPremium;
  final String? subscriptionType;
  final int subscriptionExpiry;
  final int monthCount;
  final int monthlyLimit;

  const SubscriptionStatus({
    this.isPremium = false,
    this.subscriptionType,
    this.subscriptionExpiry = 0,
    this.monthCount = 0,
    this.monthlyLimit = freeMonthlyLimit,
  });

  bool get hasActivePremium {
    if (!isPremium || subscriptionExpiry <= 0) return false;
    final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    return subscriptionExpiry > nowSec;
  }

  bool get canRecord => hasActivePremium || monthCount < monthlyLimit;

  int get remainingFree => (monthlyLimit - monthCount).clamp(0, monthlyLimit);

  String get displayLimit =>
      hasActivePremium ? 'Unlimited' : '$remainingFree / $monthlyLimit';

  SubscriptionStatus copyWith({
    bool? isPremium,
    String? subscriptionType,
    int? subscriptionExpiry,
    int? monthCount,
    int? monthlyLimit,
  }) {
    return SubscriptionStatus(
      isPremium: isPremium ?? this.isPremium,
      subscriptionType: subscriptionType ?? this.subscriptionType,
      subscriptionExpiry: subscriptionExpiry ?? this.subscriptionExpiry,
      monthCount: monthCount ?? this.monthCount,
      monthlyLimit: monthlyLimit ?? this.monthlyLimit,
    );
  }
}

class QuotaService {
  QuotaService._();
  static final QuotaService instance = QuotaService._();

  static const String _prefKeyMonthCount = 'quota_month_count';
  static const String _prefKeyMonth = 'quota_month';
  static const String _prefKeyIsPremium = 'quota_is_premium';
  static const String _prefKeySubType = 'quota_sub_type';
  static const String _prefKeySubExpiry = 'quota_sub_expiry';

  SubscriptionStatus _status = const SubscriptionStatus();
  SubscriptionStatus get status => _status;
  String? _lastSubscriptionErrorMessage;
  String? get lastSubscriptionErrorMessage => _lastSubscriptionErrorMessage;

  // 当 sync 返回 BOUND_TO_OTHER_ACCOUNT 时，服务端附带的一次性换绑 token + 原账号提示，
  // 供 paywall 弹确认框引导用户把会员从原账号转移到当前账号。
  String? _lastRebindToken;
  String? get lastRebindToken => _lastRebindToken;
  String? _lastBoundAccountIdHint;
  String? get lastBoundAccountIdHint => _lastBoundAccountIdHint;
  Future<void>? _refreshInFlight;

  void Function(SubscriptionStatus)? onStatusChanged;

  Future<void> init() => refreshForCurrentUser();

  Future<void> refreshForCurrentUser() async {
    final activeRefresh = _refreshInFlight;
    if (activeRefresh != null) {
      await activeRefresh;
      return;
    }

    final refresh = _refreshForCurrentUser();
    _refreshInFlight = refresh;
    try {
      await refresh;
    } finally {
      if (identical(_refreshInFlight, refresh)) {
        _refreshInFlight = null;
      }
    }
  }

  Future<void> _refreshForCurrentUser() async {
    if (_getUserId() == 'anonymous') {
      await resetForSignedOut();
      return;
    }
    await _resetIfNewMonth();
    await syncSubscriptionFromBackend();
    await _syncWithServer();
  }

  Future<void> resetForSignedOut() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefKeyIsPremium, false);
    await prefs.remove(_prefKeySubType);
    await prefs.remove(_prefKeySubExpiry);
    await prefs.setInt(_prefKeyMonthCount, 0);
    await prefs.setString(_prefKeyMonth, _monthString());
    _notify(const SubscriptionStatus());
  }

  Future<void> _resetIfNewMonth() async {
    final prefs = await SharedPreferences.getInstance();
    final month = _monthString();
    final storedMonth = prefs.getString(_prefKeyMonth) ?? '';
    if (storedMonth != month) {
      await prefs.setInt(_prefKeyMonthCount, 0);
      await prefs.setString(_prefKeyMonth, month);
    }
    _status = SubscriptionStatus(
      isPremium: prefs.getBool(_prefKeyIsPremium) ?? false,
      subscriptionType: prefs.getString(_prefKeySubType),
      subscriptionExpiry: prefs.getInt(_prefKeySubExpiry) ?? 0,
      monthCount: prefs.getInt(_prefKeyMonthCount) ?? 0,
      monthlyLimit: SubscriptionStatus.freeMonthlyLimit,
    );
  }

  String _monthString() {
    return '${DateTime.now().year}-${DateTime.now().month.toString().padLeft(2, '0')}';
  }

  int _freeLimitFromServer(dynamic value) {
    final serverLimit = switch (value) {
      int v => v,
      num v => v.toInt(),
      _ => null,
    };
    if (serverLimit == null || serverLimit <= 0) {
      return SubscriptionStatus.freeMonthlyLimit;
    }
    return serverLimit.clamp(0, SubscriptionStatus.freeMonthlyLimit).toInt();
  }

  int? _intFromJson(dynamic value) {
    return switch (value) {
      int v => v,
      num v => v.toInt(),
      String v => int.tryParse(v),
      _ => null,
    };
  }

  Future<void> _syncWithServer() async {
    final cloud = CloudService.instance;
    final userId = _getUserId();
    if (userId == 'anonymous') {
      await resetForSignedOut();
      return;
    }
    if (!cloud.isConfigured) return;

    try {
      final resp = await http
          .get(
            Uri.parse('${cloud.baseUrl}/api/voice/can-use'),
            headers: {'Authorization': 'Bearer ${_getUserId()}'},
          )
          .timeout(const Duration(seconds: 10));

      if (resp.statusCode == 200) {
        final json = jsonDecode(resp.body) as Map<String, dynamic>;
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool(
          _prefKeyIsPremium,
          json['isPremium'] as bool? ?? false,
        );
        final newCount = json['count'] as int? ?? 0;
        await prefs.setInt(_prefKeyMonthCount, newCount);
        await prefs.setString(_prefKeyMonth, _monthString());
        _notify(
          SubscriptionStatus(
            isPremium: json['isPremium'] as bool? ?? false,
            subscriptionType: _status.subscriptionType,
            subscriptionExpiry: _status.subscriptionExpiry,
            monthCount: newCount,
            monthlyLimit: _freeLimitFromServer(json['limit']),
          ),
        );
      }
    } catch (_) {}
  }

  Future<bool> checkCanRecord() async {
    if (_status.hasActivePremium) return true;
    if (_status.monthCount < _status.monthlyLimit) return true;

    await _syncWithServer();
    return _status.canRecord;
  }

  Future<void> recordUsage() async {
    if (_status.hasActivePremium) return;

    final prefs = await SharedPreferences.getInstance();
    final newCount = (_status.monthCount + 1);
    await prefs.setInt(_prefKeyMonthCount, newCount);
    await prefs.setString(_prefKeyMonth, _monthString());
    _notify(_status.copyWith(monthCount: newCount));

    final cloud = CloudService.instance;
    if (!cloud.isConfigured) return;
    try {
      await http
          .post(
            Uri.parse('${cloud.baseUrl}/api/voice/record'),
            headers: {'Authorization': 'Bearer ${_getUserId()}'},
          )
          .timeout(const Duration(seconds: 10));
    } catch (_) {}
  }

  Future<void> syncSubscriptionFromBackend() async {
    if (_getUserId() == 'anonymous') {
      await resetForSignedOut();
      return;
    }

    final cloud = CloudService.instance;
    if (!cloud.isConfigured) return;

    try {
      final resp = await http
          .get(
            Uri.parse('${cloud.baseUrl}/api/subscription/status'),
            headers: {'Authorization': 'Bearer ${_getUserId()}'},
          )
          .timeout(const Duration(seconds: 10));

      if (resp.statusCode == 200) {
        final json = jsonDecode(resp.body) as Map<String, dynamic>;
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool(
          _prefKeyIsPremium,
          json['isPremium'] as bool? ?? false,
        );
        await prefs.setString(
          _prefKeySubType,
          json['subscriptionType'] as String? ?? '',
        );
        await prefs.setInt(
          _prefKeySubExpiry,
          json['subscriptionExpiry'] as int? ?? 0,
        );
        _notify(
          SubscriptionStatus(
            isPremium: json['isPremium'] as bool? ?? false,
            subscriptionType: json['subscriptionType'] as String?,
            subscriptionExpiry: json['subscriptionExpiry'] as int? ?? 0,
            monthCount: _status.monthCount,
            monthlyLimit: SubscriptionStatus.freeMonthlyLimit,
          ),
        );
      }
    } catch (_) {}
  }

  Future<bool> applySubscription({
    required bool isPremium,
    String? subscriptionType,
    String? purchaseToken,
    String? platform,
    String? productId,
    String? purchaseId,
    String? verificationData,
    String? appleOriginalTransactionId,
  }) async {
    _lastSubscriptionErrorMessage = null;
    _lastRebindToken = null;
    _lastBoundAccountIdHint = null;
    debugPrint(
      '[QuotaService] applySubscription: userId=${_getUserId()}, platform=$platform, '
      'productId=$productId, isPremium=$isPremium, '
      'subType=$subscriptionType',
    );
    if (_getUserId() == 'anonymous') {
      debugPrint('[QuotaService] applySubscription: anonymous user, abort');
      await resetForSignedOut();
      return false;
    }

    final cloud = CloudService.instance;
    if (!cloud.isConfigured) {
      debugPrint(
        '[QuotaService] applySubscription: cloud not configured, aborting grant',
      );
      _lastSubscriptionErrorMessage = appL10n().purchaseFailedRetry;
      return false;
    }

    debugPrint(
      '[QuotaService] applySubscription: PATCH ${cloud.baseUrl}/api/subscription/sync',
    );
    final uri = Uri.parse('${cloud.baseUrl}/api/subscription/sync');
    final headers = {
      'Authorization': 'Bearer ${_getUserId()}',
      'Content-Type': 'application/json',
    };
    final body = jsonEncode({
      'isPremium': isPremium,
      'subscriptionType': subscriptionType,
      'purchaseToken': purchaseToken,
      'platform': platform,
      'productId': productId,
      'purchaseId': purchaseId,
      'verificationData': verificationData,
      'appleOriginalTransactionId': appleOriginalTransactionId,
    });

    // Retry transient network errors (e.g. TLS handshake interruptions).
    http.Response? resp;
    for (var attempt = 1; attempt <= 3; attempt++) {
      try {
        final candidate = await http
            .patch(uri, headers: headers, body: body)
            .timeout(const Duration(seconds: 10));
        if (candidate.statusCode >= 500 && attempt < 3) {
          debugPrint(
            '[QuotaService] applySubscription: attempt $attempt '
            'server error ${candidate.statusCode}, retrying',
          );
          await Future.delayed(const Duration(seconds: 1));
          continue;
        }
        resp = candidate;
        break;
      } catch (e) {
        debugPrint(
          '[QuotaService] applySubscription: attempt $attempt network error: $e',
        );
        if (attempt < 3) {
          await Future.delayed(const Duration(seconds: 1));
          continue;
        }
        debugPrint('[QuotaService] subscription sync error after retries: $e');
        _lastSubscriptionErrorMessage = appL10n().purchaseFailedRetry;
        await syncSubscriptionFromBackend();
        return false;
      }
    }

    try {
      final response = resp!;
      final bodyPreview = response.body.length > 500
          ? '${response.body.substring(0, 500)}...(${response.body.length} chars)'
          : response.body;
      debugPrint(
        '[QuotaService] applySubscription: response status=${response.statusCode}, '
        'body=$bodyPreview',
      );

      if (response.statusCode < 200 || response.statusCode >= 300) {
        debugPrint(
          '[QuotaService] subscription sync failed: ${response.statusCode} ${response.body}',
        );
        _lastSubscriptionErrorMessage = _subscriptionErrorMessage(
          response.body,
        );
        await syncSubscriptionFromBackend();
        return false;
      }

      final json = jsonDecode(response.body) as Map<String, dynamic>;
      final serverIsPremium = json['isPremium'] as bool? ?? isPremium;
      debugPrint(
        '[QuotaService] applySubscription: serverIsPremium=$serverIsPremium '
        '(requested isPremium=$isPremium)',
      );
      if (isPremium && !serverIsPremium) {
        debugPrint(
          '[QuotaService] applySubscription: server did NOT grant premium, '
          'returning false',
        );
        await syncSubscriptionFromBackend();
        return false;
      }

      final serverExpiry = _intFromJson(json['subscriptionExpiry']);
      final nowSeconds = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      if (serverIsPremium &&
          (serverExpiry == null || serverExpiry <= nowSeconds)) {
        debugPrint(
          '[QuotaService] applySubscription: server returned no active expiry',
        );
        _lastSubscriptionErrorMessage = appL10n().purchaseFailedRetry;
        await syncSubscriptionFromBackend();
        return false;
      }

      await _storeSubscriptionStatus(
        isPremium: serverIsPremium,
        subscriptionType:
            json['subscriptionType'] as String? ?? subscriptionType,
        // A premium grant must always carry the server-authoritative expiry.
        // Never fall back to a client estimate if an old backend omits it.
        subscriptionExpiry: serverExpiry,
      );
      debugPrint(
        '[QuotaService] applySubscription: SUCCESS, premium stored locally',
      );
      return true;
    } catch (e) {
      debugPrint('[QuotaService] subscription sync error: $e');
      _lastSubscriptionErrorMessage = appL10n().purchaseFailedRetry;
      await syncSubscriptionFromBackend();
      return false;
    }
  }

  String _subscriptionErrorMessage(String body) {
    final l10n = appL10n();
    try {
      final json = jsonDecode(body) as Map<String, dynamic>;
      final code = json['code'] as String?;
      switch (code) {
        case 'APPLE_SUBSCRIPTION_BOUND_TO_OTHER_ACCOUNT':
          // 服务端附带一次性换绑 token：透传给 paywall 弹确认框。
          _lastRebindToken = (json['rebindToken'] as String?)?.trim();
          _lastBoundAccountIdHint = (json['boundAccountId'] as String?)?.trim();
          return l10n.appleSubscriptionBoundToOtherAccount;
        case 'APPLE_SUBSCRIPTION_ACCOUNT_MISMATCH':
          return l10n.appleSubscriptionBoundToOtherAccount;
        case 'APPLE_SUBSCRIPTION_EXPIRED':
          return l10n.appleSubscriptionExpired;
        case 'APPLE_SUBSCRIPTION_CANNOT_VERIFY':
        case 'APPLE_SUBSCRIPTION_MISSING_TRANSACTION':
        case 'APPLE_SUBSCRIPTION_PRODUCT_MISMATCH':
          return l10n.appleSubscriptionCannotVerify;
      }
      final serverMessage = (json['error'] as String?)?.trim();
      if (serverMessage != null && serverMessage.isNotEmpty) {
        return serverMessage;
      }
    } catch (_) {}
    return l10n.purchaseFailedRetry;
  }

  /// 把一份已绑在别的账号的 Apple 订阅转移到当前账号（换绑）。
  /// 用 sync 返回的 [lastRebindToken]；成功后同步本地会员态。
  /// 返回是否换绑成功。失败时设置 [lastSubscriptionErrorMessage]。
  Future<bool> rebindSubscription(String rebindToken) async {
    _lastSubscriptionErrorMessage = null;
    final token = rebindToken.trim();
    if (token.isEmpty || _getUserId() == 'anonymous') {
      return false;
    }
    final cloud = CloudService.instance;
    if (!cloud.isConfigured) {
      return false;
    }
    final uri = Uri.parse('${cloud.baseUrl}/api/subscription/rebind');
    final headers = {
      'Authorization': 'Bearer ${_getUserId()}',
      'Content-Type': 'application/json',
    };
    final body = jsonEncode({'rebindToken': token});
    http.Response? resp;
    try {
      resp = await http
          .post(uri, headers: headers, body: body)
          .timeout(const Duration(seconds: 10));
    } catch (e) {
      debugPrint('[QuotaService] rebindSubscription network error: $e');
      _lastSubscriptionErrorMessage = appL10n().purchaseFailedRetry;
      return false;
    }
    debugPrint(
      '[QuotaService] rebindSubscription: response status=${resp.statusCode}, '
      'body=${resp.body.length > 300 ? '${resp.body.substring(0, 300)}...' : resp.body}',
    );
    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      _lastSubscriptionErrorMessage = _subscriptionErrorMessage(resp.body);
      await syncSubscriptionFromBackend();
      _lastRebindToken = null;
      return false;
    }
    // 换绑成功，清理 token 并从服务端同步最新会员态。
    _lastRebindToken = null;
    _lastBoundAccountIdHint = null;
    await syncSubscriptionFromBackend();
    return true;
  }

  Future<void> _storeSubscriptionStatus({
    required bool isPremium,
    String? subscriptionType,
    int? subscriptionExpiry,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final nextType = isPremium
        ? (subscriptionType?.isNotEmpty == true
              ? subscriptionType
              : _status.subscriptionType)
        : null;
    final nextExpiry = isPremium
        ? (subscriptionExpiry ?? _status.subscriptionExpiry)
        : 0;

    await prefs.setBool(_prefKeyIsPremium, isPremium);
    if (nextType == null || nextType.isEmpty) {
      await prefs.remove(_prefKeySubType);
    } else {
      await prefs.setString(_prefKeySubType, nextType);
    }
    if (nextExpiry <= 0) {
      await prefs.remove(_prefKeySubExpiry);
    } else {
      await prefs.setInt(_prefKeySubExpiry, nextExpiry);
    }

    _notify(
      SubscriptionStatus(
        isPremium: isPremium,
        subscriptionType: nextType,
        subscriptionExpiry: nextExpiry,
        monthCount: _status.monthCount,
        monthlyLimit: _status.monthlyLimit,
      ),
    );
  }

  String _getUserId() {
    return SessionService.instance.currentUserId;
  }

  void _notify(SubscriptionStatus s) {
    _status = s;
    onStatusChanged?.call(s);
  }
}
