import 'package:cloud_firestore/cloud_firestore.dart';

class Client {
  final String id;
  final String userId;
  final String name;
  final String identification;
  final String phone;
  final String email;
  final String address;
  final DateTime createdAt;

  Client({
    required this.id,
    required this.userId,
    required this.name,
    required this.identification,
    required this.phone,
    required this.email,
    required this.address,
    required this.createdAt,
  });

  factory Client.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    return Client(
      id: doc.id,
      userId: data['userId'] ?? '',
      name: data['name'] ?? '',
      identification: data['identification'] ?? '',
      phone: data['phone'] ?? '',
      email: data['email'] ?? '',
      address: data['address'] ?? '',
      createdAt: (data['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'userId': userId,
      'name': name,
      'identification': identification,
      'phone': phone,
      'email': email,
      'address': address,
      'createdAt': Timestamp.fromDate(createdAt),
    };
  }
}
