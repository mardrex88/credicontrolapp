import 'package:cloud_firestore/cloud_firestore.dart';

class PortfolioBalanceResult {
  final double initialCapital;
  final double currentBalance;
  final double totalDisbursed;
  final double totalCollected;

  const PortfolioBalanceResult({
    required this.initialCapital,
    required this.currentBalance,
    required this.totalDisbursed,
    required this.totalCollected,
  });
}

class Portfolio {
  static const double maxAmount = 10000000000.0;
  static const String statusActive = 'active';
  static const String statusInactive = 'inactive';

  final String id;
  final String userId;
  final String name;
  final String description;
  final double initialCapital;
  final double currentBalance;
  final double totalDisbursed;
  final double totalCollected;
  final String status;
  final bool isDefault;
  final DateTime createdAt;
  final DateTime? updatedAt;

  const Portfolio({
    required this.id,
    required this.userId,
    required this.name,
    required this.description,
    required this.initialCapital,
    required this.currentBalance,
    required this.totalDisbursed,
    required this.totalCollected,
    required this.status,
    required this.isDefault,
    required this.createdAt,
    this.updatedAt,
  });

  bool get isActive => status == statusActive;

  factory Portfolio.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    final initial = (data['initialCapital'] as num?)?.toDouble() ?? 0.0;
    return Portfolio(
      id: doc.id,
      userId: data['userId'] ?? '',
      name: data['name'] ?? '',
      description: data['description'] ?? '',
      initialCapital: initial,
      currentBalance: (data['currentBalance'] as num?)?.toDouble() ?? initial,
      totalDisbursed: (data['totalDisbursed'] as num?)?.toDouble() ?? 0.0,
      totalCollected: (data['totalCollected'] as num?)?.toDouble() ?? 0.0,
      status: data['status'] == statusInactive ? statusInactive : statusActive,
      isDefault: data['isDefault'] == true,
      createdAt: (data['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      updatedAt: (data['updatedAt'] as Timestamp?)?.toDate(),
    );
  }

  /// Pure payload builder strictly matching `isValidPortfolio` in firestore.rules.
  static Map<String, dynamic> buildCreatePayload({
    required String userId,
    required String name,
    required double initialCapital,
    String description = '',
    bool isDefault = false,
    Object? timestampValue,
  }) {
    final cleanName = name.trim();
    final cleanDescription = description.trim();
    if (cleanName.isEmpty || cleanName.length > 100) {
      throw ArgumentError('El nombre de la cartera debe tener entre 1 y 100 caracteres.');
    }
    if (cleanDescription.length > 500) {
      throw ArgumentError('La descripción no puede superar 500 caracteres.');
    }
    if (initialCapital < 0 || initialCapital > maxAmount) {
      throw ArgumentError('El capital inicial debe ser mayor o igual a cero.');
    }

    final ts = timestampValue ?? FieldValue.serverTimestamp();
    return {
      'userId': userId,
      'name': cleanName,
      'description': cleanDescription,
      'initialCapital': initialCapital,
      'currentBalance': initialCapital,
      'totalDisbursed': 0.0,
      'totalCollected': 0.0,
      'status': statusActive,
      'isDefault': isDefault,
      'createdAt': ts,
      'updatedAt': ts,
    };
  }

  static double _roundMoney(double value) {
    return (value * 100).roundToDouble() / 100.0;
  }

  /// Computes updated balance when disbursing a loan from this portfolio.
  PortfolioBalanceResult computeDisbursement(double loanAmount) {
    if (!isActive) {
      throw StateError('La cartera "$name" está inactiva.');
    }
    if (loanAmount <= 0) {
      throw ArgumentError('El monto del préstamo debe ser mayor a cero.');
    }
    final available = _roundMoney(currentBalance);
    final requiredAmount = _roundMoney(loanAmount);
    if (available + 0.001 < requiredAmount) {
      throw StateError('Saldo insuficiente en la cartera "$name".');
    }
    final nextBalance = _roundMoney(available - requiredAmount).clamp(0.0, maxAmount);
    return PortfolioBalanceResult(
      initialCapital: initialCapital,
      currentBalance: nextBalance,
      totalDisbursed: _roundMoney(totalDisbursed + requiredAmount),
      totalCollected: totalCollected,
    );
  }

  /// Computes updated balance when collecting a loan payment into this portfolio.
  PortfolioBalanceResult computeCollection(double amountPaid) {
    if (amountPaid <= 0) {
      throw ArgumentError('El monto abonado debe ser mayor a cero.');
    }
    final paid = _roundMoney(amountPaid);
    return PortfolioBalanceResult(
      initialCapital: initialCapital,
      currentBalance: _roundMoney(currentBalance + paid),
      totalDisbursed: totalDisbursed,
      totalCollected: _roundMoney(totalCollected + paid),
    );
  }

  /// Computes updated balance when depositing (+delta) or withdrawing (-delta) capital.
  PortfolioBalanceResult computeCapitalAdjustment(double deltaAmount) {
    if (deltaAmount == 0) {
      throw ArgumentError('El monto del ajuste debe ser distinto de cero.');
    }
    final nextBalance = _roundMoney(currentBalance + deltaAmount);
    final nextInitial = _roundMoney(initialCapital + deltaAmount).clamp(0.0, maxAmount);
    if (nextBalance < 0) {
      throw StateError('Saldo disponible insuficiente para realizar este retiro.');
    }
    if (nextBalance > maxAmount) {
      throw StateError('El saldo supera el límite permitido.');
    }
    return PortfolioBalanceResult(
      initialCapital: nextInitial,
      currentBalance: nextBalance,
      totalDisbursed: totalDisbursed,
      totalCollected: totalCollected,
    );
  }
}
