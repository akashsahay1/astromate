/// Shared validation patterns, created once and reused.
class ValidationPatterns {
  ValidationPatterns._();

  // The one email rule (sign-up uses it too); the old {2,4} ending rejected addresses like name@astromate.online
  static final emailPattern = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');

  static final nonDigitsPattern = RegExp(r'[^\d]');
  static final digitsOnlyPattern = RegExp(r'^\d+$');
  // Same set as the server's password rule (admin/src/lib/security.ts)
  static final specialCharPattern = RegExp(r'''[!@#$%^&*()_+\-=\[\]{};':"\\|,.<>/?]''');

  static final alphanumericUpperPattern = RegExp(r'[A-Z0-9]');
  static final ifscPattern = RegExp(r'^[A-Z]{4}0[A-Z0-9]{6}$');

  // Server: "Product <custom product_id> not found or not available"
  static final productIdPattern = RegExp(r'Product (\S+) not found');

  static bool isValidEmail(String value) => emailPattern.hasMatch(value);
  static bool isValidIfsc(String value) => ifscPattern.hasMatch(value.toUpperCase());
  static bool isDigitsOnly(String value) => digitsOnlyPattern.hasMatch(value);

  /// Product id from the server's "Product X not found" order error
  static String? extractProductId(String errorMessage) => productIdPattern.firstMatch(errorMessage)?.group(1);
}
