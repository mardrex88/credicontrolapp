import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../models/portfolio.dart';
import '../../services/firestore_service.dart';
import 'create_portfolio_screen.dart';

class PortfoliosListScreen extends StatefulWidget {
  const PortfoliosListScreen({super.key});

  @override
  State<PortfoliosListScreen> createState() => _PortfoliosListScreenState();
}

class _PortfoliosListScreenState extends State<PortfoliosListScreen> {
  final _firestoreService = FirestoreService();
  final _currencyFormatter =
      NumberFormat.currency(locale: 'es_MX', symbol: '\$', decimalDigits: 2);

  Future<void> _showAdjustCapitalDialog(Portfolio portfolio, {required bool isDeposit}) async {
    final amountController = TextEditingController();
    bool isSaving = false;
    String? dialogError;

    await showDialog<void>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (dialogCtx, setDialogState) {
            return AlertDialog(
              title: Text(
                isDeposit
                    ? 'Aportar capital a "${portfolio.name}"'
                    : 'Retirar capital de "${portfolio.name}"',
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Saldo disponible actual: ${_currencyFormatter.format(portfolio.currentBalance)}',
                    style: TextStyle(fontSize: 13, color: Colors.grey[700]),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: amountController,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(
                      labelText: 'Monto (\$)',
                      prefixIcon: Icon(Icons.attach_money),
                      border: OutlineInputBorder(),
                    ),
                  ),
                  if (dialogError != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      dialogError!,
                      style: TextStyle(color: Colors.red.shade700, fontSize: 12),
                    ),
                  ],
                ],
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
                          final amount = double.tryParse(amountController.text.trim());
                          if (amount == null || amount <= 0) {
                            setDialogState(() => dialogError = 'Ingresa un monto mayor a cero.');
                            return;
                          }
                          setDialogState(() {
                            isSaving = true;
                            dialogError = null;
                          });
                          try {
                            await _firestoreService.adjustPortfolioCapital(
                              portfolioId: portfolio.id,
                              deltaAmount: isDeposit ? amount : -amount,
                            );
                            if (ctx.mounted) {
                              Navigator.pop(ctx);
                            }
                            if (mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    isDeposit
                                        ? 'Capital aportado correctamente'
                                        : 'Retiro aplicado correctamente',
                                  ),
                                ),
                              );
                            }
                          } catch (e) {
                            setDialogState(() {
                              isSaving = false;
                              dialogError = e.toString().replaceFirst('Exception: ', '');
                            });
                          }
                        },
                  child: isSaving
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : Text(isDeposit ? 'Aportar' : 'Retirar'),
                ),
              ],
            );
          },
        );
      },
    );

    amountController.dispose();
  }

  Future<void> _confirmDelete(Portfolio portfolio) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Eliminar Cartera'),
        content: Text(
          '¿Deseas eliminar "${portfolio.name}"? Solo se permite si no tiene créditos asociados.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );

    if (confirm != true) return;
    try {
      await _firestoreService.deletePortfolio(portfolio.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Cartera "${portfolio.name}" eliminada')),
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
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return StreamBuilder<List<Portfolio>>(
      stream: _firestoreService.getPortfoliosStream(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        if (snapshot.hasError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                'Error al cargar carteras: ${snapshot.error}',
                style: const TextStyle(color: Colors.red),
              ),
            ),
          );
        }

        final portfolios = snapshot.data ?? [];
        double totalBalance = 0;
        double totalInitial = 0;
        double totalDisbursed = 0;
        double totalCollected = 0;

        for (final p in portfolios) {
          totalBalance += p.currentBalance;
          totalInitial += p.initialCapital;
          totalDisbursed += p.totalDisbursed;
          totalCollected += p.totalCollected;
        }

        if (portfolios.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.account_balance_wallet_outlined, size: 58, color: Colors.grey[400]),
                  const SizedBox(height: 12),
                  const Text(
                    'Aún no tienes carteras creadas',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Crea tu primera cartera con capital inicial antes de registrar créditos.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.grey[600], fontSize: 13),
                  ),
                  const SizedBox(height: 18),
                  FilledButton.icon(
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const CreatePortfolioScreen()),
                      );
                    },
                    icon: const Icon(Icons.add),
                    label: const Text('Crear Primera Cartera'),
                  ),
                ],
              ),
            ),
          );
        }

        return SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Summary card
              Card(
                elevation: 1.5,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Saldo Disponible Total',
                        style: TextStyle(fontSize: 12, color: Colors.grey[600], fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _currencyFormatter.format(totalBalance),
                        style: TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.bold,
                          color: theme.colorScheme.primary,
                        ),
                      ),
                      const Divider(height: 20),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          _miniMetric('Capital inicial', _currencyFormatter.format(totalInitial)),
                          _miniMetric('Prestado', _currencyFormatter.format(totalDisbursed)),
                          _miniMetric('Cobrado', _currencyFormatter.format(totalCollected)),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),

              ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: portfolios.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (context, index) {
                  final p = portfolios[index];
                  return Card(
                    elevation: 1,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Wrap(
                                  spacing: 6,
                                  runSpacing: 4,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Text(
                                      p.name,
                                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                                    ),
                                    _statusBadge(p.isActive ? 'Activa' : 'Inactiva', p.isActive),
                                    if (p.isDefault)
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: Colors.blue.shade50,
                                          borderRadius: BorderRadius.circular(10),
                                        ),
                                        child: Text(
                                          'Por defecto',
                                          style: TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.w600,
                                            color: Colors.blue.shade800,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              PopupMenuButton<String>(
                                onSelected: (action) async {
                                  if (action == 'edit') {
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => CreatePortfolioScreen(portfolioToEdit: p),
                                      ),
                                    );
                                  } else if (action == 'toggle') {
                                    await _firestoreService.togglePortfolioStatus(p.id, p.status);
                                  } else if (action == 'delete') {
                                    await _confirmDelete(p);
                                  }
                                },
                                itemBuilder: (_) => [
                                  const PopupMenuItem(value: 'edit', child: Text('Editar')),
                                  PopupMenuItem(
                                    value: 'toggle',
                                    child: Text(p.isActive ? 'Desactivar' : 'Activar'),
                                  ),
                                  const PopupMenuItem(
                                    value: 'delete',
                                    child: Text('Eliminar', style: TextStyle(color: Colors.red)),
                                  ),
                                ],
                              ),
                            ],
                          ),
                          if (p.description.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(p.description, style: TextStyle(fontSize: 12, color: Colors.grey[600])),
                          ],
                          const SizedBox(height: 10),
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: Colors.grey.shade50,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                _miniMetric(
                                  'Disponible',
                                  _currencyFormatter.format(p.currentBalance),
                                  valueColor: theme.colorScheme.primary,
                                ),
                                _miniMetric('Prestado', _currencyFormatter.format(p.totalDisbursed)),
                                _miniMetric(
                                  'Cobrado',
                                  _currencyFormatter.format(p.totalCollected),
                                  valueColor: Colors.green.shade700,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: FilledButton.tonalIcon(
                                  onPressed: () => _showAdjustCapitalDialog(p, isDeposit: true),
                                  icon: const Icon(Icons.add, size: 18),
                                  label: const Text('Aportar'),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: () => _showAdjustCapitalDialog(p, isDeposit: false),
                                  icon: const Icon(Icons.remove, size: 18),
                                  label: const Text('Retirar'),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _miniMetric(String label, String value, {Color? valueColor}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(fontSize: 11, color: Colors.grey[600])),
        const SizedBox(height: 2),
        Text(
          value,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.bold,
            color: valueColor ?? Colors.black87,
          ),
        ),
      ],
    );
  }

  Widget _statusBadge(String label, bool active) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: active ? Colors.green.shade50 : Colors.grey.shade200,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w600,
          color: active ? Colors.green.shade800 : Colors.grey.shade700,
        ),
      ),
    );
  }
}
