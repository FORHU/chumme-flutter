/// Auth form rules, ported from RN `modules/auth/utils/authValidation.ts` and
/// `constants/InputLimits.ts`. Keep the messages identical to RN: they are
/// what users see, and QA compares the two apps side by side.
///
/// Every validator returns an empty string when the value is valid.
library;

abstract final class AuthLimits {
  /// bcrypt (the API's hasher) silently truncates at 72 bytes, so that, not a
  /// product rule, is the real ceiling. Keep inputs' `maxLength` in sync.
  static const maxPassword = 72;
  static const maxEmail = 254;
  static const minUsername = 3;
  static const maxUsername = 15;
  static const minName = 2;
  static const maxName = 100;
  static const otpLength = 6;
}

/// Kept close to the server's `isValidEmail`: a two-letter-plus alphabetic TLD.
final _emailRegex = RegExp(r'^[^\s@]+@[^\s@]+\.[A-Za-z]{2,}$');

String validateEmail(String value) {
  final trimmed = value.trim();
  if (trimmed.isEmpty) return 'Email is required';
  if (trimmed.length > AuthLimits.maxEmail) return 'Please enter a valid email';
  if (!_emailRegex.hasMatch(trimmed)) return 'Please enter a valid email';
  return '';
}

String validatePassword(String value) {
  if (value.length < 8) return 'Password must be at least 8 characters';
  if (value.length > AuthLimits.maxPassword) {
    return 'Password must be at most ${AuthLimits.maxPassword} characters';
  }
  if (!RegExp('[0-9]').hasMatch(value)) return 'Password must contain a number';
  if (!RegExp('[A-Z]').hasMatch(value) || !RegExp('[a-z]').hasMatch(value)) {
    return 'Password must contain upper & lowercase letters';
  }
  return '';
}

String validateConfirmPassword(String password, String confirmPassword) =>
    confirmPassword != password ? 'Passwords do not match' : '';

/// Signup's own wording (RN `SignupScreen`), which states the full range.
String validateName(String value) => value.trim().length < AuthLimits.minName
    ? 'Name must be ${AuthLimits.minName}-${AuthLimits.maxName} characters'
    : '';

String validateUsername(String value) => value.trim().length < AuthLimits.minUsername
    ? 'Username must be ${AuthLimits.minUsername}-${AuthLimits.maxUsername} characters'
    : '';

/// The three rules [PasswordChecklist] shows, in the same order as RN.
({bool minLength, bool number, bool upperAndLower}) passwordRules(String password) => (
  minLength: password.length >= 8,
  number: RegExp('[0-9]').hasMatch(password),
  upperAndLower: RegExp('[A-Z]').hasMatch(password) && RegExp('[a-z]').hasMatch(password),
);

enum LoginErrorField { email, password, alert }

/// Which login field a server message belongs to (RN `classifyLoginError`).
LoginErrorField classifyLoginError(String message) {
  final lower = message.toLowerCase();
  if (lower.contains('email') || lower.contains('user not found')) return LoginErrorField.email;
  if (lower.contains('password') || lower.contains('invalid credentials')) {
    return LoginErrorField.password;
  }
  return LoginErrorField.alert;
}

enum SignupErrorField { email, username, password, alert }

/// Where a failed registration's message goes, mirroring the branches in RN
/// `SignupScreen.handleRegister`. Returns the field plus the text to show
/// there (an existing email gets a friendlier sentence).
({SignupErrorField field, String message}) classifySignupError(String message) {
  final lower = message.toLowerCase();
  if (lower.contains('network') || lower.contains('connection')) {
    return (field: SignupErrorField.alert, message: message);
  }
  if (lower.contains('email') && lower.contains('exist')) {
    return (
      field: SignupErrorField.email,
      message: 'You already have an account with this email. Please sign in instead.',
    );
  }
  if (lower.contains('email')) return (field: SignupErrorField.email, message: message);
  if (lower.contains('username')) return (field: SignupErrorField.username, message: message);
  return (field: SignupErrorField.password, message: message);
}
