import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../models/client.dart';
import '../models/loan.dart';
import '../models/payment.dart';

class FirestoreService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  String get _currentUserId {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) throw Exception('Usuario no autenticado');
    return uid;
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

  Future<String> createLoan({
    required String clientId,
    required String clientName,
    required double amount,
    required double interestRate,
    required int termMonths,
    required double monthlyPayment,
    required double totalPayable,
    required DateTime startDate,
    required int paymentDay,
    String notes = '',
  }) async {
    final docRef = await _loansRef.add({
      'userId': _currentUserId,
      'clientId': clientId,
      'clientName': clientName,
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
    return docRef.id;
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

    final loanDocRef = _loansRef.doc(loanId);

    await _firestore.runTransaction((transaction) async {
      final loanSnapshot = await transaction.get(loanDocRef);
      if (!loanSnapshot.exists) {
        throw Exception('El préstamo no existe.');
      }

      final loan = Loan.fromFirestore(loanSnapshot);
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
        'userId': _currentUserId,
        'loanId': loanId,
        'clientId': clientId,
        'clientName': clientName,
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

      // 2. Update loan balances
      transaction.update(loanDocRef, {
        'principalRemaining': newPrincipalRemaining,
        'interestPaidTotal': newInterestPaidTotal,
        'monthsInterestPaid': newMonthsInterestPaid,
        'partialInterestPaid': newPartialInterestPaid,
        'unpaidInterest': remainingInterest,
        'totalPaid': newTotalPaid,
        'remainingBalance': newTotalRemaining,
        'status': newStatus,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });
  }
}
