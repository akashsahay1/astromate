import 'dart:async';
import 'package:dio/dio.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:material_ui/material_ui.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:firebase_auth/firebase_auth.dart' as fb;
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';
import 'dart:convert';
import '../../models/user.dart' as app_user;
import '../../models/enums.dart';
import '../api/user_api_service.dart';
import '../network/dio_client.dart';
import '../local/local_storage_service.dart';
import '../service_locator.dart';
import '../socket/socket_service.dart';
import '../call/call_service.dart';
import '../notifications/notification_service.dart';
import '../cart/cart_service.dart';
import '../../config/payment_config.dart';
import '../../common/utils/error_handler.dart';
import '../../main.dart' show navigatorKey;

class GoogleSignUpRequiredException implements Exception {
  final String name;
  final String email;
  final String accessToken;
  final String idToken;

  GoogleSignUpRequiredException({required this.name, required this.email, required this.accessToken, required this.idToken});

  @override
  String toString() => 'Google user needs to complete signup';
}

class AuthService {
  final UserApiService _userApiService;
  final LocalStorageService _localStorage = getIt<LocalStorageService>();

  app_user.User? _currentUserValue;
  app_user.User? get _currentUser => _currentUserValue;
  // Every login/logout goes through here, so crash reports name the user (id + role only, no email/phone)
  set _currentUser(app_user.User? u) {
    _currentUserValue = u;
    if (Firebase.apps.isEmpty) return;
    final c = FirebaseCrashlytics.instance;
    c.setUserIdentifier(u?.id ?? '');
    c.setCustomKey('role', u?.role.name ?? 'signed_out');
  }
  String? _authToken;

  AuthService(this._userApiService);

  app_user.User? get currentUser => _currentUser;
  String? get authToken => _authToken;
  bool get isLoggedIn => _currentUser != null && _authToken != null;

  /// DioClient calls this when the session is dead (401 after refresh, or USER_NOT_FOUND)
  Future<void> _handleForcedLogout(String reason) async {
    debugPrint('Forced logout: $reason');
    await _disconnect();
    await _clearAuthData();
    navigatorKey.currentState?.pushNamedAndRemoveUntil('/welcome', (route) => false);
  }

  /// End any call before the socket goes, so the other side sees a clean hang-up
  Future<void> _disconnect() async {
    try {
      await CallService.instance.cleanup();
    } catch (e) {
      debugPrint('Call cleanup error: $e');
    }
    try {
      await getIt<SocketService>().disconnect();
    } catch (e) {
      debugPrint('Socket disconnect error: $e');
    }
  }

  Future<void> initialize() async {
    // Set up auth failure callback to handle forced logout
    DioClient.onAuthFailure = _handleForcedLogout;
    DioClient.onTokenRefreshed = (token) async {
      _authToken = token;
      await _localStorage.saveAuthToken(token); // socket + wallet read the token from secure storage
    };

    final prefs = await SharedPreferences.getInstance();
    final savedToken = prefs.getString('auth_token');

    if (savedToken == null) return;

    _authToken = savedToken;
    DioClient.setAuthToken(savedToken);
    await _localStorage.saveAuthToken(savedToken);

    // FIRST: Try to load user from local storage (fast, works offline)
    final savedUserData = prefs.getString('user_data');
    if (savedUserData != null) {
      try {
        final userJson = jsonDecode(savedUserData) as Map<String, dynamic>;
        _currentUser = app_user.User.fromJson(userJson);
        await _localStorage.saveUserMap(userJson);
      } catch (e) {
        debugPrint('Failed to parse saved user data: $e');
      }
    }

    // If we have a user from local storage, we're logged in
    // Try to refresh from API in background (but don't fail if it doesn't work)
    if (_currentUser != null) {
      try {
        final cartService = getIt<CartService>();
        await cartService.initialize();
      } catch (e) {
        debugPrint('CartService initialization failed: $e');
      }

      // Optionally refresh user data from API (don't block, don't fail)
      _refreshUserFromApi();
      return;
    }

    // No local user data - try to fetch from API
    try {
      _currentUser = await _userApiService.getCurrentUser();
      if (_currentUser != null) {
        await _saveUserData(_currentUser!);
        try {
          final cartService = getIt<CartService>();
          await cartService.initialize();
        } catch (e) {
          debugPrint('CartService initialization failed: $e');
        }
      }
    } catch (e) {
      debugPrint('User fetch failed: $e');
      // Try token refresh as last resort
      try {
        await refreshAuthToken();
        if (_authToken != null) {
          _currentUser = await _userApiService.getCurrentUser();
          if (_currentUser != null) {
            await _saveUserData(_currentUser!);
          }
        }
      } catch (refreshError) {
        debugPrint('Token refresh also failed: $refreshError');
        // Clear auth data only if we have no user at all
        if (_currentUser == null) {
          await _clearAuthData();
        }
      }
    }
  }

