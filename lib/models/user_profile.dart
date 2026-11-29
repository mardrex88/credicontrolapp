import 'package:cloud_firestore/cloud_firestore.dart';

class UserProfile {
  static const String roleOwner = 'owner';
  static const String roleSuperAdmin = 'superadmin';
  static const String roleClient = 'client';

  final String uid;
  final String email;
  final String displayName;
  final String role;
  final String? phone;
  final String? photoURL;
  final String? ownerId;
  final DateTime? createdAt;

  const UserProfile({
    required this.uid,
    required this.email,
    required this.displayName,
    required this.role,
    this.phone,
    this.photoURL,
    this.ownerId,
    this.createdAt,
  });

  bool get isOwner => isOwnerRole(role);

  static String normalizeRole(Object? rawRole) {
    if (rawRole is! String) return '';
    return rawRole.trim().toLowerCase();
  }

  static bool isOwnerRole(Object? rawRole) {
    return normalizeRole(rawRole) == roleOwner;
  }

  factory UserProfile.fromMap(String docId, Map<String, dynamic> data) {
    final rawUid = data['uid'];
    final rawEmail = data['email'];
    final rawDisplayName = data['displayName'];
    final rawPhone = data['phone'];
    final rawPhoto = data['photoURL'] ?? data['photoUrl'];
    final rawOwnerId = data['ownerId'];
    final rawCreatedAt = data['createdAt'];

    return UserProfile(
      uid: rawUid is String && rawUid.isNotEmpty ? rawUid : docId,
      email: rawEmail is String ? rawEmail : '',
      displayName: rawDisplayName is String ? rawDisplayName : '',
      role: normalizeRole(data['role']),
      phone: rawPhone is String && rawPhone.isNotEmpty ? rawPhone : null,
      photoURL: rawPhoto is String && rawPhoto.isNotEmpty ? rawPhoto : null,
      ownerId: rawOwnerId is String && rawOwnerId.isNotEmpty ? rawOwnerId : null,
      createdAt: rawCreatedAt is Timestamp ? rawCreatedAt.toDate() : null,
    );
  }

  /// Builds a `users/{uid}` payload strictly compatible with
  /// credicontrolweb's deployed Firestore security rules (`isValidUser`).
  static Map<String, dynamic> buildNewOwnerUserPayload({
    required String uid,
    required String email,
    required String displayName,
    String? photoURL,
    Object? timestampValue,
  }) {
    final cleanEmail = email.trim();
    final fallbackName = cleanEmail.contains('@') ? cleanEmail.split('@').first : '';
    final rawName = displayName.trim().isNotEmpty ? displayName.trim() : fallbackName;
    final cleanDisplayName = rawName.length > 120 ? rawName.substring(0, 120) : rawName;

    String? validPhotoUrl;
    if (photoURL != null) {
      final trimmedPhoto = photoURL.trim();
      if ((trimmedPhoto.startsWith('https://') || trimmedPhoto.startsWith('http://')) &&
          trimmedPhoto.length <= 2048) {
        validPhotoUrl = trimmedPhoto;
      }
    }

    final ts = timestampValue ?? FieldValue.serverTimestamp();

    return {
      'uid': uid,
      'email': cleanEmail,
      'displayName': cleanDisplayName,
      'photoURL': validPhotoUrl,
      'role': roleOwner,
      'ownerId': null,
      'createdAt': ts,
      'updatedAt': ts,
    };
  }

  /// Builds a default free `subscriptions/{ownerId}` payload strictly
  /// compatible with credicontrolweb's Firestore security rules (`isValidFreeSubscription`).
  static Map<String, dynamic> buildFreeSubscriptionPayload({
    required String ownerId,
    Object? timestampValue,
  }) {
    final ts = timestampValue ?? FieldValue.serverTimestamp();
    return {
      'ownerId': ownerId,
      'plan': 'free',
      'status': 'active',
      'currentPeriodEnd': null,
      'createdAt': ts,
      'updatedAt': ts,
    };
  }
}
