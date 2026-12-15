import 'package:flutter_test/flutter_test.dart';
import 'package:tarepair/auth/auth_service.dart';

void main() {
  test('Student ID requires exactly seven ASCII digits', () {
    expect(AuthService.isValidStudentId('1234567'), isTrue);
    expect(AuthService.isValidStudentId('0123456'), isTrue);

    for (final invalid in [
      '',
      '123456',
      '12345678',
      'ABC1234',
      '1234ABC',
      '123 456',
      '123-456',
    ]) {
      expect(
        AuthService.isValidStudentId(invalid),
        isFalse,
        reason: 'Invalid student ID accepted: $invalid',
      );
    }
  });
}
