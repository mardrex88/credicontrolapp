import 'package:flutter_test/flutter_test.dart';
import 'package:credicontrol/models/loan.dart';
import 'package:credicontrol/services/loan_calculator.dart';

void main() {
  test('Loan calculator computes correct simple interest and installments', () {
    final result = LoanCalculator.calculate(
      amount: 10000,
      monthlyRatePercent: 10,
      termMonths: 5,
      startDate: DateTime(2026, 1, 1),
      paymentDay: 15,
      type: InterestType.simple,
    );

    expect(result.totalInterest, 5000);
    expect(result.totalPayable, 15000);
    expect(result.monthlyPayment, 3000);
    expect(result.schedule.length, 5);
  });

  test('El interes se causa mensual: al inicio ya debe 1 mes y es valido hasta el siguiente mes', () {
    final startDate = DateTime(2026, 1, 1);
    final loan = Loan(
      id: 'test_1',
      userId: 'user_1',
      clientId: 'client_1',
      clientName: 'Juan Perez',
      amount: 10000,
      interestRate: 10, // 10% mensual = 1000/mes
      termMonths: 6,
      monthlyPayment: 2666.66,
      totalPayable: 16000,
      totalPaid: 0,
      remainingBalance: 11000,
      principalRemaining: 10000,
      interestPaidTotal: 0,
      monthsInterestPaid: 0,
      partialInterestPaid: 0,
      lastInterestDate: startDate,
      status: 'active',
      startDate: startDate,
      paymentDay: 15,
      notes: '',
      createdAt: startDate,
    );

    // 1. Consulta el día de inicio (Día 0: 1 de Enero): ya debe 1 mes de interés
    final balanceDay0 = loan.calculateBalanceAtDate(startDate);
    expect(balanceDay0.principalRemaining, 10000.0);
    expect(balanceDay0.monthsAccrued, 1);
    expect(balanceDay0.accruedInterest, 1000.0);
    expect(balanceDay0.totalPending, 11000.0);
    expect(balanceDay0.currentPeriodEndDate, DateTime(2026, 2, 1));

    // 2. Consulta a mitad del mes (15 de Enero): el valor es válido hasta el siguiente mes
    final balanceDay15 = loan.calculateBalanceAtDate(DateTime(2026, 1, 15));
    expect(balanceDay15.principalRemaining, 10000.0);
    expect(balanceDay15.monthsAccrued, 1);
    expect(balanceDay15.accruedInterest, 1000.0);
    expect(balanceDay15.totalPending, 11000.0);

    // 3. Consulta al llegar al siguiente mes (1 de Febrero): genera el 2do mes de interés
    final balanceMonth2 = loan.calculateBalanceAtDate(DateTime(2026, 2, 1));
    expect(balanceMonth2.principalRemaining, 10000.0);
    expect(balanceMonth2.monthsAccrued, 2);
    expect(balanceMonth2.accruedInterest, 2000.0); // 2 meses * 1000
    expect(balanceMonth2.totalPending, 12000.0);

    // 4. Si durante el mes 1 pagó 1000 de interés y 2000 a capital (capital restante: 8000)
    final loanAfterPayment = Loan(
      id: 'test_1',
      userId: 'user_1',
      clientId: 'client_1',
      clientName: 'Juan Perez',
      amount: 10000,
      interestRate: 10,
      termMonths: 6,
      monthlyPayment: 2666.66,
      totalPayable: 16000,
      totalPaid: 3000,
      remainingBalance: 8000,
      principalRemaining: 8000, // Capital reducido a 8000
      interestPaidTotal: 1000,  // Cubrió el mes 1 de interés
      monthsInterestPaid: 1,    // 1 mes completo cubierto
      partialInterestPaid: 0,
      lastInterestDate: startDate,
      status: 'active',
      startDate: startDate,
      paymentDay: 15,
      notes: '',
      createdAt: startDate,
    );

    // El 1 de Febrero (mes 2), el nuevo mes de interés se basa en el capital adeudado (8000 * 10% = 800)
    final balanceMonth2WithAmortization = loanAfterPayment.calculateBalanceAtDate(DateTime(2026, 2, 1));
    expect(balanceMonth2WithAmortization.principalRemaining, 8000.0);
    expect(balanceMonth2WithAmortization.monthsAccrued, 2);
    expect(balanceMonth2WithAmortization.monthsPaid, 1);
    expect(balanceMonth2WithAmortization.monthsPending, 1);
    expect(balanceMonth2WithAmortization.accruedInterest, 800.0); // 8000 * 10%
    expect(balanceMonth2WithAmortization.totalPending, 8800.0);    // 8000 + 800
  });
}
