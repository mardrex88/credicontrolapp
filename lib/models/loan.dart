import 'package:cloud_firestore/cloud_firestore.dart';

class LoanBalanceDetails {
  final double principalRemaining;    // Capital prestado / adeudado
  final double accruedInterest;       // Interés mensual generado hasta el momento de la consulta
  final double totalPending;          // Saldo total = Capital adeudado + Interés generado
  final int monthsAccrued;            // Meses de interés causados hasta la fecha (inicia en 1)
  final int monthsPaid;               // Meses de interés cubiertos
  final int monthsPending;            // Meses de interés pendientes de pago
  final DateTime currentPeriodEndDate;// Fecha hasta la que es válido este interés antes de generar el siguiente mes

  LoanBalanceDetails({
    required this.principalRemaining,
    required this.accruedInterest,
    required this.totalPending,
    required this.monthsAccrued,
    required this.monthsPaid,
    required this.monthsPending,
    required this.currentPeriodEndDate,
  });
}

class Loan {
  final String id;
  final String userId;
  final String clientId;
  final String clientName;
  final String? portfolioId;
  final String? portfolioName;
  final double amount; // Monto inicial prestado
  final double interestRate; // e.g. 10 means 10% mensual
  final int termMonths;
  final double monthlyPayment;
  final double totalPayable;
  final double totalPaid;
  final double remainingBalance;
  final double principalRemaining; // Capital adeudado
  final double interestPaidTotal;  // Total acumulado pagado a intereses
  final int monthsInterestPaid;    // Meses completos de interés cubiertos
  final double partialInterestPaid;// Fracción de interés pagado del mes corriente
  final DateTime lastInterestDate; // Fecha del último corte de interés
  final String status; // 'active', 'paid', 'overdue'
  final DateTime startDate;
  final int paymentDay;
  final String notes;
  final DateTime createdAt;

  Loan({
    required this.id,
    required this.userId,
    required this.clientId,
    required this.clientName,
    this.portfolioId,
    this.portfolioName,
    required this.amount,
    required this.interestRate,
    required this.termMonths,
    required this.monthlyPayment,
    required this.totalPayable,
    required this.totalPaid,
    required this.remainingBalance,
    required this.principalRemaining,
    this.interestPaidTotal = 0.0,
    this.monthsInterestPaid = 0,
    this.partialInterestPaid = 0.0,
    required this.lastInterestDate,
    required this.status,
    required this.startDate,
    required this.paymentDay,
    required this.notes,
    required this.createdAt,
  });

  /// Calcula el saldo pendiente con corte mensual:
  /// - A partir de que se genera el préstamo (día 0) ya debe 1 mes de interés sobre el capital adeudado.
  /// - Ese valor es válido durante todo el mes hasta la fecha de corte del siguiente mes.
  /// - Al llegar el siguiente mes, se causa un nuevo mes de interés calculado sobre el capital adeudado en ese momento.
  LoanBalanceDetails calculateBalanceAtDate([DateTime? atDate]) {
    final now = atDate ?? DateTime.now();

    if (status == 'paid' || principalRemaining <= 0.01) {
      return LoanBalanceDetails(
        principalRemaining: 0.0,
        accruedInterest: 0.0,
        totalPending: 0.0,
        monthsAccrued: 0,
        monthsPaid: 0,
        monthsPending: 0,
        currentPeriodEndDate: now,
      );
    }

    // 1. Cálculo de meses causados: desde el inicio (día 0) ya debe 1 mes.
    // Cada mes calendario cumplido adiciona 1 mes de interés.
    int totalMonthsAccrued = 1;
    DateTime nextMonthCutoff = _addMonths(startDate, 1);

    while (!now.isBefore(nextMonthCutoff)) {
      totalMonthsAccrued++;
      nextMonthCutoff = _addMonths(startDate, totalMonthsAccrued);
    }

    // 2. Interés mensual sobre el capital adeudado actual
    final monthlyInterest = principalRemaining * (interestRate / 100.0);

    // 3. Meses pendientes de pago
    final pendingMonths = (totalMonthsAccrued - monthsInterestPaid).clamp(0, 9999);
    final baseInterest = pendingMonths * monthlyInterest;
    final cleanInterestDue = (baseInterest - partialInterestPaid).clamp(0.0, double.infinity);

    final total = principalRemaining + cleanInterestDue;

    return LoanBalanceDetails(
      principalRemaining: principalRemaining,
      accruedInterest: cleanInterestDue,
      totalPending: total,
      monthsAccrued: totalMonthsAccrued,
      monthsPaid: monthsInterestPaid,
      monthsPending: pendingMonths,
      currentPeriodEndDate: nextMonthCutoff,
    );
  }

