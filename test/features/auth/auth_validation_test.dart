import 'package:chumme/features/auth/data/auth_validation.dart';
import 'package:flutter_test/flutter_test.dart';

// Messages must match RN modules/auth/utils/authValidation.ts word for word.
void main() {
  group('validateEmail', () {
    test('required', () => expect(validateEmail('  '), 'Email is required'));
    test('needs an alphabetic TLD of 2+', () {
      expect(validateEmail('a@b.c'), 'Please enter a valid email');
      expect(validateEmail('foo@bar.1'), 'Please enter a valid email');
      expect(validateEmail('fan@chumme.app'), '');
    });
    test('254 max', () {
      final long = '${'a' * 250}@x.com';
      expect(validateEmail(long), 'Please enter a valid email');
    });
  });

  group('validatePassword', () {
    test('rules in RN order', () {
      expect(validatePassword('Ab1'), 'Password must be at least 8 characters');
      expect(validatePassword('Abcdefgh'), 'Password must contain a number');
      expect(validatePassword('abcdefg1'), 'Password must contain upper & lowercase letters');
      expect(validatePassword('Abcdefg1'), '');
    });
    test('72 max (bcrypt limit)', () {
      expect(validatePassword('Aa1${'x' * 70}'), 'Password must be at most 72 characters');
      expect(validatePassword('Aa1${'x' * 69}'), '');
    });
  });

  test('confirm, name, username', () {
    expect(validateConfirmPassword('Abcdefg1', 'Abcdefg2'), 'Passwords do not match');
    expect(validateName('A'), 'Name must be 2-100 characters');
    expect(validateUsername('ab'), 'Username must be 3-15 characters');
    expect(validateUsername('fan'), '');
  });

  test('passwordRules drives the checklist', () {
    final r = passwordRules('abcdefgh');
    expect((r.minLength, r.number, r.upperAndLower), (true, false, false));
  });

  group('classifyLoginError', () {
    test('email', () => expect(classifyLoginError('User not found'), LoginErrorField.email));
    test('password', () {
      expect(classifyLoginError('Invalid credentials'), LoginErrorField.password);
    });
    test('alert', () => expect(classifyLoginError('Server error'), LoginErrorField.alert));
  });

  group('classifySignupError', () {
    test('existing email gets the friendly sentence', () {
      final r = classifySignupError('Email already exists');
      expect(r.field, SignupErrorField.email);
      expect(r.message, startsWith('You already have an account'));
    });
    test('username', () {
      expect(classifySignupError('Username is taken').field, SignupErrorField.username);
    });
    test('network goes to the dialog', () {
      expect(
        classifySignupError('Could not reach the server — check your connection').field,
        SignupErrorField.alert,
      );
    });
    test('anything else lands on password, like RN', () {
      expect(classifySignupError('Weak').field, SignupErrorField.password);
    });
  });
}
