import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../models/client.dart';
import '../../models/portfolio.dart';
import '../../services/firestore_service.dart';
import '../../services/loan_calculator.dart';
import '../clients/create_client_screen.dart';
import '../portfolios/create_portfolio_screen.dart';

class CreateLoanScreen extends StatefulWidget {
  const CreateLoanScreen({super.key});

  @override
  State<CreateLoanScreen> createState() => _CreateLoanScreenState();
}

class _CreateLoanScreenState extends State<CreateLoanScreen> {
  final _firestoreService = FirestoreService();
  final _formKey = GlobalKey<FormState>();

  Client? _selectedClient;
  String? _selectedPortfolioId;
  Portfolio? _selectedPortfolio;

  final _amountController = TextEditingController(text: '10000');
  final _interestController = TextEditingController(text: '10');
  final _termController = TextEditingController(text: '6');
  final _paymentDayController = TextEditingController(text: '15');
  final _notesController = TextEditingController();

  DateTime _startDate = DateTime.now();
  final InterestType _calcType = InterestType.simple;
  bool _isLoading = false;

  final currencyFormatter =
      NumberFormat.currency(locale: 'es_MX', symbol: '\$', decimalDigits: 2);

  @override
  void dispose() {
    _amountController.dispose();
    _interestController.dispose();
    _termController.dispose();
    _paymentDayController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  LoanCalculationResult _getCalculation() {
    final amount = double.tryParse(_amountController.text) ?? 0.0;
    final rate = double.tryParse(_interestController.text) ?? 0.0;
    final term = int.tryParse(_termController.text) ?? 1;
    final day = int.tryParse(_paymentDayController.text) ?? 1;

    return LoanCalculator.calculate(
      amount: amount,
      monthlyRatePercent: rate,
      termMonths: term,
      startDate: _startDate,
      paymentDay: day,
      type: _calcType,
    );
  }

  Future<void> _createLoan() async {
    if (_selectedPortfolio == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Debes seleccionar una Cartera activa antes de crear un préstamo'),
        ),
      );
      return;
    }

