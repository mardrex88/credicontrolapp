import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import '../models/user_profile.dart';

class OwnerAccessDeniedException implements Exception {
  final String message;

  const OwnerAccessDeniedException(this.message);

  @override
  String toString() => message;
}

class AuthFailureException implements Exception {
  final String message;
  final String? code;

  const AuthFailureException(this.message, {this.code});

  @override
  String toString() => message;
}

class OwnerRoleCheckResult {
  final bool isAllowed;
  final UserProfile? profile;
  final String? denialMessage;

  const OwnerRoleCheckResult._({
    required this.isAllowed,
    this.profile,
    this.denialMessage,
  });

  factory OwnerRoleCheckResult.allowed(UserProfile profile) {
    return OwnerRoleCheckResult._(isAllowed: true, profile: profile);
  }

  factory OwnerRoleCheckResult.denied(String message) {
    return OwnerRoleCheckResult._(isAllowed: false, denialMessage: message);
  }
}

class AuthService {
  static final AuthService _instance = AuthService._internal();
  factory AuthService() => _instance;
  AuthService._internal();

  FirebaseAuth get _auth => FirebaseAuth.instance;
  FirebaseFirestore get _firestore => FirebaseFirestore.instance;

  /// True while a login or registration flow (including Firestore role
  /// validation / profile creation) is in progress so AuthGate does not
  /// unmount LoginScreen/RegisterScreen prematurely.
  final ValueNotifier<bool> isAuthorizing = ValueNotifier<bool>(false);

  /// Preserves access-denied messages across AuthGate transitions (e.g. when
  /// an existing session is signed out because its role is not `owner`).
  final ValueNotifier<String?> lastAuthError = ValueNotifier<String?>(null);

  Stream<User?> get authStateChanges => _auth.authStateChanges();
  User? get currentUser => _auth.currentUser;

  void clearLastAuthError() {
    if (lastAuthError.value != null) {
      lastAuthError.value = null;
    }
  }

  void setLastAuthError(String? message) {
    lastAuthError.value = message;
  }

  Stream<DocumentSnapshot<Map<String, dynamic>>> watchUserProfile(String uid) {
    return _firestore.collection('users').doc(uid).snapshots();
  }

  /// Pure evaluation of whether a `users/{uid}` document grants owner-only
  /// access to credicontrolapp.
  static OwnerRoleCheckResult evaluateOwnerAccess({
    required String uid,
    required bool documentExists,
    Map<String, dynamic>? data,
  }) {
    if (!documentExists || data == null) {
      return OwnerRoleCheckResult.denied(
        'Acceso denegado. Tu cuenta no tiene un perfil con rol "owner" registrado.',
      );
    }

    final profile = UserProfile.fromMap(uid, data);
    if (!profile.isOwner) {
      final roleLabel = profile.role.isEmpty ? 'sin rol asignado' : profile.role;
      return OwnerRoleCheckResult.denied(
        'Acceso denegado. Esta aplicación es exclusiva para usuarios con rol "owner" (tu rol actual es "$roleLabel").',
      );
    }

    return OwnerRoleCheckResult.allowed(profile);
  }

  Future<UserProfile> verifyOwnerRoleOrSignOut(User user) async {
    try {
      final doc = await _firestore.collection('users').doc(user.uid).get();
      final result = evaluateOwnerAccess(
        uid: user.uid,
        documentExists: doc.exists,
        data: doc.data(),
      );

      if (!result.isAllowed || result.profile == null) {
        final denialMessage = result.denialMessage ??
            'Acceso denegado. Solo los usuarios con rol "owner" pueden ingresar.';
        lastAuthError.value = denialMessage;
        await _auth.signOut();
        throw OwnerAccessDeniedException(denialMessage);
      }

      lastAuthError.value = null;
      return result.profile!;
    } on OwnerAccessDeniedException {
      rethrow;
    } on FirebaseException catch (e) {
      await _auth.signOut();
      final msg = _handleFirestoreException(e);
      lastAuthError.value = msg;
      throw AuthFailureException(msg, code: e.code);
    } catch (e) {
      await _auth.signOut();
      const msg = 'No se pudo verificar el rol de tu cuenta. Intenta de nuevo.';
      lastAuthError.value = msg;
      throw const AuthFailureException(msg);
    }
  }

