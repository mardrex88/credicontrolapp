import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../models/loan.dart';
import '../../services/firestore_service.dart';
import 'create_loan_screen.dart';
import 'loan_detail_screen.dart';

class LoansListScreen extends StatefulWidget {
  const LoansListScreen({super.key});

  @override
  State<LoansListScreen> createState() => _LoansListScreenState();
}

class _LoansListScreenState extends State<LoansListScreen> {
  final _firestoreService = FirestoreService();
  String _selectedFilter = 'all'; // 'all', 'active', 'paid'
  String _searchQuery = '';

  final currencyFormatter = NumberFormat.currency(locale: 'es_MX', symbol: '\$', decimalDigits: 2);

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // Filter tabs & search
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Column(
            children: [
              TextField(
                decoration: InputDecoration(
                  hintText: 'Buscar préstamo por cliente...',
                  prefixIcon: const Icon(Icons.search),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  isDense: true,
                  filled: true,
                  fillColor: Colors.grey.shade50,
                ),
                onChanged: (val) => setState(() => _searchQuery = val.toLowerCase()),
              ),
              const SizedBox(height: 10),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'all', label: Text('Todos')),
                  ButtonSegment(value: 'active', label: Text('Activos')),
                  ButtonSegment(value: 'paid', label: Text('Pagados')),
                ],
                selected: {_selectedFilter},
                onSelectionChanged: (set) => setState(() => _selectedFilter = set.first),
              ),
            ],
          ),
        ),

        // Stream
        Expanded(
          child: StreamBuilder<List<Loan>>(
            stream: _firestoreService.getLoansStream(
              statusFilter: _selectedFilter == 'all' ? null : _selectedFilter,
            ),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }

              if (snapshot.hasError) {
                return Center(child: Text('Error: ${snapshot.error}'));
              }

              final allLoans = snapshot.data ?? [];
              final filtered = allLoans.where((l) {
                return l.clientName.toLowerCase().contains(_searchQuery);
              }).toList();

              if (filtered.isEmpty) {
                return Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.receipt_long_outlined, size: 54, color: Colors.grey[400]),
                      const SizedBox(height: 12),
                      const Text(
                        'No hay préstamos para mostrar',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                      ),
                      const SizedBox(height: 8),
                      FilledButton.icon(
                        onPressed: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(builder: (_) => const CreateLoanScreen()),
                          );
                        },
                        icon: const Icon(Icons.add),
                        label: const Text('Nuevo Préstamo'),
                      ),
                    ],
                  ),
                );
              }

              return ListView.separated(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                itemCount: filtered.length,
                separatorBuilder: (context, index) => const SizedBox(height: 10),
                itemBuilder: (context, i) {
                  final loan = filtered[i];
                  final isPaid = loan.status == 'paid';
                  final balance = loan.calculateBalanceAtDate();

                  return Card(
                    elevation: 1.5,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => LoanDetailScreen(loanId: loan.id)),
                        );
                      },
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Text(
                                    loan.clientName,
                                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: isPaid ? Colors.green.shade50 : Colors.blue.shade50,
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(
                                      color: isPaid ? Colors.green.shade200 : Colors.blue.shade200,
                                    ),
                                  ),
                                  child: Text(
                                    isPaid ? 'PAGADO' : 'ACTIVO',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                      color: isPaid ? Colors.green.shade800 : Colors.blue.shade800,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            if (loan.portfolioName != null && loan.portfolioName!.isNotEmpty) ...[
                              Text(
                                'Cartera: ${loan.portfolioName}',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.teal.shade800,
                                ),
                              ),
                              const SizedBox(height: 4),
                            ],
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'Monto: ${currencyFormatter.format(loan.amount)}',
                                  style: TextStyle(color: Colors.grey[800], fontSize: 13),
                                ),
                                Text(
                                  'Tasa: ${loan.interestRate}% mensual',
                                  style: TextStyle(color: Colors.grey[800], fontSize: 13),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'Cuota: ${currencyFormatter.format(loan.monthlyPayment)} / mes',
                                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                                ),
                                Text(
                                  'Plazo: ${loan.termMonths} meses',
                                  style: TextStyle(color: Colors.grey[700], fontSize: 13),
                                ),
                              ],
                            ),
                            const Divider(height: 20),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('Abonado', style: TextStyle(fontSize: 11, color: Colors.grey[600])),
                                    Text(
                                      currencyFormatter.format(loan.totalPaid),
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        color: Colors.green.shade700,
                                      ),
                                    ),
                                  ],
                                ),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Text('Saldo a Hoy', style: TextStyle(fontSize: 11, color: Colors.grey[600])),
                                    Text(
                                      currencyFormatter.format(balance.totalPending),
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        color: isPaid ? Colors.green.shade700 : Colors.orange.shade800,
                                      ),
                                    ),
                                    Text(
                                      'Cap: ${currencyFormatter.format(balance.principalRemaining)} + Int: ${currencyFormatter.format(balance.accruedInterest)}',
                                      style: TextStyle(fontSize: 10, color: Colors.grey[500]),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}
