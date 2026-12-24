import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/app_database.dart';
import '../../../core/providers.dart';
import '../../../core/security/password_hash.dart';

final authProvider = NotifierProvider<AuthController, AuthState>(
  AuthController.new,
);

class AuthState {
  const AuthState({this.user, this.error});

  final User? user;
  final String? error;

  AuthState copyWith({User? user, String? error}) =>
      AuthState(user: user ?? this.user, error: error);
}

class AuthController extends Notifier<AuthState> {
  AppDatabase? _database;
  Future<User>? _ready;

  @override
  AuthState build() {
    _database = ref.read(appDatabaseProvider);
    _ready = _initOwner();
    _ready!.then((user) {
      if (ref.mounted) {
        state = AuthState(user: user);
      }
    });
    final now = DateTime.now();
    return AuthState(
      user: User(
        id: 'owner-local',
        username: 'owner',
        displayName: 'Pemilik',
        passwordSalt: '',
        passwordHash: '',
        role: 'owner',
        active: true,
        createdAt: now,
        updatedAt: now,
      ),
    );
  }

  Future<User> _initOwner() async {
    final db = _database!;
    final existing = await (db.select(
      db.users,
    )..where((u) => u.username.equals('owner'))).getSingleOrNull();
    if (existing != null) return existing;

    final now = DateTime.now();
    final salt = PasswordHash.createSalt();
    await db
        .into(db.users)
        .insert(
          UsersCompanion.insert(
            id: 'owner-local',
            username: 'owner',
            displayName: 'Pemilik',
            passwordSalt: salt,
            passwordHash: PasswordHash.hash('123456', salt),
            role: 'owner',
            createdAt: now,
            updatedAt: now,
          ),
        );
    return (db.select(
      db.users,
    )..where((u) => u.username.equals('owner'))).getSingle();
  }

  /// Ensures the local owner user is persisted in SQLite and returns it.
  Future<User> ensureActiveUser() async {
    final ready = _ready;
    if (ready == null) {
      return state.user!;
    }
    final user = await ready;
    if (ref.mounted && state.user?.id != user.id) {
      state = AuthState(user: user);
    }
    return user;
  }
}
