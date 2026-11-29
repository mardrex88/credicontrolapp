import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../services/auth_service.dart';
import '../../services/firestore_service.dart';
import '../../models/loan.dart';
import '../../models/user_profile.dart';
import 'loans/create_loan_screen.dart';
import 'loans/loans_list_screen.dart';
import 'loans/loan_detail_screen.dart';
import 'clients/clients_list_screen.dart';
import 'clients/create_client_screen.dart';
import 'portfolios/portfolios_list_screen.dart';
import 'portfolios/create_portfolio_screen.dart';

class DashboardScreen extends StatefulWidget {
  final UserProfile? userProfile;

  const DashboardScreen({super.key, this.userProfile});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  final _firestoreService = FirestoreService();
  final _authService = AuthService();
  int _selectedIndex = 0;

  final currencyFormatter = NumberFormat.currency(locale: 'es_MX', symbol: '\$', decimalDigits: 2);

  @override
  void initState() {
    super.initState();
    _ensureDefaultPortfolio();
  }

  Future<void> _ensureDefaultPortfolio() async {
    try {
      await _firestoreService.ensureDefaultPortfolioForExistingOwner(
        userCreatedAt: widget.userProfile?.createdAt,
      );
    } catch (_) {
      // Non-blocking: user can still create a portfolio manually in the Carteras tab.
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final user = _authService.currentUser;

    final List<Widget> pages = [
      _buildDashboardHome(theme, user),
      const PortfoliosListScreen(),
      const LoansListScreen(),
      const ClientsListScreen(),
    ];

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            const Icon(Icons.account_balance_wallet_rounded, size: 26),
            const SizedBox(width: 8),
            Text(
              _selectedIndex == 0
                  ? 'CrediControl'
                  : _selectedIndex == 1
                      ? 'Carteras'
                      : _selectedIndex == 2
                          ? 'Préstamos'
                          : 'Clientes',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Cerrar Sesión',
            icon: const Icon(Icons.logout_rounded),
            onPressed: () async {
              final confirm = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('Cerrar Sesión'),
                  content: const Text('¿Estás seguro de que deseas salir?'),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
                    FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Salir')),
                  ],
                ),
              );
              if (confirm == true) {
                await _authService.signOut();
              }
            },
          ),
        ],
      ),
      body: pages[_selectedIndex],
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: (idx) => setState(() => _selectedIndex = idx),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.dashboard_outlined),
            selectedIcon: Icon(Icons.dashboard_rounded),
            label: 'Resumen',
          ),
          NavigationDestination(
            icon: Icon(Icons.account_balance_wallet_outlined),
            selectedIcon: Icon(Icons.account_balance_wallet_rounded),
            label: 'Carteras',
          ),
          NavigationDestination(
            icon: Icon(Icons.monetization_on_outlined),
            selectedIcon: Icon(Icons.monetization_on_rounded),
            label: 'Préstamos',
          ),
          NavigationDestination(
            icon: Icon(Icons.people_outline_rounded),
            selectedIcon: Icon(Icons.people_rounded),
            label: 'Clientes',
          ),
        ],
      ),
      floatingActionButton: _selectedIndex == 1
          ? FloatingActionButton.extended(
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const CreatePortfolioScreen()),
                );
              },
              icon: const Icon(Icons.add),
              label: const Text('Nueva Cartera'),
            )
          : _selectedIndex == 0 || _selectedIndex == 2
              ? FloatingActionButton.extended(
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const CreateLoanScreen()),
                    );
                  },
                  icon: const Icon(Icons.add),
                  label: const Text('Nuevo Préstamo'),
                )
              : FloatingActionButton.extended(
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const CreateClientScreen()),
                    );
                  },
                  icon: const Icon(Icons.person_add),
                  label: const Text('Nuevo Cliente'),
                ),
    );
  }

  Widget _buildDashboardHome(ThemeData theme, dynamic user) {
    return StreamBuilder<List<Loan>>(
      stream: _firestoreService.getLoansStream(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        if (snapshot.hasError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24.0),
              child: Text(
                'Error al cargar datos: ${snapshot.error}',
                style: const TextStyle(color: Colors.red),
              ),
            ),
          );
        }

        final loans = snapshot.data ?? [];

        // Financial calculations
        double totalLoaned = 0.0;
        double totalCollected = 0.0;
        double totalPending = 0.0;
        int activeCount = 0;
        int paidCount = 0;

        for (final loan in loans) {
          totalLoaned += loan.amount;
          totalCollected += loan.totalPaid;
          totalPending += loan.currentTotalPending;
          if (loan.status == 'active') {
            activeCount++;
          } else if (loan.status == 'paid') {
            paidCount++;
          }
        }

        return RefreshIndicator(
          onRefresh: () async => setState(() {}),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Welcome card
                Card(
                  elevation: 1,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 24,
                          backgroundColor: theme.colorScheme.primaryContainer,
                          child: Icon(Icons.person, color: theme.colorScheme.primary),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      'Hola, ${(widget.userProfile?.displayName.isNotEmpty ?? false) ? widget.userProfile!.displayName : (user?.displayName ?? user?.email?.split('@')[0] ?? 'Propietario')}',
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: theme.colorScheme.primaryContainer,
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Text(
                                      'Owner',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                        color: theme.colorScheme.primary,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              Text(
                                'Panel de control de créditos y cobranza',
                                style: TextStyle(color: Colors.grey[600], fontSize: 13),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                // Metrics Grid
                Text(
                  'Métricas Financieras',
                  style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),

                LayoutBuilder(
                  builder: (context, constraints) {
                    final isWide = constraints.maxWidth > 600;
                    return GridView.count(
                      crossAxisCount: isWide ? 4 : 2,
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      crossAxisSpacing: 12,
                      mainAxisSpacing: 12,
                      childAspectRatio: isWide ? 1.4 : 1.3,
                      children: [
                        _metricCard(
                          title: 'Total Prestado',
                          value: currencyFormatter.format(totalLoaned),
                          icon: Icons.account_balance,
                          color: Colors.blue.shade700,
                          bgColor: Colors.blue.shade50,
                        ),
                        _metricCard(
                          title: 'Recaudado',
                          value: currencyFormatter.format(totalCollected),
                          icon: Icons.check_circle_outline,
                          color: Colors.green.shade700,
                          bgColor: Colors.green.shade50,
                        ),
                        _metricCard(
                          title: 'Saldo por Cobrar',
                          value: currencyFormatter.format(totalPending),
                          icon: Icons.pending_actions,
                          color: Colors.orange.shade800,
                          bgColor: Colors.orange.shade50,
                        ),
                        _metricCard(
                          title: 'Préstamos Activos',
                          value: '$activeCount',
                          subtitle: '$paidCount pagados',
                          icon: Icons.trending_up,
                          color: Colors.purple.shade700,
                          bgColor: Colors.purple.shade50,
                        ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 24),

                // Recent Loans section
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Préstamos Recientes',
                      style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                    ),
                    TextButton(
                      onPressed: () => setState(() => _selectedIndex = 2),
                      child: const Text('Ver todos'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),

                if (loans.isEmpty)
                  Card(
                    elevation: 0,
                    color: Colors.grey.shade100,
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Center(
                        child: Column(
                          children: [
                            Icon(Icons.monetization_on_outlined, size: 48, color: Colors.grey[400]),
                            const SizedBox(height: 12),
                            const Text(
                              'Aún no tienes préstamos registrados',
                              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Comienza agregando un cliente y registrando su primer préstamo.',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: Colors.grey[600], fontSize: 13),
                            ),
                            const SizedBox(height: 16),
                            FilledButton.icon(
                              onPressed: () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(builder: (_) => const CreateLoanScreen()),
                                );
                              },
                              icon: const Icon(Icons.add),
                              label: const Text('Crear Primer Préstamo'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  )
                else
                  ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: loans.take(5).length,
                    separatorBuilder: (context, index) => const SizedBox(height: 8),
                    itemBuilder: (context, i) {
                      final loan = loans[i];
                      final isPaid = loan.status == 'paid';
                      return Card(
                        elevation: 1,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        child: ListTile(
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(builder: (_) => LoanDetailScreen(loanId: loan.id)),
                            );
                          },
                          leading: CircleAvatar(
                            backgroundColor: isPaid ? Colors.green.shade100 : Colors.blue.shade100,
                            child: Icon(
                              isPaid ? Icons.check : Icons.monetization_on_outlined,
                              color: isPaid ? Colors.green.shade800 : Colors.blue.shade800,
                            ),
                          ),
                          title: Text(
                            loan.clientName,
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          subtitle: Text(
                            'Cuota: ${currencyFormatter.format(loan.monthlyPayment)}/mes • ${loan.termMonths} meses (${loan.interestRate}%)',
                            style: TextStyle(fontSize: 12, color: Colors.grey[700]),
                          ),
                          trailing: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                currencyFormatter.format(loan.currentTotalPending),
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: isPaid ? Colors.green.shade700 : Colors.black87,
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: isPaid ? Colors.green.shade50 : Colors.orange.shade50,
                                  borderRadius: BorderRadius.circular(4),
                                  border: Border.all(
                                    color: isPaid ? Colors.green.shade200 : Colors.orange.shade200,
                                  ),
                                ),
                                child: Text(
                                  isPaid ? 'PAGADO' : 'PENDIENTE',
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                    color: isPaid ? Colors.green.shade800 : Colors.orange.shade800,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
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

  Widget _metricCard({
    required String title,
    required String value,
    String? subtitle,
    required IconData icon,
    required Color color,
    required Color bgColor,
  }) {
    return Card(
      elevation: 1,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: Colors.grey[600], fontWeight: FontWeight.w600),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(color: bgColor, borderRadius: BorderRadius.circular(8)),
                  child: Icon(icon, color: color, size: 18),
                ),
              ],
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    value,
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                ),
                if (subtitle != null)
                  Text(subtitle, style: TextStyle(fontSize: 11, color: Colors.grey[500])),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
