import 'package:flutter_test/flutter_test.dart';
import 'package:chatbill/data/services/quota_service.dart';
import 'package:chatbill/data/services/subscription_manager.dart';

void main() {
  group('SubscriptionStatus', () {
    test('future server expiry grants premium access', () {
      final nowSeconds = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      final status = SubscriptionStatus(
        isPremium: true,
        subscriptionType: 'monthly',
        subscriptionExpiry: nowSeconds + 3600,
        monthCount: SubscriptionStatus.freeMonthlyLimit,
      );

      expect(status.hasActivePremium, isTrue);
      expect(status.canRecord, isTrue);
    });

    test('expired premium flag does not grant premium access', () {
      final nowSeconds = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      final status = SubscriptionStatus(
        isPremium: true,
        subscriptionType: 'monthly',
        subscriptionExpiry: nowSeconds - 1,
        monthCount: SubscriptionStatus.freeMonthlyLimit,
      );

      expect(status.hasActivePremium, isFalse);
      expect(status.canRecord, isFalse);
    });

    test('future expiry without server premium flag remains inactive', () {
      final nowSeconds = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      final status = SubscriptionStatus(
        isPremium: false,
        subscriptionExpiry: nowSeconds + 3600,
      );

      expect(status.hasActivePremium, isFalse);
    });
  });

  test('Apple app account token matches the server UUID contract', () {
    expect(
      appleAppAccountTokenForUserId('u_123456'),
      '07e59fe0-f25c-50f9-9c45-367ff96571d6',
    );
  });
}