  static DateTime _addMonths(DateTime date, int months) {
    var year = date.year;
    var month = date.month + months;
    while (month > 12) {
      month -= 12;
      year += 1;
    }
    final maxDay = DateTime(year, month + 1, 0).day;
    final targetDay = date.day > maxDay ? maxDay : date.day;
    return DateTime(year, month, targetDay, date.hour, date.minute, date.second);
  }

  double get currentTotalPending => calculateBalanceAtDate().totalPending;
  double get currentAccruedInterest => calculateBalanceAtDate().accruedInterest;

  factory Loan.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    final originalAmount = (data['amount'] as num?)?.toDouble() ?? 0.0;
    final initialStartDate = (data['startDate'] as Timestamp?)?.toDate() ?? DateTime.now();

    return Loan(
      id: doc.id,
      userId: data['userId'] ?? '',
      clientId: data['clientId'] ?? '',
      clientName: data['clientName'] ?? '',
      portfolioId: data['portfolioId'] as String?,
      portfolioName: data['portfolioName'] as String?,
      amount: originalAmount,
      interestRate: (data['interestRate'] as num?)?.toDouble() ?? 0.0,
      termMonths: (data['termMonths'] as num?)?.toInt() ?? 1,
      monthlyPayment: (data['monthlyPayment'] as num?)?.toDouble() ?? 0.0,
      totalPayable: (data['totalPayable'] as num?)?.toDouble() ?? 0.0,
      totalPaid: (data['totalPaid'] as num?)?.toDouble() ?? 0.0,
      remainingBalance: (data['remainingBalance'] as num?)?.toDouble() ?? 0.0,
      principalRemaining: (data['principalRemaining'] as num?)?.toDouble() ?? originalAmount,
      interestPaidTotal: (data['interestPaidTotal'] as num?)?.toDouble() ?? 0.0,
      monthsInterestPaid: (data['monthsInterestPaid'] as num?)?.toInt() ?? 0,
      partialInterestPaid: (data['partialInterestPaid'] as num?)?.toDouble() ?? 0.0,
      lastInterestDate: (data['lastInterestDate'] as Timestamp?)?.toDate() ?? initialStartDate,
      status: data['status'] ?? 'active',
      startDate: initialStartDate,
      paymentDay: (data['paymentDay'] as num?)?.toInt() ?? 1,
      notes: data['notes'] ?? '',
      createdAt: (data['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'userId': userId,
      'clientId': clientId,
      'clientName': clientName,
      if (portfolioId != null && portfolioId!.isNotEmpty) 'portfolioId': portfolioId,
      if (portfolioName != null && portfolioName!.isNotEmpty) 'portfolioName': portfolioName,
      'amount': amount,
      'interestRate': interestRate,
      'termMonths': termMonths,
      'monthlyPayment': monthlyPayment,
      'totalPayable': totalPayable,
      'totalPaid': totalPaid,
      'remainingBalance': remainingBalance,
      'principalRemaining': principalRemaining,
      'interestPaidTotal': interestPaidTotal,
      'monthsInterestPaid': monthsInterestPaid,
      'partialInterestPaid': partialInterestPaid,
      'lastInterestDate': Timestamp.fromDate(lastInterestDate),
      'status': status,
      'startDate': Timestamp.fromDate(startDate),
      'paymentDay': paymentDay,
      'notes': notes,
      'createdAt': Timestamp.fromDate(createdAt),
    };
  }
}
