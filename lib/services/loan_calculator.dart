import 'dart:math';

enum InterestType {
  simple, // Interés simple mensual (frecuente en préstamos y microcréditos)
  french, // Sistema Francés / Cuota nivelada con amortización
}

class LoanCalculationResult {
  final double monthlyPayment;
  final double totalInterest;
  final double totalPayable;
  final List<InstallmentSchedule> schedule;

  LoanCalculationResult({
    required this.monthlyPayment,
    required this.totalInterest,
    required this.totalPayable,
    required this.schedule,
  });
}

class InstallmentSchedule {
  final int number;
  final DateTime dueDate;
  final double payment;
  final double principal;
  final double interest;
  final double remainingBalance;

  InstallmentSchedule({
    required this.number,
    required this.dueDate,
    required this.payment,
    required this.principal,
    required this.interest,
    required this.remainingBalance,
  });
}

class LoanCalculator {
  static LoanCalculationResult calculate({
    required double amount,
    required double monthlyRatePercent,
    required int termMonths,
    required DateTime startDate,
    required int paymentDay,
    InterestType type = InterestType.simple,
  }) {
    if (amount <= 0 || termMonths <= 0) {
      return LoanCalculationResult(
        monthlyPayment: 0,
        totalInterest: 0,
        totalPayable: 0,
        schedule: [],
      );
    }

    final r = monthlyRatePercent / 100.0;
    double monthlyPayment;
    double totalInterest;
    double totalPayable;
    final List<InstallmentSchedule> schedule = [];

    if (type == InterestType.simple) {
      final monthlyInterest = amount * r;
      totalInterest = monthlyInterest * termMonths;
      totalPayable = amount + totalInterest;
      monthlyPayment = totalPayable / termMonths;

      final monthlyPrincipal = amount / termMonths;
      double balance = totalPayable;

      for (int i = 1; i <= termMonths; i++) {
        balance -= monthlyPayment;
        final dueDate = _getNextDueDate(startDate, i, paymentDay);
        schedule.add(
          InstallmentSchedule(
            number: i,
            dueDate: dueDate,
            payment: monthlyPayment,
            principal: monthlyPrincipal,
            interest: monthlyInterest,
            remainingBalance: balance < 0.01 ? 0.0 : balance,
          ),
        );
      }
    } else {
      if (r == 0) {
        monthlyPayment = amount / termMonths;
        totalInterest = 0;
        totalPayable = amount;
      } else {
        monthlyPayment = (amount * r * pow(1 + r, termMonths)) / (pow(1 + r, termMonths) - 1);
        totalPayable = monthlyPayment * termMonths;
        totalInterest = totalPayable - amount;
      }

      double balance = amount;
      for (int i = 1; i <= termMonths; i++) {
        final interestPart = balance * r;
        final principalPart = monthlyPayment - interestPart;
        balance -= principalPart;
        final dueDate = _getNextDueDate(startDate, i, paymentDay);
        schedule.add(
          InstallmentSchedule(
            number: i,
            dueDate: dueDate,
            payment: monthlyPayment,
            principal: principalPart,
            interest: interestPart,
            remainingBalance: balance < 0.01 ? 0.0 : balance,
          ),
        );
      }
    }

    return LoanCalculationResult(
      monthlyPayment: monthlyPayment,
      totalInterest: totalInterest,
      totalPayable: totalPayable,
      schedule: schedule,
    );
  }

  static DateTime _getNextDueDate(DateTime startDate, int monthOffset, int preferredDay) {
    var year = startDate.year;
    var month = startDate.month + monthOffset;
    while (month > 12) {
      month -= 12;
      year += 1;
    }
    final maxDayInMonth = DateTime(year, month + 1, 0).day;
    final targetDay = preferredDay > maxDayInMonth ? maxDayInMonth : preferredDay;
    return DateTime(year, month, targetDay);
  }
}