  /// Refresh user data from API in background (non-blocking)
  Future<void> _refreshUserFromApi() async {
    if (_authToken == null) return;

    try {
      final freshUser = await _userApiService.getCurrentUser();
      _currentUser = freshUser;
      await _saveUserData(freshUser);
    } catch (e) {
      debugPrint('Background user refresh failed (non-critical): $e');
      // Don't clear auth - we still have local data
    }
  }

  /// New customer from Google (welcome → GoogleSignUpRequiredException → birth details): create the account, then log in.
  Future<app_user.User> signUpWithGoogle({required String name, required String email, required String idToken, required String accessToken}) =>
      _googleSignUp(name: name, email: email, idToken: idToken, accessToken: accessToken, role: UserRole.customer);

  Future<app_user.User> _googleSignUp(
      {required String name, required String email, required String idToken, required String accessToken, required UserRole role}) async {
    Object? registerError;
    try {
      await _userApiService.registerUser(
          name: name, email: email, password: '', phone: '', role: role, authType: 'google', googleIdToken: idToken, googleAccessToken: accessToken);
    } catch (e) {
      registerError = e; // a retry after a failed login finds the account already made: the login below still works
    }
    try {
      final r = await _userApiService.loginUser(email: email, authType: 'google', googleAccessToken: idToken);
      final user = r['user'] as app_user.User;
      await _saveAuthData(user, r['token'] as String, r['refresh_token'] as String? ?? '');
      return user;
    } catch (e) {
      final appError = ErrorHandler.handleError(registerError ?? e, context: 'registration');
      throw Exception(appError.userMessage.isNotEmpty ? appError.userMessage : 'Sign up failed. Please try again.');
    }
  }

  /// Email sign-up for any app role, then logs in (experts and sellers land on their "complete profile" dashboard).
  Future<app_user.User> signUpWithEmail({required String name, required String email, required String password, required String userType, String? username}) async {
    try {
      await _userApiService.registerUser(name: name, email: email, password: password, phone: '', role: UserRoleExtension.fromString(userType), username: username);
    } catch (e) {
      final appError = ErrorHandler.handleError(e, context: 'registration');
      throw Exception(appError.userMessage.isNotEmpty ? appError.userMessage : 'Sign up failed. Please try again.');
    }
    return signInWithEmailPassword(email: email, password: password);
  }

  Future<app_user.User> signInWithEmailPassword({required String email, required String password}) async {
    try {
      final result = await _userApiService.loginUser(email: email, password: password);

      final user = result['user'] as app_user.User;
      final token = result['token'] as String;
      final refreshToken = result['refresh_token'] as String? ?? '';

      // Pending/rejected experts may log in: their dashboard shows the status and lets them finish or fix the profile.
      await _saveAuthData(user, token, refreshToken);
      return user;
    } catch (e) {
      // Handle login errors gracefully
      final appError = ErrorHandler.handleError(e, context: 'login');
      throw Exception(appError.userMessage.isNotEmpty 
          ? appError.userMessage 
          : 'Login failed. Please check your credentials and try again.');
    }
  }

  static Future<void>? _googleInit; // google_sign_in 7: initialize() must run exactly once

  Future<app_user.User> signInWithGoogle() async {
    try {
      await (_googleInit ??= GoogleSignIn.instance.initialize());
      final googleUser = await GoogleSignIn.instance.authenticate(scopeHint: ['email', 'profile']);
      final idToken = googleUser.authentication.idToken;
      if (idToken == null) throw Exception('Failed to get Google ID token');
      return await _processGoogleUser(googleUser, idToken);
    } on GoogleSignUpRequiredException {
      rethrow; // the UI sends this user to sign-up
    } catch (e) {
      final errorString = e.toString().toLowerCase();
      if (errorString.contains('canceled') || errorString.contains('cancelled') || errorString.contains('aborted_by_user')) {
        return Future.error('USER_CANCELLED'); // callers stay silent on this (welcome.dart checks the string)
      }
      final appError = ErrorHandler.handleError(e, context: 'login');
      throw Exception(appError.userMessage.isNotEmpty ? appError.userMessage : 'Google Sign-In failed. Please try again.');
    }
  }

