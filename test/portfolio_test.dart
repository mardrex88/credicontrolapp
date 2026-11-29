import 'package:flutter_test/flutter_test.dart';
import 'package:credicontrol/models/portfolio.dart';

void main() {
  group('Portfolio balance control', () {
    Portfolio makePortfolio({
      double initialCapital = 50000,
      double currentBalance = 50000,
      double totalDisbursed = 0,
      double totalCollected = 0,
      String status = Portfolio.statusActive,
    }) {
      return Portfolio(
        id: 'port_1',
        userId: 'owner_1',
        name: 'Cartera Principal',
        description: 'Fondo principal',
        initialCapital: initialCapital,
        currentBalance: currentBalance,
        totalDisbursed: totalDisbursed,
        totalCollected: totalCollected,
        status: status,
        isDefault: true,
        createdAt: DateTime(2026, 1, 1),
      );
    }

    test('disbursement deducts loan amount from available balance and adds to totalDisbursed', () {
      final portfolio = makePortfolio(currentBalance: 50000, totalDisbursed: 0);
      final updated = portfolio.computeDisbursement(12000);

      expect(updated.currentBalance, 38000);
      expect(updated.totalDisbursed, 12000);
      expect(updated.totalCollected, 0);
    });

    test('disbursement allows exact full balance without negative floating-point residue', () {
      final portfolio = makePortfolio(currentBalance: 10000.55, totalDisbursed: 0);
      final updated = portfolio.computeDisbursement(10000.55);

      expect(updated.currentBalance, 0.0);
      expect(updated.totalDisbursed, 10000.55);
    });

    test('disbursement throws when balance is insufficient or portfolio is inactive', () {
      final lowBalance = makePortfolio(currentBalance: 5000);
      expect(() => lowBalance.computeDisbursement(10000), throwsStateError);

      final inactive = makePortfolio(currentBalance: 50000, status: Portfolio.statusInactive);
      expect(() => inactive.computeDisbursement(1000), throwsStateError);
    });

    test('collection adds collected payment back into available balance and totalCollected', () {
      final portfolio = makePortfolio(
        currentBalance: 38000,
        totalDisbursed: 12000,
        totalCollected: 0,
      );
      final updated = portfolio.computeCollection(3500);

      expect(updated.currentBalance, 41500);
      expect(updated.totalCollected, 3500);
      expect(updated.totalDisbursed, 12000);
    });

    test('capital adjustment deposits and withdraws safely without allowing negative balance', () {
      final portfolio = makePortfolio(initialCapital: 10000, currentBalance: 10000);
      final deposited = portfolio.computeCapitalAdjustment(5000);
      expect(deposited.initialCapital, 15000);
      expect(deposited.currentBalance, 15000);

      final withdrawn = portfolio.computeCapitalAdjustment(-4000);
      expect(withdrawn.initialCapital, 6000);
      expect(withdrawn.currentBalance, 6000);

      expect(() => portfolio.computeCapitalAdjustment(-15000), throwsStateError);
    });

    test('buildCreatePayload matches Firestore isValidPortfolio schema', () {
      const allowedFields = {
        'id',
        'userId',
        'name',
        'description',
        'initialCapital',
        'currentBalance',
        'totalDisbursed',
        'totalCollected',
        'status',
        'isDefault',
        'createdAt',
        'updatedAt',
      };
      const requiredFields = {
        'userId',
        'name',
        'initialCapital',
        'currentBalance',
        'totalDisbursed',
        'totalCollected',
        'status',
        'createdAt',
      };

      final payload = Portfolio.buildCreatePayload(
        userId: 'owner_123',
        name: '  Cartera Norte  ',
        initialCapital: 25000,
        description: 'Préstamos zona norte',
        timestampValue: 'SERVER_TS',
      );

      expect(payload.keys.toSet().difference(allowedFields), isEmpty);
      expect(requiredFields.difference(payload.keys.toSet()), isEmpty);
      expect(payload['name'], 'Cartera Norte');
      expect(payload['initialCapital'], 25000);
      expect(payload['currentBalance'], 25000);
      expect(payload['totalDisbursed'], 0.0);
      expect(payload['totalCollected'], 0.0);
      expect(payload['status'], 'active');
      expect(payload['isDefault'], false);
    });
  });
}