  Future<UserProfile> signInWithEmailPassword({
    required String email,
    required String password,
  }) async {
    isAuthorizing.value = true;
    lastAuthError.value = null;
    try {
      final credential = await _auth.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      final user = credential.user;
      if (user == null) {
        throw const AuthFailureException('No se pudo obtener la sesión del usuario.');
      }
      return await verifyOwnerRoleOrSignOut(user);
    } on OwnerAccessDeniedException {
      rethrow;
    } on AuthFailureException {
      rethrow;
    } on FirebaseAuthException catch (e) {
      throw AuthFailureException(_handleAuthException(e), code: e.code);
    } catch (_) {
      throw const AuthFailureException('Ocurrió un error inesperado al iniciar sesión.');
    } finally {
      isAuthorizing.value = false;
    }
  }

  Future<UserProfile> registerWithEmailPassword({
    required String email,
    required String password,
    required String displayName,
  }) async {
    isAuthorizing.value = true;
    lastAuthError.value = null;
    try {
      final credential = await _auth.createUserWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      final user = credential.user;
      if (user == null) {
        throw const AuthFailureException('No se pudo crear el usuario.');
      }

      final cleanName = displayName.trim().length > 120
          ? displayName.trim().substring(0, 120)
          : displayName.trim();
      await user.updateDisplayName(cleanName);

      final userPayload = UserProfile.buildNewOwnerUserPayload(
        uid: user.uid,
        email: user.email ?? email.trim(),
        displayName: cleanName,
        photoURL: user.photoURL,
      );

      try {
        await _firestore.collection('users').doc(user.uid).set(userPayload);
      } on FirebaseException catch (e) {
        await _auth.signOut();
        throw AuthFailureException(_handleFirestoreException(e), code: e.code);
      }

      // Create the default free subscription document matching credicontrolweb rules.
      try {
        final subRef = _firestore.collection('subscriptions').doc(user.uid);
        final subSnap = await subRef.get();
        if (!subSnap.exists) {
          await subRef.set(
            UserProfile.buildFreeSubscriptionPayload(ownerId: user.uid),
          );
        }
      } catch (e) {
        debugPrint('Aviso: no se pudo crear suscripción gratuita inicial: $e');
      }

      return UserProfile(
        uid: user.uid,
        email: user.email ?? email.trim(),
        displayName: cleanName,
        role: UserProfile.roleOwner,
        photoURL: user.photoURL,
      );
    } on AuthFailureException {
      rethrow;
    } on FirebaseAuthException catch (e) {
      throw AuthFailureException(_handleAuthException(e), code: e.code);
    } catch (_) {
      throw const AuthFailureException('Ocurrió un error inesperado al registrar la cuenta.');
    } finally {
      isAuthorizing.value = false;
    }
  }

