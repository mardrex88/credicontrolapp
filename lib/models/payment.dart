import 'package:cloud_firestore/cloud_firestore.dart';

class Payment {
  final String id;
  final String userId;
  final String loanId;
  final String clientId;
  final String clientName;
  final double amountPaid;
  final double interestPaid;
  final double principalPaid;
  final double principalRemainingAfter;
  final int installmentNumber;
  final DateTime paymentDate;
  final String paymentMethod;
  final double remainingBalanceAfter;
  final String notes;
  final DateTime createdAt;

  Payment({
    required this.id,
    required this.userId,
    required this.loanId,
    required this.clientId,
    required this.clientName,
    required this.amountPaid,
    this.interestPaid = 0.0,
    this.principalPaid = 0.0,
    this.principalRemainingAfter = 0.0,
    required this.installmentNumber,
    required this.paymentDate,
    required this.paymentMethod,
    required this.remainingBalanceAfter,
    required this.notes,
    required this.createdAt,
  });

  factory Payment.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    return Payment(
      id: doc.id,
      userId: data['userId'] ?? '',
      loanId: data['loanId'] ?? '',
      clientId: data['clientId'] ?? '',
      clientName: data['clientName'] ?? '',
      amountPaid: (data['amountPaid'] as num?)?.toDouble() ?? 0.0,
      interestPaid: (data['interestPaid'] as num?)?.toDouble() ?? 0.0,
      principalPaid: (data['principalPaid'] as num?)?.toDouble() ?? 0.0,
      principalRemainingAfter: (data['principalRemainingAfter'] as num?)?.toDouble() ?? 0.0,
      installmentNumber: (data['installmentNumber'] as num?)?.toInt() ?? 1,
      paymentDate: (data['paymentDate'] as Timestamp?)?.toDate() ?? DateTime.now(),
      paymentMethod: data['paymentMethod'] ?? 'Efectivo',
      remainingBalanceAfter: (data['remainingBalanceAfter'] as num?)?.toDouble() ?? 0.0,
      notes: data['notes'] ?? '',
      createdAt: (data['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'userId': userId,
      'loanId': loanId,
      'clientId': clientId,
      'clientName': clientName,
      'amountPaid': amountPaid,
      'interestPaid': interestPaid,
      'principalPaid': principalPaid,
      'principalRemainingAfter': principalRemainingAfter,
      'installmentNumber': installmentNumber,
      'paymentDate': Timestamp.fromDate(paymentDate),
      'paymentMethod': paymentMethod,
      'remainingBalanceAfter': remainingBalanceAfter,
      'notes': notes,
      'createdAt': Timestamp.fromDate(createdAt),
    };
  }
}
