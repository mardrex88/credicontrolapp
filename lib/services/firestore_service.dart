import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../models/client.dart';
import '../models/loan.dart';
import '../models/payment.dart';
import '../models/portfolio.dart';

class FirestoreService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  /// Rollout cutoff: owners created before this UTC timestamp (or with
  /// existing loans) automatically receive a default "Cartera Principal".
  static final DateTime existingOwnerCutoffUtc = DateTime.utc(2026, 11, 29, 5, 45);

  String get _currentUserId {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) throw Exception('Usuario no autenticado');
    return uid;
  }

  // ================= PORTFOLIOS (CARTERAS - OWNER ONLY) =================
  CollectionReference get _portfoliosRef => _firestore.collection('portfolios');

  Stream<List<Portfolio>> getPortfoliosStream() {
    return _portfoliosRef
        .where('userId', isEqualTo: _currentUserId)
        .snapshots()
        .map((snapshot) {
          final list = snapshot.docs.map((doc) => Portfolio.fromFirestore(doc)).toList();
          list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
          return list;
        });
  }

  /// Idempotently creates a default "Cartera Principal" ONLY for existing owners
  /// (created before the Carteras rollout or already holding loans).
  /// Brand-new owners must create their own first Cartera before lending.
  Future<String?> ensureDefaultPortfolioForExistingOwner({DateTime? userCreatedAt}) async {
    final uid = _currentUserId;

    final existingPortfolios = await _portfoliosRef
        .where('userId', isEqualTo: uid)
        .limit(1)
        .get();
    if (existingPortfolios.docs.isNotEmpty) {
      return null;
    }

    bool isExistingOwner =
        userCreatedAt != null && userCreatedAt.toUtc().isBefore(existingOwnerCutoffUtc);

    if (!isExistingOwner) {
      final existingLoans = await _loansRef
          .where('userId', isEqualTo: uid)
          .limit(1)
          .get();
      if (existingLoans.docs.isNotEmpty) {
        isExistingOwner = true;
      }
    }

    if (!isExistingOwner) {
      return null;
    }

    final defaultDocId = 'default_$uid';
    final defaultRef = _portfoliosRef.doc(defaultDocId);
    final defaultSnap = await defaultRef.get();
    if (defaultSnap.exists) {
      return defaultDocId;
    }

    await defaultRef.set(
      Portfolio.buildCreatePayload(
        userId: uid,
        name: 'Cartera Principal',
        initialCapital: 0.0,
        description: 'Cartera creada por defecto para cuenta existente.',
        isDefault: true,
      ),
    );
    return defaultDocId;
  }

  Future<String> createPortfolio({
    required String name,
    required double initialCapital,
    String description = '',
  }) async {
    final payload = Portfolio.buildCreatePayload(
      userId: _currentUserId,
      name: name,
      initialCapital: initialCapital,
      description: description,
    );
    final docRef = await _portfoliosRef.add(payload);
    return docRef.id;
  }

  Future<void> updatePortfolio({
    required String portfolioId,
    required String name,
    required String description,
    required String status,
  }) async {
    final cleanName = name.trim();
    final cleanDesc = description.trim();
    if (cleanName.isEmpty || cleanName.length > 100) {
      throw Exception('El nombre de la cartera debe tener entre 1 y 100 caracteres.');
    }
    if (cleanDesc.length > 500) {
      throw Exception('La descripción no puede superar 500 caracteres.');
    }
    final cleanStatus =
        status == Portfolio.statusInactive ? Portfolio.statusInactive : Portfolio.statusActive;

    await _portfoliosRef.doc(portfolioId).update({
      'name': cleanName,
      'description': cleanDesc,
      'status': cleanStatus,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> adjustPortfolioCapital({
    required String portfolioId,
    required double deltaAmount,
  }) async {
    if (deltaAmount == 0) {
      throw Exception('Ingresa un monto válido distinto de cero.');
    }
    final uid = _currentUserId;
    final portfolioRef = _portfoliosRef.doc(portfolioId);

    await _firestore.runTransaction((transaction) async {
      final snap = await transaction.get(portfolioRef);
      if (!snap.exists) {
        throw Exception('La cartera no existe.');
      }

      final portfolio = Portfolio.fromFirestore(snap);
      if (portfolio.userId != uid) {
        throw Exception('No tienes permisos para modificar esta cartera.');
      }

      final updated = portfolio.computeCapitalAdjustment(deltaAmount);
      transaction.update(portfolioRef, {
        'initialCapital': updated.initialCapital,
        'currentBalance': updated.currentBalance,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });
  }

  Future<void> togglePortfolioStatus(String portfolioId, String currentStatus) async {
    final nextStatus = currentStatus == Portfolio.statusInactive
        ? Portfolio.statusActive
        : Portfolio.statusInactive;
    await _portfoliosRef.doc(portfolioId).update({
      'status': nextStatus,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> deletePortfolio(String portfolioId) async {
    final linkedLoans = await _loansRef
        .where('userId', isEqualTo: _currentUserId)
        .where('portfolioId', isEqualTo: portfolioId)
        .limit(1)
        .get();
    if (linkedLoans.docs.isNotEmpty) {
      throw Exception(
        'No puedes eliminar una cartera con créditos asociados. Puedes desactivarla en su lugar.',
      );
    }
    await _portfoliosRef.doc(portfolioId).delete();
  }

  // ================= CLIENTS =================
  CollectionReference get _clientsRef => _firestore.collection('clients');

  Stream<List<Client>> getClientsStream() {
    return _clientsRef
        .where('userId', isEqualTo: _currentUserId)
        .snapshots()
        .map((snapshot) => snapshot.docs.map((doc) => Client.fromFirestore(doc)).toList());
  }

  Future<String> addClient({
    required String name,
    required String identification,
    required String phone,
    required String email,
    required String address,
  }) async {
    final docRef = await _clientsRef.add({
      'userId': _currentUserId,
      'name': name.trim(),
      'identification': identification.trim(),
      'phone': phone.trim(),
      'email': email.trim(),
      'address': address.trim(),
      'createdAt': FieldValue.serverTimestamp(),
    });
    return docRef.id;
  }

  Future<void> updateClient(Client client) async {
    await _clientsRef.doc(client.id).update({
      'name': client.name.trim(),
      'identification': client.identification.trim(),
      'phone': client.phone.trim(),
      'email': client.email.trim(),
      'address': client.address.trim(),
    });
  }

  Future<void> deleteClient(String clientId) async {
    await _clientsRef.doc(clientId).delete();
  }

  // ================= LOANS =================
  CollectionReference get _loansRef => _firestore.collection('loans');

  Stream<List<Loan>> getLoansStream({String? statusFilter}) {
    Query query = _loansRef.where('userId', isEqualTo: _currentUserId);
    if (statusFilter != null && statusFilter.isNotEmpty) {
      query = query.where('status', isEqualTo: statusFilter);
    }
    return query.snapshots().map(
      (snapshot) => snapshot.docs.map((doc) => Loan.fromFirestore(doc)).toList(),
    );
  }

  Stream<Loan> getLoanStream(String loanId) {
    return _loansRef.doc(loanId).snapshots().map((doc) => Loan.fromFirestore(doc));
  }

  /// Atomically creates a loan and deducts the disbursed amount from the
  /// selected owner portfolio (`portfolioId`).
  Future<String> createLoan({
    required String clientId,
    required String clientName,
    required String portfolioId,
    required String portfolioName,
    required double amount,
    required double interestRate,
    required int termMonths,
    required double monthlyPayment,
    required double totalPayable,
    required DateTime startDate,
    required int paymentDay,
    String notes = '',
  }) async {
    if (portfolioId.trim().isEmpty) {
      throw Exception('Debes seleccionar una Cartera activa antes de crear un préstamo.');
    }

    final uid = _currentUserId;
    final portfolioRef = _portfoliosRef.doc(portfolioId);
    final newLoanRef = _loansRef.doc();

    await _firestore.runTransaction((transaction) async {
      final portfolioSnap = await transaction.get(portfolioRef);
      if (!portfolioSnap.exists) {
        throw Exception('La cartera seleccionada no existe.');
      }

      final portfolio = Portfolio.fromFirestore(portfolioSnap);
      if (portfolio.userId != uid) {
        throw Exception('No tienes permisos para operar con la cartera seleccionada.');
      }
      if (!portfolio.isActive) {
        throw Exception('La cartera "${portfolio.name}" está inactiva.');
      }
      if (portfolio.currentBalance < amount) {
        throw Exception(
          'Saldo insuficiente en "${portfolio.name}". Disponible: \$${portfolio.currentBalance.toStringAsFixed(2)}, requerido: \$${amount.toStringAsFixed(2)}.',
        );
      }

      final updatedPortfolio = portfolio.computeDisbursement(amount);
      final resolvedPortfolioName =
          portfolio.name.trim().isNotEmpty ? portfolio.name.trim() : portfolioName.trim();

      transaction.set(newLoanRef, {
        'userId': uid,
        'clientId': clientId,
        'clientName': clientName,
        'portfolioId': portfolioId,
        if (resolvedPortfolioName.isNotEmpty) 'portfolioName': resolvedPortfolioName,
        'amount': amount,
        'interestRate': interestRate,
        'termMonths': termMonths,
        'monthlyPayment': monthlyPayment,
        'totalPayable': totalPayable,
        'totalPaid': 0.0,
        'remainingBalance': amount + (amount * (interestRate / 100.0)),
        'principalRemaining': amount,
        'interestPaidTotal': 0.0,
        'monthsInterestPaid': 0,
        'partialInterestPaid': 0.0,
        'unpaidInterest': amount * (interestRate / 100.0),
        'lastInterestDate': Timestamp.fromDate(startDate),
        'status': 'active',
        'startDate': Timestamp.fromDate(startDate),
        'paymentDay': paymentDay,
        'notes': notes.trim(),
        'createdAt': FieldValue.serverTimestamp(),
      });

      transaction.update(portfolioRef, {
        'currentBalance': updatedPortfolio.currentBalance,
        'totalDisbursed': updatedPortfolio.totalDisbursed,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });

    return newLoanRef.id;
  }

  // ================= PAYMENTS =================
  CollectionReference get _paymentsRef => _firestore.collection('payments');

  Stream<List<Payment>> getPaymentsForLoanStream(String loanId) {
    return _paymentsRef
        .where('userId', isEqualTo: _currentUserId)
        .where('loanId', isEqualTo: loanId)
        .snapshots()
        .map((snapshot) {
          final list = snapshot.docs.map((doc) => Payment.fromFirestore(doc)).toList();
          list.sort((a, b) => b.paymentDate.compareTo(a.paymentDate));
          return list;
        });
  }

  Future<void> recordPayment({
    required String loanId,
    required String clientId,
    required String clientName,
    required double amountPaid,
    required String paymentMethod,
    required String notes,
  }) async {
    if (amountPaid <= 0) {
      throw Exception('El monto del abono debe ser mayor a cero.');
    }

    final uid = _currentUserId;
    final loanDocRef = _loansRef.doc(loanId);

    await _firestore.runTransaction((transaction) async {
      final loanSnapshot = await transaction.get(loanDocRef);
      if (!loanSnapshot.exists) {
        throw Exception('El préstamo no existe.');
      }

      final loan = Loan.fromFirestore(loanSnapshot);

      // Read linked portfolio (or fall back to default portfolio for legacy loans) before any writes.
      String? resolvedPortfolioId =
          (loan.portfolioId != null && loan.portfolioId!.isNotEmpty) ? loan.portfolioId : null;
      DocumentReference? portfolioRef;
      Portfolio? portfolio;
      if (resolvedPortfolioId != null) {
        portfolioRef = _portfoliosRef.doc(resolvedPortfolioId);
        final portfolioSnap = await transaction.get(portfolioRef);
        if (portfolioSnap.exists) {
          final parsed = Portfolio.fromFirestore(portfolioSnap);
          if (parsed.userId == uid) {
            portfolio = parsed;
          }
        }
      } else {
        final defaultId = 'default_$uid';
        final defaultRef = _portfoliosRef.doc(defaultId);
        final defaultSnap = await transaction.get(defaultRef);
        if (defaultSnap.exists) {
          final parsed = Portfolio.fromFirestore(defaultSnap);
          if (parsed.userId == uid) {
            resolvedPortfolioId = defaultId;
            portfolioRef = defaultRef;
            portfolio = parsed;
          }
        }
      }

      final now = DateTime.now();
      final balanceDetails = loan.calculateBalanceAtDate(now);
      final accruedInterest = balanceDetails.accruedInterest;

      final monthlyInterest = loan.principalRemaining * (loan.interestRate / 100.0);

      // Distribución del pago:
      // 1. Cubre primero el interés mensual generado hasta el momento
      // 2. El excedente amortiza directamente el capital prestado/adeudado
      final double interestPaid = amountPaid >= accruedInterest ? accruedInterest : amountPaid;
      final double principalPaid = amountPaid > accruedInterest ? (amountPaid - accruedInterest) : 0.0;
      final double newPrincipalRemaining = (loan.principalRemaining - principalPaid).clamp(0.0, double.infinity);
      final double newInterestPaidTotal = loan.interestPaidTotal + interestPaid;
      final double newTotalPaid = loan.totalPaid + amountPaid;

      // Calcular nuevos meses cubiertos y fracción
      int newMonthsInterestPaid = loan.monthsInterestPaid;
      double newPartialInterestPaid = loan.partialInterestPaid + interestPaid;
      if (monthlyInterest > 0) {
        final additionalFullMonths = (newPartialInterestPaid / monthlyInterest).floor();
        newMonthsInterestPaid += additionalFullMonths;
        newPartialInterestPaid -= (additionalFullMonths * monthlyInterest);
      }

      final double remainingInterest = (accruedInterest - interestPaid).clamp(0.0, double.infinity);
      final double newTotalRemaining = newPrincipalRemaining + remainingInterest;
      final newStatus = newPrincipalRemaining <= 0.01 ? 'paid' : 'active';

      // 1. Create payment record
      final newPaymentRef = _paymentsRef.doc();
      transaction.set(newPaymentRef, {
        'userId': uid,
        'loanId': loanId,
        'clientId': clientId,
        'clientName': clientName,
        if (resolvedPortfolioId != null && resolvedPortfolioId.isNotEmpty)
          'portfolioId': resolvedPortfolioId,
        'amountPaid': amountPaid,
        'interestPaid': interestPaid,
        'principalPaid': principalPaid,
        'principalRemainingAfter': newPrincipalRemaining,
        'installmentNumber': 1,
        'paymentDate': Timestamp.fromDate(now),
        'paymentMethod': paymentMethod,
        'remainingBalanceAfter': newTotalRemaining,
        'notes': notes.trim(),
        'createdAt': FieldValue.serverTimestamp(),
      });

      // 2. Update loan balances (and bind default portfolio if it was a legacy loan)
      final loanUpdates = <String, dynamic>{
        'principalRemaining': newPrincipalRemaining,
        'interestPaidTotal': newInterestPaidTotal,
        'monthsInterestPaid': newMonthsInterestPaid,
        'partialInterestPaid': newPartialInterestPaid,
        'unpaidInterest': remainingInterest,
        'totalPaid': newTotalPaid,
        'remainingBalance': newTotalRemaining,
        'status': newStatus,
        'updatedAt': FieldValue.serverTimestamp(),
      };
      if ((loan.portfolioId == null || loan.portfolioId!.isEmpty) &&
          resolvedPortfolioId != null &&
          portfolio != null) {
        loanUpdates['portfolioId'] = resolvedPortfolioId;
        if (portfolio.name.isNotEmpty) {
          loanUpdates['portfolioName'] = portfolio.name;
        }
      }
      transaction.update(loanDocRef, loanUpdates);

      // 3. Credit collected payment back into linked portfolio balance
      if (portfolioRef != null && portfolio != null) {
        final updatedPortfolio = portfolio.computeCollection(amountPaid);
        transaction.update(portfolioRef, {
          'currentBalance': updatedPortfolio.currentBalance,
          'totalCollected': updatedPortfolio.totalCollected,
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }
    });
  }
}