  Future<app_user.User> _processGoogleUser(GoogleSignInAccount googleUser, String idToken) async {
    String? profileImageUrl = googleUser.photoUrl;
    if (profileImageUrl != null && profileImageUrl.contains('=s96')) {
      profileImageUrl = profileImageUrl.replaceAll('=s96', '=s400');
    }

    try {
      final loginResult = await _userApiService.loginUser(email: googleUser.email, authType: 'google', googleAccessToken: idToken, googlePhotoUrl: profileImageUrl, googleDisplayName: googleUser.displayName);

      final user = loginResult['user'] as app_user.User;
      final token = loginResult['token'] as String;
      final refreshToken = loginResult['refresh_token'] as String? ?? '';

      await _saveAuthData(user, token, refreshToken);
      return user;
    } catch (loginError) {
      if (loginError is ApiException && loginError.code == 'USER_NOT_REGISTERED') {
        throw GoogleSignUpRequiredException(name: googleUser.displayName ?? googleUser.email.split('@')[0], email: googleUser.email, accessToken: idToken, idToken: idToken);
      }
      rethrow;
    }
  }

  // ---- Firebase phone login (Firebase sends/checks the SMS; our API verifies the Firebase ID token) ----

  /// Sends the SMS code. Returns the verificationId to pass to [confirmFirebasePhone].
  /// [onAutoVerified] fires on Android when the code is read automatically (no typing needed).
  Future<String> startFirebasePhone(String e164,
      {int? resendToken, void Function(int? token)? onResendToken, void Function(fb.PhoneAuthCredential)? onAutoVerified}) {
    final done = Completer<String>();
    fb.FirebaseAuth.instance.verifyPhoneNumber(
      phoneNumber: e164,
      forceResendingToken: resendToken,
      timeout: const Duration(seconds: 60),
      verificationCompleted: (cred) => onAutoVerified?.call(cred),
      verificationFailed: (e) {
        if (!done.isCompleted) done.completeError(Exception(_phoneError(e)));
      },
      codeSent: (id, token) {
        onResendToken?.call(token);
        if (!done.isCompleted) done.complete(id);
      },
      codeAutoRetrievalTimeout: (_) {},
    );
    // Android can verify instantly (verificationCompleted, no codeSent): onAutoVerified finishes the job and
    // this future then times out, so callers must not report that error once onAutoVerified has run.
    return done.future.timeout(const Duration(seconds: 75),
        onTimeout: () => throw Exception('Could not send the code. Please try again.'));
  }

  static String _phoneError(fb.FirebaseAuthException e) => switch (e.code) {
        'invalid-phone-number' => 'That mobile number doesn\'t look right. Please check it.',
        'too-many-requests' => 'Too many attempts. Please wait a few minutes and try again.',
        'quota-exceeded' => 'We couldn\'t send the code right now. Please try again later.',
        'operation-not-allowed' => 'Phone login isn\'t available right now. Please continue with Google or Apple.',
        _ => 'Could not send the code. Please try again.', // never raw Firebase text
      };

  /// Checks the code (or an auto-retrieved credential) and logs in / signs up on our API.
  /// Returns the user and whether the account was just created.
  Future<({app_user.User user, bool isNew})> confirmFirebasePhone(
      {String? verificationId, String? code, fb.PhoneAuthCredential? credential, String userType = 'customer', String? fullName}) async {
    final cred = credential ?? fb.PhoneAuthProvider.credential(verificationId: verificationId!, smsCode: code!);
    try {
      final result = await fb.FirebaseAuth.instance.signInWithCredential(cred);
      final idToken = await result.user!.getIdToken();
      return await _externalLogin('/auth/firebase-phone', {'id_token': idToken, 'user_type': userType, 'full_name': ?fullName});
    } on fb.FirebaseAuthException catch (e) {
      throw Exception(e.code == 'invalid-verification-code' ? 'That code is incorrect. Please check the SMS and try again.'
          : e.code == 'session-expired' ? 'The code has expired. Please request a new one.' : 'Could not verify the code. Please try again.');
    } finally {
      await fb.FirebaseAuth.instance.signOut(); // our own tokens are the session; no Firebase session kept
    }
  }

