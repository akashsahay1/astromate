import 'package:flutter/foundation.dart';
import '../../models/user.dart';

/// Which profile-wizard sections an expert / seller has filled in (local check; the server has the final say).
class ProfileCompletionService extends ChangeNotifier {
  bool _isEmailVerified = false;
  bool _isProfessionalInfoComplete = false;
  bool _isRatesComplete = false;
  bool _isBankDetailsComplete = false;
  bool _isAddressComplete = false;
  bool _isBusinessInfoComplete = false;
  bool _isPhotoComplete = false;

  bool get isEmailVerified => _isEmailVerified;
  bool get isProfessionalInfoComplete => _isProfessionalInfoComplete;
  bool get isRatesComplete => _isRatesComplete;
  bool get isBankDetailsComplete => _isBankDetailsComplete;
  bool get isAddressComplete => _isAddressComplete;
  bool get isBusinessInfoComplete => _isBusinessInfoComplete;
  bool get isPhotoComplete => _isPhotoComplete;

  /// Update the service with new user data
  void updateUser(User? user) {
    if (user != null && (user.isAstrologer || user.isPandit || user.isMerch)) _calculate(user);
    notifyListeners();
  }

  void _calculate(User u) {
    bool has(String? v) => (v ?? '').trim().isNotEmpty;

    // Contact: everyone who is reviewed needs a phone number we can reach them on;
    // sellers need an email and phone to be contacted, not an OTP-verified email.
    _isEmailVerified = (u.email ?? '').isNotEmpty &&
        (u.phone ?? '').replaceAll(RegExp(r'\D'), '').length >= 10 &&
        (u.isMerch || u.emailVerified == true);

    _isProfessionalInfoComplete = (u.bio ?? '').isNotEmpty &&
        (u.experienceYears ?? 0) > 0 &&
        (u.skills?.length ?? 0) >= 2 &&
        (u.languages?.isNotEmpty ?? false);

    // pandits don't sell consultations
    _isRatesComplete = u.isPandit || (u.chatRate ?? 0) > 0 || (u.callRate ?? 0) > 0 || (u.videoRate ?? 0) > 0;

    // PAN is checked before approval for everyone
    _isBankDetailsComplete = has(u.accountHolderName) && has(u.accountNumber) && has(u.bankName) && has(u.ifscCode) && has(u.panCardUrl);

    _isBusinessInfoComplete = has(u.businessName); // GST optional

    _isPhotoComplete = has(u.profilePicture);

    _isAddressComplete = has(u.address) && has(u.city) && has(u.state) && has(u.zip);
  }
}