  Future<UserProfile?> signInWithGoogle() async {
    isAuthorizing.value = true;
    lastAuthError.value = null;
    final startedAt = DateTime.now();
    try {
      final GoogleAuthProvider googleProvider = GoogleAuthProvider();
      googleProvider.addScope('email');
      googleProvider.addScope('profile');

      final UserCredential credential = kIsWeb
          ? await _auth.signInWithPopup(googleProvider)
          : await _auth.signInWithProvider(googleProvider);

      final user = credential.user;
      if (user == null) {
        return null;
      }

      return await verifyOwnerRoleOrSignOut(user);
    } on OwnerAccessDeniedException {
      rethrow;
    } on AuthFailureException {
      rethrow;
    } on FirebaseAuthException catch (e) {
      final elapsedMs = DateTime.now().difference(startedAt).inMilliseconds;
      final rawMessage = (e.message ?? '').toUpperCase();

      if (rawMessage.contains('INVALID_CERT_HASH') ||
          rawMessage.contains('SHA-1') ||
          e.code == 'app-not-authorized') {
        throw AuthFailureException(
          'Google Sign-In bloqueado en Android (INVALID_CERT_HASH): registra las huellas SHA-1 y SHA-256 de debug en Firebase Console para com.credicontrol.credicontrol y actualiza google-services.json.',
          code: e.code,
        );
      }

      if (_isCancelledAuthCode(e.code)) {
        // On Android, GenericIdpActivity aborts in <1.5s with web-context-canceled
        // when Firebase rejects the app's SHA-1/SHA-256 (INVALID_CERT_HASH).
        if (!kIsWeb && elapsedMs < 1500) {
          throw AuthFailureException(
            'No se pudo abrir el login con Google en Android. Verifica que las huellas SHA-1 y SHA-256 de debug estén registradas en Firebase Console y usa el nuevo google-services.json (o inicia sesión con correo y contraseña).',
            code: e.code,
          );
        }
        return null;
      }
      throw AuthFailureException(_handleAuthException(e), code: e.code);
    } catch (e) {
      throw AuthFailureException('Error al iniciar sesión con Google: $e');
    } finally {
      isAuthorizing.value = false;
    }
  }

  Future<void> sendPasswordResetEmail(String email) async {
    try {
      await _auth.sendPasswordResetEmail(email: email.trim());
    } on FirebaseAuthException catch (e) {
      throw AuthFailureException(_handleAuthException(e), code: e.code);
    } catch (_) {
      throw const AuthFailureException(
        'No se pudo enviar el correo de recuperación. Intenta de nuevo.',
      );
    }
  }

  Future<void> signOut({String? reason}) async {
    if (reason != null) {
      lastAuthError.value = reason;
    }
    await _auth.signOut();
  }

  bool _isCancelledAuthCode(String code) {
    return code == 'web-context-canceled' ||
        code == 'popup-closed-by-user' ||
        code == 'cancelled-popup-request' ||
        code == 'canceled';
  }

  String _handleAuthException(FirebaseAuthException e) {
    switch (e.code) {
      case 'user-not-found':
        return 'No existe ningún usuario registrado con este correo electrónico.';
      case 'wrong-password':
      case 'invalid-credential':
        return 'Correo o contraseña incorrectos.';
      case 'user-disabled':
        return 'Esta cuenta ha sido deshabilitada.';
      case 'email-already-in-use':
        return 'Este correo electrónico ya está registrado.';
      case 'weak-password':
        return 'La contraseña debe tener al menos 6 caracteres.';
      case 'invalid-email':
        return 'El formato del correo electrónico no es válido.';
      case 'operation-not-allowed':
        return 'Este método de autenticación no está habilitado en Firebase.';
      case 'too-many-requests':
        return 'Demasiados intentos fallidos. Espera unos minutos e inténtalo de nuevo.';
      case 'network-request-failed':
        return 'Error de conexión. Verifica tu conexión a internet.';
      case 'unauthorized-domain':
        return 'Dominio no autorizado en Firebase Authentication.';
      case 'popup-blocked':
        return 'La ventana emergente fue bloqueada. Permítela e inténtalo de nuevo.';
      default:
        return e.message ?? 'Ocurrió un error en la autenticación.';
    }
  }

  String _handleFirestoreException(FirebaseException e) {
    switch (e.code) {
      case 'permission-denied':
        return 'Permiso denegado al consultar el perfil del usuario en Firestore.';
      case 'unavailable':
        return 'No se pudo conectar con Firestore. Verifica tu conexión a internet.';
      default:
        return e.message ?? 'Error al consultar el perfil del usuario.';
    }
  }
}