  /// Change the logged-in user's mobile number: Firebase checks the SMS code for the NEW number, our
  /// API takes the number from the Firebase token (so it can't be faked) and moves the account to it.
  Future<void> changePhoneNumber({String? verificationId, String? code, fb.PhoneAuthCredential? credential}) async {
    final cred = credential ?? fb.PhoneAuthProvider.credential(verificationId: verificationId!, smsCode: code!);
    try {
      final result = await fb.FirebaseAuth.instance.signInWithCredential(cred);
      final idToken = await result.user!.getIdToken();
      await DioClient.instance.post('/users/change-phone', data: {'id_token': idToken});
      await refreshCurrentUser();
    } on fb.FirebaseAuthException catch (e) {
      throw Exception(e.code == 'invalid-verification-code' ? 'That code is incorrect. Please check the SMS and try again.'
          : e.code == 'session-expired' ? 'The code has expired. Please request a new one.' : 'Could not verify the code. Please try again.');
    } on DioException catch (e) {
      final msg = e.response?.data is Map ? (e.response!.data['message'] as String?) : null;
      throw Exception(msg ?? 'Could not change your number. Please check your connection and try again.');
    } finally {
      await fb.FirebaseAuth.instance.signOut(); // our own tokens are the session; no Firebase session kept
    }
  }

  // ---- Sign in with Apple ----
  Future<({app_user.User user, bool isNew})> signInWithApple({String userType = 'customer'}) async {
    final c = await SignInWithApple.getAppleIDCredential(scopes: [AppleIDAuthorizationScopes.email, AppleIDAuthorizationScopes.fullName]);
    final name = [c.givenName, c.familyName].whereType<String>().join(' ').trim();
    return _externalLogin('/auth/apple', {'identity_token': c.identityToken, 'user_type': userType, if (name.isNotEmpty) 'full_name': name});
  }

  Future<({app_user.User user, bool isNew})> _externalLogin(String path, Map<String, dynamic> body) async {
    final Map<String, dynamic> data;
    try {
      final res = await DioClient.instance.post(path, data: body);
      data = res.data['data'] as Map<String, dynamic>;
    } on DioException catch (e) {
      final msg = e.response?.data is Map ? (e.response!.data['message'] as String?) : null;
      throw Exception(msg ?? 'Could not sign in. Please check your connection and try again.');
    }
    final user = app_user.User.fromJson(data['user'] as Map<String, dynamic>);
    await _saveAuthData(user, data['access_token'] as String, data['refresh_token'] as String?);
    return (user: user, isNew: data['is_new_user'] == true);
  }

  /// Permanently delete the signed-in account (server anonymises it), then sign out locally.
  Future<void> deleteAccount() async {
    await DioClient.instance.delete('/users/account');
    await signOut();
  }

  Future<void> signOut() async {
    try {
      await _disconnect();
      if (_googleInit != null) {
        try {
          await GoogleSignIn.instance.disconnect();
        } catch (e) {
          debugPrint('Google sign out error: $e');
        }
      }
      if (_authToken != null) await _userApiService.logoutUser(); // server also drops this device's push tokens
    } catch (e) {
      debugPrint('Logout failed: $e');
    } finally {
      await _clearAuthData();
    }
  }

  Future<app_user.User> updateUserProfile(Map<String, dynamic> userData, {String? profileImagePath, String? panCardImagePath}) async {
    if (_authToken == null) {
      throw Exception('User not authenticated');
    }

    try {
      final updatedUser = await _userApiService.updateUserProfile(userData: userData, profileImagePath: profileImagePath, panCardImagePath: panCardImagePath);

      _currentUser = updatedUser;
      await _saveUserData(updatedUser);
      return updatedUser;
    } on ApiException catch (e) {
      // The server's own sentence (e.g. "Your profile is under review…"), never Dio internals
      throw Exception(e.message);
    }
  }

  /// Throws when the session is over; a network failure throws without logging out
  Future<void> refreshAuthToken() async {
    if (await DioClient.refreshTokens() == null) {
      await _clearAuthData();
      throw Exception('Session expired. Please log in again.');
    }
  }

  Future<void> _saveAuthData(app_user.User user, String token, [String? refreshToken]) async {
    _currentUser = user;
    _authToken = token;


    // Set the global auth token in Dio client
    DioClient.setAuthToken(token);

    // Save to both SharedPreferences (for compatibility) and LocalStorageService (for socket service)
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('auth_token', token);
    await _localStorage.saveAuthToken(token); // Save to secure storage for socket service
    
    if (refreshToken != null && refreshToken.isNotEmpty) {
      await prefs.setString('refresh_token', refreshToken); // DioClient.refreshTokens reads it from here
    }
    await _saveUserData(user);
    
    // Initialize PaymentConfig after successful login
    try {
      await PaymentConfig.instance.initialize();
    } catch (e) {
      debugPrint('PaymentConfig initialization failed: $e');
      // Don't throw error - payment config is not critical for basic app functionality
    }

    // Initialize CartService after successful login (to fetch GST rate)
    try {
      await getIt<CartService>().initialize();
    } catch (e) {
      debugPrint('CartService initialization failed: $e');
      // Don't throw error - cart service is not critical for basic app functionality
    }

    // Update FCM token on server with the fresh auth token
    _updateFcmTokenOnServer();
  }

