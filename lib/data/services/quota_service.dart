import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/http.dart' as http;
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

  bool get canRecord => isPremium || monthCount < monthlyLimit;

  int get remainingFree => (monthlyLimit - monthCount).clamp(0, monthlyLimit);

  String get displayLimit =>
      isPremium ? 'Unlimited' : '$remainingFree / $monthlyLimit';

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

  void Function(SubscriptionStatus)? onStatusChanged;

  Future<void> init() async {
    await _resetIfNewMonth();
    await _syncWithServer();
  }

  Future<void> refreshForCurrentUser() async {
    if (_getUserId() == 'anonymous') {
      await resetForSignedOut();
      return;
    }
    await _resetIfNewMonth();
    await _syncWithServer();
    await syncSubscriptionFromBackend();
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
    if (_status.isPremium) return true;
    if (_status.monthCount < _status.monthlyLimit) return true;

    await _syncWithServer();
    return _status.canRecord;
  }

  Future<void> recordUsage() async {
    if (_status.isPremium) return;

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

  Future<void> applySubscription({
    required bool isPremium,
    String? subscriptionType,
    int? subscriptionExpiry,
    String? purchaseToken,
    String? platform,
    String? productId,
    String? purchaseId,
    String? verificationData,
  }) async {
    if (_getUserId() == 'anonymous') {
      await resetForSignedOut();
      return;
    }

    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefKeyIsPremium, isPremium);
    if (subscriptionType != null) {
      await prefs.setString(_prefKeySubType, subscriptionType);
    }
    if (subscriptionExpiry != null) {
      await prefs.setInt(_prefKeySubExpiry, subscriptionExpiry);
    }
    _notify(
      _status.copyWith(
        isPremium: isPremium,
        subscriptionType: subscriptionType,
        subscriptionExpiry: subscriptionExpiry ?? _status.subscriptionExpiry,
      ),
    );

    final cloud = CloudService.instance;
    if (!cloud.isConfigured) return;
    try {
      await http
          .patch(
            Uri.parse('${cloud.baseUrl}/api/subscription/sync'),
            headers: {
              'Authorization': 'Bearer ${_getUserId()}',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({
              'isPremium': isPremium,
              'subscriptionType': subscriptionType,
              'subscriptionExpiry': subscriptionExpiry ?? 0,
              'purchaseToken': purchaseToken,
              'platform': platform,
              'productId': productId,
              'purchaseId': purchaseId,
              'verificationData': verificationData,
            }),
          )
          .timeout(const Duration(seconds: 10));
    } catch (_) {}
  }

  String _getUserId() {
    return SessionService.instance.currentUserId;
  }

  void _notify(SubscriptionStatus s) {
    _status = s;
    onStatusChanged?.call(s);
  }
}
