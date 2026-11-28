import 'package:flutter_test/flutter_test.dart';
import 'package:credicontrol/models/user_profile.dart';
import 'package:credicontrol/services/auth_service.dart';

void main() {
  group('Owner-only access evaluation', () {
    test('allows user with role owner', () {
      final result = AuthService.evaluateOwnerAccess(
        uid: 'uid_owner_1',
        documentExists: true,
        data: {
          'uid': 'uid_owner_1',
          'email': 'owner@example.com',
          'displayName': 'Empresa Demo',
          'role': 'owner',
        },
      );

      expect(result.isAllowed, isTrue);
      expect(result.denialMessage, isNull);
      expect(result.profile, isNotNull);
      expect(result.profile!.isOwner, isTrue);
      expect(result.profile!.displayName, 'Empresa Demo');
    });

    test('allows user with role owner regardless of whitespace or casing', () {
      final result = AuthService.evaluateOwnerAccess(
        uid: 'uid_owner_2',
        documentExists: true,
        data: {
          'uid': 'uid_owner_2',
          'email': 'owner2@example.com',
          'displayName': 'Owner Dos',
          'role': ' Owner ',
        },
      );

      expect(result.isAllowed, isTrue);
      expect(result.profile!.role, 'owner');
    });

    test('denies user with role client', () {
      final result = AuthService.evaluateOwnerAccess(
        uid: 'uid_client_1',
        documentExists: true,
        data: {
          'uid': 'uid_client_1',
          'email': 'client@example.com',
          'displayName': 'Cliente Uno',
          'role': 'client',
          'ownerId': 'uid_owner_1',
        },
      );

      expect(result.isAllowed, isFalse);
      expect(result.profile, isNull);
      expect(result.denialMessage, contains('owner'));
      expect(result.denialMessage, contains('client'));
    });

    test('denies user with role superadmin', () {
      final result = AuthService.evaluateOwnerAccess(
        uid: 'uid_admin_1',
        documentExists: true,
        data: {
          'uid': 'uid_admin_1',
          'email': 'admin@example.com',
          'displayName': 'Super Admin',
          'role': 'superadmin',
        },
      );

      expect(result.isAllowed, isFalse);
      expect(result.profile, isNull);
      expect(result.denialMessage, contains('owner'));
      expect(result.denialMessage, contains('superadmin'));
    });

    test('denies user when users/{uid} document does not exist', () {
      final result = AuthService.evaluateOwnerAccess(
        uid: 'uid_missing',
        documentExists: false,
        data: null,
      );

      expect(result.isAllowed, isFalse);
      expect(result.profile, isNull);
      expect(result.denialMessage, contains('owner'));
    });

    test('denies user when role field is missing or empty', () {
      final result = AuthService.evaluateOwnerAccess(
        uid: 'uid_no_role',
        documentExists: true,
        data: {
          'uid': 'uid_no_role',
          'email': 'norole@example.com',
          'displayName': 'Sin Rol',
        },
      );

      expect(result.isAllowed, isFalse);
      expect(result.denialMessage, contains('sin rol asignado'));
    });
  });

  group('Firestore payload compatibility with credicontrolweb rules', () {
    const allowedUserFields = {
      'uid',
      'userId',
      'email',
      'displayName',
      'phone',
      'photoURL',
      'photoUrl',
      'role',
      'ownerId',
      'createdAt',
      'updatedAt',
    };
    const requiredUserFields = {
      'uid',
      'email',
      'displayName',
      'role',
      'createdAt',
      'updatedAt',
    };

    test('buildNewOwnerUserPayload satisfies credicontrolweb isValidUser rules', () {
      final longName = 'A' * 150;
      final payload = UserProfile.buildNewOwnerUserPayload(
        uid: 'owner_uid_123',
        email: '  owner@credicontrol.com  ',
        displayName: longName,
        photoURL: 'ftp://invalid-url',
        timestampValue: 'SERVER_TS',
      );

      expect(payload.keys.toSet().difference(allowedUserFields), isEmpty);
      expect(requiredUserFields.difference(payload.keys.toSet()), isEmpty);
      expect(payload['uid'], 'owner_uid_123');
      expect(payload['email'], 'owner@credicontrol.com');
      expect((payload['displayName'] as String).length, 120);
      expect(payload['photoURL'], isNull);
      expect(payload['role'], 'owner');
      expect(payload['ownerId'], isNull);
      expect(payload['createdAt'], 'SERVER_TS');
      expect(payload['updatedAt'], 'SERVER_TS');
    });

    test('buildFreeSubscriptionPayload satisfies credicontrolweb isValidFreeSubscription rules', () {
      const allowedSubFields = {
        'ownerId',
        'plan',
        'status',
        'currentPeriodEnd',
        'createdAt',
        'updatedAt',
      };

      final payload = UserProfile.buildFreeSubscriptionPayload(
        ownerId: 'owner_uid_123',
        timestampValue: 'SERVER_TS',
      );

      expect(payload.keys.toSet(), equals(allowedSubFields));
      expect(payload['ownerId'], 'owner_uid_123');
      expect(payload['plan'], 'free');
      expect(payload['status'], 'active');
      expect(payload['currentPeriodEnd'], isNull);
      expect(payload['createdAt'], 'SERVER_TS');
      expect(payload['updatedAt'], 'SERVER_TS');
    });
  });
}
