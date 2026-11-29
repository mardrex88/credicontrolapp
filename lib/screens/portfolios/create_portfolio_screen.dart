import 'package:flutter/material.dart';
import '../../models/portfolio.dart';
import '../../services/firestore_service.dart';

class CreatePortfolioScreen extends StatefulWidget {
  final Portfolio? portfolioToEdit;

  const CreatePortfolioScreen({super.key, this.portfolioToEdit});

  @override
  State<CreatePortfolioScreen> createState() => _CreatePortfolioScreenState();
}

class _CreatePortfolioScreenState extends State<CreatePortfolioScreen> {
  final _firestoreService = FirestoreService();
  final _formKey = GlobalKey<FormState>();

  final _nameController = TextEditingController();
  final _capitalController = TextEditingController();
  final _descriptionController = TextEditingController();

  String _status = Portfolio.statusActive;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    final existing = widget.portfolioToEdit;
    if (existing != null) {
      _nameController.text = existing.name;
      _descriptionController.text = existing.description;
      _status = existing.status;
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _capitalController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _savePortfolio() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isLoading = true);

    try {
      final isEditing = widget.portfolioToEdit != null;
      if (!isEditing) {
        final capital = double.parse(_capitalController.text.trim());
        await _firestoreService.createPortfolio(
          name: _nameController.text,
          initialCapital: capital,
          description: _descriptionController.text,
        );
      } else {
        await _firestoreService.updatePortfolio(
          portfolioId: widget.portfolioToEdit!.id,
          name: _nameController.text,
          description: _descriptionController.text,
          status: _status,
        );
      }

      if (mounted) {
        Navigator.pop(context, true);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isEditing ? 'Cartera actualizada correctamente' : 'Cartera creada exitosamente',
            ),
          ),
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
    final isEditing = widget.portfolioToEdit != null;

    return Scaffold(
      appBar: AppBar(
        title: Text(isEditing ? 'Editar Cartera' : 'Nueva Cartera'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 550),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextFormField(
                    controller: _nameController,
                    maxLength: 100,
                    decoration: const InputDecoration(
                      labelText: 'Nombre de la Cartera *',
                      hintText: 'Ej: Cartera Principal, Ruta Norte...',
                      prefixIcon: Icon(Icons.account_balance_wallet_outlined),
                      border: OutlineInputBorder(),
                    ),
                    validator: (v) {
                      if (v == null || v.trim().isEmpty) return 'Campo obligatorio';
                      return null;
                    },
                  ),
                  const SizedBox(height: 12),

                  if (!isEditing) ...[
                    TextFormField(
                      controller: _capitalController,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(
                        labelText: 'Capital Inicial (\$) *',
                        hintText: 'Ej: 50000',
                        prefixIcon: Icon(Icons.attach_money),
                        border: OutlineInputBorder(),
                        helperText: 'Saldo disponible inicial para otorgar créditos',
                      ),
                      validator: (v) {
                        final num = double.tryParse((v ?? '').trim());
                        if (num == null || num < 0) return 'Ingresa un capital válido (>= 0)';
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),
                  ] else ...[
                    DropdownButtonFormField<String>(
                      initialValue: _status,
                      decoration: const InputDecoration(
                        labelText: 'Estado',
                        prefixIcon: Icon(Icons.toggle_on_outlined),
                        border: OutlineInputBorder(),
                      ),
                      items: const [
                        DropdownMenuItem(value: Portfolio.statusActive, child: Text('Activa')),
                        DropdownMenuItem(value: Portfolio.statusInactive, child: Text('Inactiva')),
                      ],
                      onChanged: (val) {
                        if (val != null) setState(() => _status = val);
                      },
                    ),
                    const SizedBox(height: 16),
                  ],

                  TextFormField(
                    controller: _descriptionController,
                    maxLines: 3,
                    maxLength: 500,
                    decoration: const InputDecoration(
                      labelText: 'Descripción (Opcional)',
                      prefixIcon: Icon(Icons.notes_outlined),
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 24),

                  FilledButton.icon(
                    onPressed: _isLoading ? null : _savePortfolio,
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                    ),
                    icon: _isLoading
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : const Icon(Icons.check),
                    label: Text(
                      isEditing ? 'Guardar Cambios' : 'Crear Cartera',
                      style: const TextStyle(fontSize: 16),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
