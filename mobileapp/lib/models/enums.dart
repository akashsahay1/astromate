// User role (matches the database user_type field; `name` is the wire value)
enum UserRole {
  customer,
  astrologer,
  administrator,
  manager,
  pandit, // performs puja / mantra-jaap bookings
  merch, // merchandise seller (screens/seller)
}

enum AuthType { email, google, phone, apple, facebook, twitter, other }

// Account status (matches the database account_status field)
enum AccountStatus { active, inactive, suspended, banned }

enum VerificationStatus { pending, verified, rejected }

extension UserRoleExtension on UserRole {
  String get displayName => switch (this) {
        UserRole.customer => 'Customer',
        UserRole.astrologer => 'Astrologer',
        UserRole.administrator => 'Administrator',
        UserRole.manager => 'Manager',
        UserRole.pandit => 'Pandit',
        UserRole.merch => 'Seller',
      };

  static UserRole fromString(String value) {
    final v = value.toLowerCase();
    return v == 'admin' ? UserRole.administrator : UserRole.values.asNameMap()[v] ?? UserRole.customer;
  }
}

extension AccountStatusExtension on AccountStatus {
  static AccountStatus fromString(String value) => AccountStatus.values.asNameMap()[value.toLowerCase()] ?? AccountStatus.active;
}

extension VerificationStatusExtension on VerificationStatus {
  static VerificationStatus fromString(String value) =>
      VerificationStatus.values.asNameMap()[value.toLowerCase()] ?? VerificationStatus.pending;
}

extension AuthTypeExtension on AuthType {
  static AuthType fromString(String value) => AuthType.values.asNameMap()[value.toLowerCase()] ?? AuthType.other;
}
