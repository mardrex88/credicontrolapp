// CrediControl Loan Calculation Engine
// Regla: Interés mensual causado desde el día 0 (1 mes al inicio), válido hasta el siguiente mes
// donde genera el nuevo mes de interés sobre el capital adeudado.

export function addMonths(date, months) {
  const d = new Date(date.getTime());
  const expectedMonth = (d.getMonth() + months) % 12;
  d.setMonth(d.getMonth() + months);
  // Ajuste de fin de mes
  if (d.getMonth() !== expectedMonth && d.getMonth() !== (expectedMonth + 12) % 12) {
    d.setDate(0);
  }
  return d;
}

export function calculatePeriodsElapsed(startDate, queryDate) {
  const start = new Date(startDate);
  const query = new Date(queryDate);
  
  if (query < start) {
    return 1; // Al generarse ya debe 1 mes
  }

  let months = 0;
  let nextDate = addMonths(start, 1);
  while (query >= nextDate) {
    months++;
    nextDate = addMonths(start, months + 1);
  }

  // Desde el día 0 ya debe 1 mes, más 1 por cada mes calendario cumplido
  return 1 + months;
}

export function getCurrentPeriodEndDate(startDate, queryDate) {
  const start = new Date(startDate);
  const periods = calculatePeriodsElapsed(start, queryDate);
  return addMonths(start, periods);
}

export function calculateLoanBalance(loan, atDate = new Date()) {
  const principalRemaining = Number(loan.principalRemaining ?? loan.amount ?? 0);
  const interestRate = Number(loan.interestRate ?? 0);
  const startDate = loan.startDate?.toDate ? loan.startDate.toDate() : new Date(loan.startDate);
  const monthsInterestPaid = Number(loan.monthsInterestPaid ?? 0);
  const partialInterestPaid = Number(loan.partialInterestPaid ?? 0);
  const status = loan.status ?? 'active';

  if (status === 'paid' || principalRemaining <= 0.01) {
    return {
      principalRemaining: 0,
      accruedInterest: 0,
      totalPending: 0,
      monthsAccrued: 0,
      monthsPaid: monthsInterestPaid,
      monthsPending: 0,
      currentPeriodEndDate: atDate,
      monthlyInterest: 0
    };
  }

  // 1. Meses de interés causados a la fecha
  const totalMonthsAccrued = calculatePeriodsElapsed(startDate, atDate);
  const currentPeriodEndDate = getCurrentPeriodEndDate(startDate, atDate);

  // 2. Interés mensual sobre el capital adeudado actual
  const monthlyInterest = principalRemaining * (interestRate / 100);

  // 3. Meses pendientes de pago
  const pendingMonths = Math.max(0, totalMonthsAccrued - monthsInterestPaid);
  const baseInterest = pendingMonths * monthlyInterest;
  const cleanInterestDue = Math.max(0, baseInterest - partialInterestPaid);
  const totalPending = principalRemaining + cleanInterestDue;

  return {
    principalRemaining,
    accruedInterest: cleanInterestDue,
    totalPending,
    monthsAccrued: totalMonthsAccrued,
    monthsPaid: monthsInterestPaid,
    monthsPending: pendingMonths,
    currentPeriodEndDate,
    monthlyInterest
  };
}

export function calculateSimulation({ amount, interestRate, termMonths, startDate }) {
  const p = Number(amount);
  const r = Number(interestRate) / 100;
  const n = Number(termMonths);

  if (p <= 0 || n <= 0) {
    return { monthlyPayment: 0, totalInterest: 0, totalPayable: 0, schedule: [] };
  }

  const monthlyInterest = p * r;
  const totalInterest = monthlyInterest * n;
  const totalPayable = p + totalInterest;
  const monthlyPayment = totalPayable / n;

  const schedule = [];
  const start = new Date(startDate);
  let balance = totalPayable;

  for (let i = 1; i <= n; i++) {
    balance -= monthlyPayment;
    const dueDate = addMonths(start, i);
    schedule.push({
      installmentNumber: i,
      dueDate,
      monthlyPayment,
      principal: p / n,
      interest: monthlyInterest,
      remainingBalance: Math.max(0, balance)
    });
  }

  return {
    monthlyPayment,
    totalInterest,
    totalPayable,
    schedule
  };
}
