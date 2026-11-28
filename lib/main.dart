import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'firebase_options.dart';
import 'screens/auth/login_screen.dart';
import 'screens/dashboard_screen.dart';
import 'services/auth_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Initialize Firebase with the automatically registered options for credicontrol-m2zpx
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  runApp(const CrediControlApp());
}

class CrediControlApp extends StatelessWidget {
  const CrediControlApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'CrediControl',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF0F766E), // Elegant Teal
          primary: const Color(0xFF0F766E),
          secondary: const Color(0xFF0284C7),
          surface: Colors.white,
        ),
        appBarTheme: const AppBarTheme(
          centerTitle: false,
          elevation: 0,
          backgroundColor: Color(0xFF0F766E),
          foregroundColor: Colors.white,
        ),
        cardTheme: CardThemeData(
          elevation: 1,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
      home: const AuthGate(),
    );
  }
}

class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  final _authService = AuthService();
  late final Stream<User?> _authStateStream;

  @override
  void initState() {
    super.initState();
    _authStateStream = _authService.authStateChanges;
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: _authService.isAuthorizing,
      builder: (context, isAuthorizing, _) {
        return StreamBuilder<User?>(
          stream: _authStateStream,
          builder: (context, snapshot) {
            if (isAuthorizing) {
              return const LoginScreen();
            }

            if (snapshot.connectionState == ConnectionState.waiting) {
              return const _AuthStatusScaffold(
                message: 'Verificando sesión...',
              );
            }

            final user = snapshot.data;
            if (user == null || _authService.currentUser == null) {
              return const LoginScreen();
            }

            return _OwnerRoleGuard(
              key: ValueKey(user.uid),
              user: user,
            );
          },
        );
      },
    );
  }
}

class _OwnerRoleGuard extends StatefulWidget {
  final User user;

  const _OwnerRoleGuard({super.key, required this.user});

  @override
  State<_OwnerRoleGuard> createState() => _OwnerRoleGuardState();
}

class _OwnerRoleGuardState extends State<_OwnerRoleGuard> {
  final _authService = AuthService();
  bool _signOutTriggered = false;
  int _retryNonce = 0;

  void _enforceSignOut(String message) {
    if (_signOutTriggered) return;
    _signOutTriggered = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _authService.signOut(reason: message);
    });
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      key: ValueKey('${widget.user.uid}_$_retryNonce'),
      stream: _authService.watchUserProfile(widget.user.uid),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const _AuthStatusScaffold(
            message: 'Verificando permisos de propietario...',
          );
        }

        if (snapshot.hasError) {
          return Scaffold(
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 400),
                  child: Card(
                    elevation: 3,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.cloud_off_rounded,
                            size: 48,
                            color: Colors.red.shade700,
                          ),
                          const SizedBox(height: 12),
                          const Text(
                            'No se pudo validar tu rol',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Ocurrió un error al consultar tu perfil en Firestore. Verifica tu conexión e inténtalo nuevamente.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Colors.grey[700],
                              fontSize: 13,
                            ),
                          ),
                          const SizedBox(height: 20),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              OutlinedButton(
                                onPressed: () => _authService.signOut(),
                                child: const Text('Cerrar sesión'),
                              ),
                              const SizedBox(width: 12),
                              FilledButton(
                                onPressed: () {
                                  setState(() => _retryNonce++);
                                },
                                child: const Text('Reintentar'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        }

        final doc = snapshot.data;
        final result = AuthService.evaluateOwnerAccess(
          uid: widget.user.uid,
          documentExists: doc?.exists ?? false,
          data: doc?.data(),
        );

        if (result.isAllowed && result.profile != null) {
          return DashboardScreen(userProfile: result.profile);
        }

        _enforceSignOut(
          result.denialMessage ??
              'Acceso denegado. Solo usuarios con rol "owner" pueden acceder.',
        );

        return const _AuthStatusScaffold(
          message: 'Acceso restringido. Cerrando sesión...',
        );
      },
    );
  }
}

class _AuthStatusScaffold extends StatelessWidget {
  final String message;

  const _AuthStatusScaffold({required this.message});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.account_balance_wallet_rounded,
                size: 52,
                color: theme.colorScheme.primary,
              ),
              const SizedBox(height: 20),
              const CircularProgressIndicator(),
              const SizedBox(height: 16),
              Text(
                message,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: Colors.grey[700],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
