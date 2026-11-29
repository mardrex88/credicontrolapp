import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../models/loan.dart';
import '../../models/payment.dart';
import '../../services/firestore_service.dart';

class LoanDetailScreen extends StatefulWidget {
  final String loanId;

  const LoanDetailScreen({super.key, required this.loanId});

  @override
  State<LoanDetailScreen> createState() => _LoanDetailScreenState();
}

class _LoanDetailScreenState extends State<LoanDetailScreen> {
  final _firestoreService = FirestoreService();
  final currencyFormatter = NumberFormat.currency(locale: 'es_MX', symbol: '\$', decimalDigits: 2);
  final dateFormatter = DateFormat('dd/MM/yyyy');
  final dateTimeFormatter = DateFormat('dd/MM/yyyy HH:mm');

  void _showRecordPaymentDialog(BuildContext context, Loan loan, LoanBalanceDetails balance) {
    final amountController = TextEditingController(
      text: balance.totalPending < loan.monthlyPayment && balance.totalPending > 0
          ? balance.totalPending.toStringAsFixed(2)
          : loan.monthlyPayment.toStringAsFixed(2),
    );
    final notesController = TextEditingController();
    String paymentMethod = 'Efectivo';
    bool isSaving = false;

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final enteredAmount = double.tryParse(amountController.text) ?? 0.0;
            final interestPortion = enteredAmount >= balance.accruedInterest ? balance.accruedInterest : enteredAmount;
            final principalPortion = enteredAmount > balance.accruedInterest ? (enteredAmount - balance.accruedInterest) : 0.0;
            final projectedPrincipal = (balance.principalRemaining - principalPortion).clamp(0.0, double.infinity);

            return AlertDialog(
              title: const Row(
                children: [
                  Icon(Icons.payments_outlined, color: Colors.green),
                  SizedBox(width: 8),
                  Text('Registrar Pago de Cuota'),
                ],
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Cliente: ${loan.clientName}',
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.blue.shade50,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.blue.shade200),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text('Capital adeudado:', style: TextStyle(fontSize: 12, color: Colors.grey[800])),
                              Text(currencyFormatter.format(balance.principalRemaining), style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12)),
                            ],
                          ),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text('Interés mensual (${balance.monthsPending} ${balance.monthsPending == 1 ? "mes" : "meses"}):', style: TextStyle(fontSize: 12, color: Colors.grey[800])),
                              Text(currencyFormatter.format(balance.accruedInterest), style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12)),
                            ],
                          ),
                          const Divider(height: 10),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text('Total para liquidar hoy:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                              Text(currencyFormatter.format(balance.totalPending), style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Colors.blue.shade900)),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: amountController,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(
                        labelText: 'Monto a Abonar (\$)',
                        prefixIcon: Icon(Icons.attach_money),
                        border: OutlineInputBorder(),
                      ),
                      onChanged: (_) => setDialogState(() {}),
                    ),
                    const SizedBox(height: 8),

                    // Live breakdown of the entered amount
                    if (enteredAmount > 0)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                        decoration: BoxDecoration(
                          color: Colors.grey.shade100,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Desglose del abono:',
                              style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.grey[700]),
                            ),
                            const SizedBox(height: 4),
                            Text('• A Intereses: ${currencyFormatter.format(interestPortion)}', style: const TextStyle(fontSize: 11)),
                            Text('• A Capital: ${currencyFormatter.format(principalPortion)}', style: const TextStyle(fontSize: 11)),
                            Text('• Capital restante tras pago: ${currencyFormatter.format(projectedPrincipal)}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
                            if (loan.portfolioName != null && loan.portfolioName!.isNotEmpty)
                              Text(
                                '• Se sumará a cartera "${loan.portfolioName}": +${currencyFormatter.format(enteredAmount)}',
                                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Colors.teal.shade800),
                              ),
                          ],
                        ),
                      ),
                    const SizedBox(height: 12),

                    DropdownButtonFormField<String>(
                      initialValue: paymentMethod,
                      decoration: const InputDecoration(
                        labelText: 'Método de Pago',
                        border: OutlineInputBorder(),
                        prefixIcon: Icon(Icons.credit_card),
                      ),
                      items: const [
                        DropdownMenuItem(value: 'Efectivo', child: Text('Efectivo')),
                        DropdownMenuItem(value: 'Transferencia', child: Text('Transferencia Bancaria')),
                        DropdownMenuItem(value: 'Depósito', child: Text('Depósito')),
                        DropdownMenuItem(value: 'Tarjeta', child: Text('Tarjeta de Débito/Crédito')),
                        DropdownMenuItem(value: 'Otro', child: Text('Otro')),
                      ],
                      onChanged: (val) {
                        if (val != null) setDialogState(() => paymentMethod = val);
                      },
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: notesController,
                      decoration: const InputDecoration(
                        labelText: 'Notas / Comprobante (Opcional)',
                        border: OutlineInputBorder(),
                        prefixIcon: Icon(Icons.receipt_outlined),
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: isSaving ? null : () => Navigator.pop(ctx),
                  child: const Text('Cancelar'),
                ),
                FilledButton(
                  onPressed: isSaving
                      ? null
                      : () async {
                          final amount = double.tryParse(amountController.text);
                          if (amount == null || amount <= 0) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Ingresa un monto válido mayor a cero')),
                            );
                            return;
                          }

                          final messenger = ScaffoldMessenger.of(this.context);
                          setDialogState(() => isSaving = true);

                          try {
                            await _firestoreService.recordPayment(
                              loanId: loan.id,
                              clientId: loan.clientId,
                              clientName: loan.clientName,
                              amountPaid: amount,
                              paymentMethod: paymentMethod,
                              notes: notesController.text,
                            );

                            if (ctx.mounted) {
                              Navigator.pop(ctx);
                            }
                            if (mounted) {
                              final portfolioNote =
                                  (loan.portfolioName != null && loan.portfolioName!.isNotEmpty)
                                      ? ' y sumado a "${loan.portfolioName}"'
                                      : '';
                              messenger.showSnackBar(
                                SnackBar(content: Text('Abono registrado$portfolioNote')),
                              );
                            }
                          } catch (e) {
                            if (ctx.mounted) {
                              setDialogState(() => isSaving = false);
                              messenger.showSnackBar(
                                SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
                              );
                            }
                          }
                        },
                  child: isSaving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Text('Confirmar Pago'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return StreamBuilder<Loan>(
      stream: _firestoreService.getLoanStream(widget.loanId),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }

        if (snapshot.hasError || !snapshot.hasData) {
          return Scaffold(
            appBar: AppBar(title: const Text('Detalle de Préstamo')),
            body: const Center(child: Text('Préstamo no encontrado o eliminado')),
          );
        }

        final loan = snapshot.data!;
        final isPaid = loan.status == 'paid';
        final now = DateTime.now();
        final balance = loan.calculateBalanceAtDate(now);

        return Scaffold(
          appBar: AppBar(
            title: Text(loan.clientName),
            actions: [
              Container(
                margin: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: isPaid ? Colors.green.shade50 : Colors.blue.shade50,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: isPaid ? Colors.green : Colors.blue),
                ),
                child: Center(
                  child: Text(
                    isPaid ? 'PAGADO' : 'ACTIVO',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: isPaid ? Colors.green.shade800 : Colors.blue.shade800,
                    ),
                  ),
                ),
              ),
            ],
          ),
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Real-time Pending Balance Card
                Card(
                  elevation: 2,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Text('Saldo Pendiente a la Consulta', style: TextStyle(color: Colors.grey[700], fontSize: 13, fontWeight: FontWeight.w600)),
                                    const SizedBox(width: 6),
                                    Icon(Icons.access_time_rounded, size: 14, color: Colors.blue.shade700),
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  currencyFormatter.format(balance.totalPending),
                                  style: TextStyle(
                                    fontSize: 28,
                                    fontWeight: FontWeight.bold,
                                    color: isPaid ? Colors.green.shade700 : const Color(0xFF0F766E),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),

                        // Sub-breakdown of Capital + Accrued Interest
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Colors.grey.shade50,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: Colors.grey.shade200),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('Capital Adeudado', style: TextStyle(fontSize: 11, color: Colors.grey[600], fontWeight: FontWeight.w600)),
                                    const SizedBox(height: 2),
                                    Text(
                                      currencyFormatter.format(balance.principalRemaining),
                                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                                    ),
                                    Text('de ${currencyFormatter.format(loan.amount)} prestados', style: TextStyle(fontSize: 10, color: Colors.grey[500])),
                                  ],
                                ),
                              ),
                              Container(height: 36, width: 1, color: Colors.grey[300]),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('Interés del Período', style: TextStyle(fontSize: 11, color: Colors.grey[600], fontWeight: FontWeight.w600)),
                                    const SizedBox(height: 2),
                                    Text(
                                      currencyFormatter.format(balance.accruedInterest),
                                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Colors.orange.shade800),
                                    ),
                                    Text('${balance.monthsPending} ${balance.monthsPending == 1 ? "mes" : "meses"} (${loan.interestRate}% mes)', style: TextStyle(fontSize: 10, color: Colors.grey[500])),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          decoration: BoxDecoration(
                            color: Colors.blue.shade50,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: Colors.blue.shade200),
                          ),
                          child: Row(
                            children: [
                              Icon(Icons.info_outline, size: 16, color: Colors.blue.shade800),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Interés vigente hasta el ${dateFormatter.format(balance.currentPeriodEndDate)}. En esa fecha generará el nuevo mes sobre el capital adeudado.',
                                  style: TextStyle(fontSize: 11, color: Colors.blue.shade900),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          'Consulta en tiempo real: ${dateTimeFormatter.format(now)}',
                          style: TextStyle(fontSize: 11, color: Colors.grey[500], fontStyle: FontStyle.italic),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),

                // Loan Conditions
                Card(
                  elevation: 1,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Condiciones Originales del Crédito', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold)),
                        const Divider(height: 16),
                        _infoRow('Capital inicial prestado', currencyFormatter.format(loan.amount)),
                        if (loan.portfolioName != null && loan.portfolioName!.isNotEmpty)
                          _infoRow('Cartera', loan.portfolioName!),
                        _infoRow('Tasa de interés mensual', '${loan.interestRate}% mensual'),
                        _infoRow('Plazo pactado', '${loan.termMonths} meses'),
                        _infoRow('Cuota mensual acordada', currencyFormatter.format(loan.monthlyPayment)),
                        _infoRow('Día mensual de pago', 'Día ${loan.paymentDay} de cada mes'),
                        _infoRow('Fecha de inicio del crédito', dateFormatter.format(loan.startDate)),
                        _infoRow('Total pagado a la fecha', currencyFormatter.format(loan.totalPaid)),
                        if (loan.notes.isNotEmpty) _infoRow('Notas / Garantía', loan.notes),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 20),

                // Action Button: Record payment
                if (!isPaid)
                  FilledButton.icon(
                    onPressed: () => _showRecordPaymentDialog(context, loan, balance),
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      backgroundColor: Colors.green.shade700,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    icon: const Icon(Icons.add_card, size: 20),
                    label: const Text('Registrar Abono / Pago de Cuota', style: TextStyle(fontSize: 15)),
                  ),
                const SizedBox(height: 24),

                // Payments History Stream
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Historial de Abonos / Pagos',
                      style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
                const SizedBox(height: 8),

                StreamBuilder<List<Payment>>(
                  stream: _firestoreService.getPaymentsForLoanStream(loan.id),
                  builder: (context, paySnapshot) {
                    if (paySnapshot.connectionState == ConnectionState.waiting) {
                      return const Center(child: CircularProgressIndicator());
                    }

                    final payments = paySnapshot.data ?? [];

                    if (payments.isEmpty) {
                      return Card(
                        elevation: 0,
                        color: Colors.grey.shade100,
                        child: const Padding(
                          padding: EdgeInsets.all(24.0),
                          child: Center(
                            child: Text(
                              'Aún no hay abonos registrados para este préstamo.',
                              style: TextStyle(color: Colors.grey),
                            ),
                          ),
                        ),
                      );
                    }

                    return ListView.separated(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: payments.length,
                      separatorBuilder: (context, index) => const SizedBox(height: 8),
                      itemBuilder: (context, i) {
                        final payment = payments[i];
                        return Card(
                          elevation: 1,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          child: ListTile(
                            leading: CircleAvatar(
                              backgroundColor: Colors.green.shade50,
                              child: Icon(Icons.check, color: Colors.green.shade800, size: 20),
                            ),
                            title: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  currencyFormatter.format(payment.amountPaid),
                                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                                ),
                                Text(
                                  dateFormatter.format(payment.paymentDate),
                                  style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                                ),
                              ],
                            ),
                            subtitle: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const SizedBox(height: 4),
                                Row(
                                  children: [
                                    Text('Interés: ${currencyFormatter.format(payment.interestPaid)}', style: TextStyle(fontSize: 11, color: Colors.orange.shade800)),
                                    const SizedBox(width: 8),
                                    Text('Capital: ${currencyFormatter.format(payment.principalPaid)}', style: TextStyle(fontSize: 11, color: Colors.blue.shade800)),
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Capital pendiente tras abono: ${currencyFormatter.format(payment.principalRemainingAfter)} • ${payment.paymentMethod}${payment.notes.isNotEmpty ? ' (${payment.notes})' : ''}',
                                  style: TextStyle(fontSize: 11, color: Colors.grey[700]),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _infoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: TextStyle(color: Colors.grey[600], fontSize: 13)),
          Text(value, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
        ],
      ),
    );
  }
}
