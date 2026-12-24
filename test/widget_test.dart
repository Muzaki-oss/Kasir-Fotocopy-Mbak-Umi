import 'package:flutter_test/flutter_test.dart';
import 'package:mba_umi_pos/core/security/password_hash.dart';

void main() {
  test('password hash verifies valid and rejects invalid password', () {
    final salt = PasswordHash.createSalt();
    final hash = PasswordHash.hash('123456', salt);

    expect(PasswordHash.verify('123456', salt, hash), isTrue);
    expect(PasswordHash.verify('wrong', salt, hash), isFalse);
  });

  test('password salts are unique', () {
    expect(PasswordHash.createSalt(), isNot(PasswordHash.createSalt()));
  });
}