    if (_selectedClient == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Por favor selecciona un cliente')),
      );
      return;
    }

    if (!_formKey.currentState!.validate()) return;

    final amount = double.parse(_amountController.text);
    if (amount > _selectedPortfolio!.currentBalance) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Saldo insuficiente en "${_selectedPortfolio!.name}". Disponible: ${currencyFormatter.format(_selectedPortfolio!.currentBalance)}',
          ),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    final calc = _getCalculation();
    if (calc.totalPayable <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Los valores del préstamo no son válidos')),
      );
      return;
    }

    setState(() => _isLoading = true);

    try {
      final rate = double.parse(_interestController.text);
      final term = int.parse(_termController.text);
      final day = int.parse(_paymentDayController.text);

      await _firestoreService.createLoan(
        clientId: _selectedClient!.id,
        clientName: _selectedClient!.name,
        portfolioId: _selectedPortfolio!.id,
        portfolioName: _selectedPortfolio!.name,
        amount: amount,
        interestRate: rate,
        termMonths: term,
        monthlyPayment: calc.monthlyPayment,
        totalPayable: calc.totalPayable,
        startDate: _startDate,
        paymentDay: day,
        notes: _notesController.text,
      );

      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('¡Préstamo registrado exitosamente!')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.toString().replaceFirst('Exception: ', '')),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final calc = _getCalculation();
    final enteredAmount = double.tryParse(_amountController.text) ?? 0.0;

    return Scaffold(
      appBar: AppBar(title: const Text('Nuevo Préstamo')),
      body: StreamBuilder<List<Portfolio>>(
        stream: _firestoreService.getPortfoliosStream(),
        builder: (context, portfolioSnapshot) {
          if (portfolioSnapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          final activePortfolios = (portfolioSnapshot.data ?? [])
              .where((p) => p.isActive)
              .toList();

          if (activePortfolios.isEmpty) {
            _selectedPortfolio = null;
            _selectedPortfolioId = null;
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Card(
                    color: Colors.amber.shade50,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: BorderSide(color: Colors.amber.shade300),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.account_balance_wallet_outlined,
                            size: 52,
                            color: Colors.amber.shade900,
                          ),
                          const SizedBox(height: 12),
                          const Text(
                            'Primero crea una Cartera',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Como propietario (owner), debes contar con al menos una cartera activa antes de empezar a registrar créditos.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: Colors.grey[800], fontSize: 13),
                          ),
                          const SizedBox(height: 20),
                          FilledButton.icon(
                            onPressed: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => const CreatePortfolioScreen(),
                                ),
                              );
                            },
                            icon: const Icon(Icons.add),
                            label: const Text('Crear mi primera Cartera'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
          }

          // Keep selection synchronized with live portfolio balances
          final matchedPortfolio = activePortfolios.cast<Portfolio?>().firstWhere(
                (p) => p?.id == _selectedPortfolioId,
                orElse: () => activePortfolios.first,
              );
          _selectedPortfolio = matchedPortfolio;
          _selectedPortfolioId = matchedPortfolio?.id;

          final hasInsufficientBalance =
              _selectedPortfolio != null && enteredAmount > _selectedPortfolio!.currentBalance;

          return SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 650),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Portfolio Selector Card
                      Card(
                        elevation: 1,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    'Cartera de Origen *',
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  TextButton.icon(
                                    onPressed: () {
                                      Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                          builder: (_) => const CreatePortfolioScreen(),
                                        ),
                                      );
                                    },
                                    icon: const Icon(Icons.add, size: 16),
                                    label: const Text('Nueva', style: TextStyle(fontSize: 12)),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              DropdownButtonFormField<String>(
                                isExpanded: true,
                                decoration: const InputDecoration(
                                  border: OutlineInputBorder(),
                                  prefixIcon: Icon(Icons.account_balance_wallet_outlined),
                                ),
                                initialValue: _selectedPortfolioId,
                                items: activePortfolios.map((p) {
                                  return DropdownMenuItem<String>(
                                    value: p.id,
                                    child: Text(
                                      '${p.name} — Disp: ${currencyFormatter.format(p.currentBalance)}',
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  );
                                }).toList(),
                                onChanged: (val) => setState(() => _selectedPortfolioId = val),
                              ),
                              if (hasInsufficientBalance) ...[
                                const SizedBox(height: 8),
                                Text(
                                  'Saldo insuficiente en "${_selectedPortfolio!.name}" (${currencyFormatter.format(_selectedPortfolio!.currentBalance)}). Aporta capital desde el módulo Carteras.',
                                  style: TextStyle(color: Colors.red.shade700, fontSize: 12),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),

                      // Client Selector Card
                      Card(
                        elevation: 1,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    'Cliente / Prestatario *',
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  TextButton.icon(
                                    onPressed: () async {
                                      await Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                          builder: (_) => const CreateClientScreen(),
                                        ),
                                      );
                                      setState(() {});
                                    },
                                    icon: const Icon(Icons.person_add, size: 16),
                                    label: const Text('Nuevo', style: TextStyle(fontSize: 12)),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              StreamBuilder<List<Client>>(
                                stream: _firestoreService.getClientsStream(),
                                builder: (context, snapshot) {
                                  if (snapshot.connectionState == ConnectionState.waiting) {
                                    return const LinearProgressIndicator();
                                  }
                                  final clients = snapshot.data ?? [];
                                  if (clients.isEmpty) {
                                    return const Text(
                                      'Aún no tienes clientes. Haz clic en "Nuevo" para registrar uno.',
                                      style: TextStyle(color: Colors.red, fontSize: 13),
                                    );
                                  }
                                  if (_selectedClient != null) {
                                    try {
                                      _selectedClient =
                                          clients.firstWhere((c) => c.id == _selectedClient?.id);
                                    } catch (_) {
                                      _selectedClient = null;
                                    }
                                  }
                                  return DropdownButtonFormField<Client>(
                                    isExpanded: true,
                                    decoration: const InputDecoration(
                                      border: OutlineInputBorder(),
                                      prefixIcon: Icon(Icons.person_outline),
                                      hintText: 'Selecciona un cliente',
                                    ),
                                    initialValue: _selectedClient,
                                    items: clients.map((c) {
                                      return DropdownMenuItem<Client>(
                                        value: c,
                                        child: Text('${c.name} (${c.identification})'),
                                      );
                                    }).toList(),
                                    onChanged: (client) =>
                                        setState(() => _selectedClient = client),
                                  );
                                },
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),

                      // Loan Parameters
                      Card(
                        elevation: 1,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Condiciones del Préstamo',
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 16),

                              // Amount
                              TextFormField(
                                controller: _amountController,
                                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                decoration: const InputDecoration(
                                  labelText: 'Monto del Préstamo (\$)',
                                  prefixIcon: Icon(Icons.attach_money),
                                  border: OutlineInputBorder(),
                                ),
                                onChanged: (_) => setState(() {}),
                                validator: (v) {
                                  final num = double.tryParse(v ?? '');
                                  if (num == null || num <= 0) return 'Monto inválido';
                                  return null;
                                },
                              ),
                              const SizedBox(height: 14),

                              // Interest Rate and Term in Row
                              Row(
                                children: [
                                  Expanded(
                                    child: TextFormField(
                                      controller: _interestController,
                                      keyboardType:
                                          const TextInputType.numberWithOptions(decimal: true),
                                      decoration: const InputDecoration(
                                        labelText: 'Tasa mensual (%)',
                                        prefixIcon: Icon(Icons.percent),
                                        border: OutlineInputBorder(),
                                        suffixText: '%',
                                      ),
                                      onChanged: (_) => setState(() {}),
                                      validator: (v) {
                                        final num = double.tryParse(v ?? '');
                                        if (num == null || num < 0) return 'Tasa inválida';
                                        return null;
                                      },
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: TextFormField(
                                      controller: _termController,
                                      keyboardType: TextInputType.number,
                                      decoration: const InputDecoration(
                                        labelText: 'Plazo (Meses)',
                                        prefixIcon: Icon(Icons.calendar_month),
                                        border: OutlineInputBorder(),
                                        suffixText: 'meses',
                                      ),
                                      onChanged: (_) => setState(() {}),
                                      validator: (v) {
                                        final num = int.tryParse(v ?? '');
                                        if (num == null || num <= 0) return 'Plazo inválido';
                                        return null;
                                      },
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 14),

                              // Payment day & Start date
                              Row(
                                children: [
                                  Expanded(
                                    child: TextFormField(
                                      controller: _paymentDayController,
                                      keyboardType: TextInputType.number,
                                      decoration: const InputDecoration(
                                        labelText: 'Día de pago cada mes',
                                        prefixIcon: Icon(Icons.today),
                                        border: OutlineInputBorder(),
                                        hintText: 'Ej: 15 o 30',
                                      ),
                                      validator: (v) {
                                        final num = int.tryParse(v ?? '');
                                        if (num == null || num < 1 || num > 31) return 'Día 1-31';
                                        return null;
                                      },
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: OutlinedButton.icon(
                                      style: OutlinedButton.styleFrom(
                                        padding: const EdgeInsets.symmetric(vertical: 18),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(4),
                                        ),
                                      ),
                                      onPressed: () async {
                                        final picked = await showDatePicker(
                                          context: context,
                                          initialDate: _startDate,
                                          firstDate: DateTime(2020),
                                          lastDate: DateTime(2035),
                                        );
                                        if (picked != null) {
                                          setState(() => _startDate = picked);
                                        }
                                      },
                                      icon: const Icon(Icons.event, size: 20),
                                      label: Text(
                                        DateFormat('dd/MM/yyyy').format(_startDate),
                                        style: const TextStyle(fontSize: 13),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 14),

                              // Notes
                              TextFormField(
                                controller: _notesController,
                                maxLines: 2,
                                decoration: const InputDecoration(
                                  labelText: 'Garantía o Notas Adicionales (Opcional)',
                                  prefixIcon: Icon(Icons.note_alt_outlined),
                                  border: OutlineInputBorder(),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),

                      // Real-time Calculation Summary
                      Card(
                        color: Colors.blue.shade50,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                          side: BorderSide(color: Colors.blue.shade200),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(Icons.calculate_outlined, color: Colors.blue.shade900),
                                  const SizedBox(width: 8),
                                  Text(
                                    'Resumen del Préstamo',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      color: Colors.blue.shade900,
                                      fontSize: 15,
                                    ),
                                  ),
                                ],
                              ),
                              const Divider(height: 18),
                              if (_selectedPortfolio != null) ...[
                                _summaryRow(
                                  'Cartera (${_selectedPortfolio!.name}) disponible:',
                                  currencyFormatter.format(_selectedPortfolio!.currentBalance),
                                ),
                                const SizedBox(height: 6),
                                _summaryRow(
                                  'Saldo en cartera tras prestar:',
                                  currencyFormatter.format(
                                    (_selectedPortfolio!.currentBalance - enteredAmount)
                                        .clamp(0.0, double.infinity),
                                  ),
                                  isBold: true,
                                ),
                                const SizedBox(height: 6),
                              ],
                              _summaryRow(
                                'Cuota mensual estimada:',
                                currencyFormatter.format(calc.monthlyPayment),
                                isBold: true,
                              ),
                              const SizedBox(height: 6),
                              _summaryRow(
                                'Total intereses:',
                                currencyFormatter.format(calc.totalInterest),
                              ),
                              const SizedBox(height: 6),
                              _summaryRow(
                                'Total a cobrar:',
                                currencyFormatter.format(calc.totalPayable),
                                isBold: true,
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 24),

                      // Submit button
                      FilledButton.icon(
                        onPressed: (_isLoading || hasInsufficientBalance) ? null : _createLoan,
                        style: FilledButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                        icon: _isLoading
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.check_circle_outline),
                        label: const Text(
                          'Registrar y Activar Préstamo',
                          style: TextStyle(fontSize: 16),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _summaryRow(String label, String value, {bool isBold = false}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: TextStyle(fontSize: 13, color: Colors.grey[800])),
        Text(
          value,
          style: TextStyle(
            fontSize: isBold ? 15 : 13,
            fontWeight: isBold ? FontWeight.bold : FontWeight.w500,
            color: isBold ? Colors.blue.shade900 : Colors.black87,
          ),
        ),
      ],
    );
  }
}