  /// Update FCM token on server (runs in background, non-blocking)
  Future<void> _updateFcmTokenOnServer() async {
    try {
      final notificationService = NotificationService();

      // Check if FCM token is available
      var fcmToken = notificationService.fcmToken;

      // If not available, initialize the notification service first
      if (fcmToken == null || fcmToken.isEmpty) {
        await notificationService.initialize();
        fcmToken = notificationService.fcmToken;
      }

      if (fcmToken != null && fcmToken.isNotEmpty) {
        await _userApiService.updateFcmToken(fcmToken: fcmToken, voipToken: await notificationService.voipToken());
      }
    } catch (e) {
      debugPrint('FCM token update failed: $e');
      // Don't throw error - FCM token update is not critical
    }
  }

  Future<void> _saveUserData(app_user.User user) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('user_data', jsonEncode(user.toJson()));
    await _localStorage.saveUserMap(user.toJson()); // Save to local storage for socket service
    await _localStorage.saveUserId(user.id); // Save user ID for API calls
  }

  Future<void> _clearAuthData() async {
    _currentUser = null;
    _authToken = null;


    // Clear the global auth token in Dio client
    DioClient.clearAuthToken();

    // Clear from both SharedPreferences and LocalStorageService
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('auth_token');
    await prefs.remove('refresh_token');
    await prefs.remove('user_data');
    
    await _localStorage.clearUserData(); // secure token, user_id, user type, cached options
    await getIt<CartService>().reset(); // the next user must not see this cart

    PaymentConfig.instance.clearCredentials();
  }

  /// Update the online status locally (used by astrologer toggle)
  void updateOnlineStatus(bool isOnline) {
    if (_currentUser != null) {
      _currentUser = _currentUser!.copyWith(isOnline: isOnline);
      _saveUserData(_currentUser!); // so a restart shows the same state
    }
  }

  Future<app_user.User?> refreshCurrentUser() async {
    if (_authToken == null) return null;

    try {
      // The server is the truth for the online switch too. Keeping the phone's old value here
      // brought back a stale "offline" after an app restart or a call.
      _currentUser = await _userApiService.getCurrentUser();

      await _saveUserData(_currentUser!);
      return _currentUser;
    } catch (e) {
      debugPrint('Failed to refresh user data: $e');
      return _currentUser;
    }
  }

  Future<Map<String, List<String>>> getAstrologerOptions() async {
    return await _userApiService.getAstrologerOptions();
  }

  // ---- Email codes (adding/changing the email of a logged-in user) ----

  /// Sends a code to [identifier]; returns {success, expiry_seconds} or {success: false, error}.
  Future<Map<String, dynamic>> sendUnifiedOTP({required String identifier, required String authType}) =>
      _userApiService.sendUnifiedOTP(identifier: identifier, authType: authType);

  /// Checks an email code. Never saves the tokens verify-otp may return: the logged-in session stays as it is.
  Future<Map<String, dynamic>> verifyUnifiedOTP({required String identifier, required String otp, required String authType}) async {
    try {
      return await _userApiService.verifyUnifiedOTP(identifier: identifier, otp: otp, authType: authType);
    } catch (e) {
      final appError = ErrorHandler.handleError(e, context: 'verify-otp');
      return {'success': false, 'error': appError.userMessage.isNotEmpty ? appError.userMessage : 'Failed to verify OTP. Please try again.'};
    }
  }

  /// "Join as Astrologer" with Google (no SMS needed): signs in an existing account, or creates a new
  /// astrologer account from the Google token and logs in. The profile is completed afterwards, as with phone signup.
  Future<app_user.User> signUpAstrologerWithGoogle({UserRole role = UserRole.astrologer}) async {
    try {
      return await signInWithGoogle();
    } on GoogleSignUpRequiredException catch (g) {
      return _googleSignUp(name: g.name, email: g.email, idToken: g.idToken, accessToken: g.accessToken, role: role);
    }
  }
}
