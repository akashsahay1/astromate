import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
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
import '../theme/theme_service.dart';
import '../../config/payment_config.dart';
import '../../common/utils/error_handler.dart';
import '../deep_link_service.dart'; // For navigatorKey

class AuthResult {
  final bool success;
  final String? message;
  final app_user.User? user;
  final String? token;

  AuthResult({required this.success, this.message, this.user, this.token});

  factory AuthResult.success({String? message, app_user.User? user, String? token}) {
    return AuthResult(success: true, message: message, user: user, token: token);
  }

  factory AuthResult.failure({required String message}) {
    return AuthResult(success: false, message: message);
  }
}

class GoogleSignUpRequiredException implements Exception {
  final String name;
  final String email;
  final String accessToken;
  final String idToken;

  GoogleSignUpRequiredException({required this.name, required this.email, required this.accessToken, required this.idToken});

  @override
  String toString() => 'Google user needs to complete signup';
}

class CustomerExistsException implements Exception {
  final app_user.User existingUser;
  final String token;

  CustomerExistsException({required this.existingUser, required this.token});

  @override
  String toString() => 'Customer with this email already exists';
}

class AstrologerExistsException implements Exception {
  final app_user.User existingUser;

  AstrologerExistsException({required this.existingUser});

  @override
  String toString() => 'Astrologer with this email already exists';
}

class AstrologerRegistrationSuccessException implements Exception {
  final app_user.User newUser;

  AstrologerRegistrationSuccessException({required this.newUser});

  @override
  String toString() => 'Astrologer registration successful - pending verification';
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

  /// Update theme based on current user type
  void _updateTheme() {
    try {
      final themeService = getIt<ThemeService>();
      themeService.updateForUser(_currentUser);
    } catch (e) {
      debugPrint('⚠️ Failed to update theme: $e');
    }
  }

  /// Reset theme to default (customer theme)
  void _resetTheme() {
    try {
      final themeService = getIt<ThemeService>();
      themeService.reset();
    } catch (e) {
      debugPrint('⚠️ Failed to reset theme: $e');
    }
  }

  /// Handle forced logout when user is deleted or session is invalid
  /// This is called by DioClient when auth fails (401/404 USER_NOT_FOUND)
  Future<void> _handleForcedLogout(String reason) async {
    debugPrint('🚨 Forced logout triggered: $reason');

    // Clear local auth state
    _currentUser = null;
    _authToken = null;
    _resetTheme();

    // Clear stored data
    await _localStorage.removeAuthToken();
    await _localStorage.clearUserMap();
    PaymentConfig.instance.clearCredentials();

    // Disconnect services
    try {
      final callService = CallService.instance;
      await callService.cleanup();
    } catch (e) {
      debugPrint('⚠️ Call cleanup error: $e');
    }

    try {
      final socketService = getIt<SocketService>();
      await socketService.disconnect();
    } catch (e) {
      debugPrint('⚠️ Socket disconnect error: $e');
    }

    // Navigate to welcome screen using global navigator key
    final navigator = navigatorKey.currentState;
    if (navigator != null) {
      debugPrint('🔄 Navigating to welcome screen...');
      navigator.pushNamedAndRemoveUntil('/welcome', (route) => false);
    } else {
      debugPrint('⚠️ Navigator not available for forced logout navigation');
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

    if (savedToken == null) {
      debugPrint('🔐 No saved token found');
      return;
    }

    debugPrint('🔐 Found saved token, restoring session...');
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
        _updateTheme();
        debugPrint('✅ Restored user from local storage: ${_currentUser?.name ?? "no name"}');
      } catch (e) {
        debugPrint('⚠️ Failed to parse saved user data: $e');
      }
    }

    // If we have a user from local storage, we're logged in
    // Try to refresh from API in background (but don't fail if it doesn't work)
    if (_currentUser != null) {
      try {
        final cartService = getIt<CartService>();
        await cartService.initialize();
      } catch (e) {
        debugPrint('⚠️ CartService initialization failed: $e');
      }

      // Optionally refresh user data from API (don't block, don't fail)
      _refreshUserFromApi();
      return;
    }

    // No local user data - try to fetch from API
    debugPrint('🔄 No local user data, fetching from API...');
    try {
      _currentUser = await _userApiService.getCurrentUser(savedToken);
      if (_currentUser != null) {
        await _saveUserData(_currentUser!);
        _updateTheme();
        try {
          final cartService = getIt<CartService>();
          await cartService.initialize();
        } catch (e) {
          debugPrint('⚠️ CartService initialization failed: $e');
        }
      }
    } catch (e) {
      debugPrint('🔄 API fetch failed: $e');
      // Try token refresh as last resort
      try {
        await refreshAuthToken();
        if (_authToken != null) {
          _currentUser = await _userApiService.getCurrentUser(_authToken!);
          if (_currentUser != null) {
            await _saveUserData(_currentUser!);
            _updateTheme();
          }
        }
      } catch (refreshError) {
        debugPrint('🔄 Token refresh also failed: $refreshError');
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
      final freshUser = await _userApiService.getCurrentUser(_authToken!);
      _currentUser = freshUser;
      await _saveUserData(freshUser);
      debugPrint('✅ User data refreshed from API');
    } catch (e) {
      debugPrint('⚠️ Background user refresh failed (non-critical): $e');
      // Don't clear auth - we still have local data
    }
  }

  Future<AuthResult> register({
    required String name,
    required String email,
    required String phone,
    required String password,
    required UserType userType,
    DateTime? dateOfBirth,
    TimeOfDay? timeOfBirth,
    String? placeOfBirth,
    String? gender,
    String? experience,
    String? bio,
    String? languages,
    String? qualifications,
    String? skills,
    String? address,
    String? city,
    String? state,
    String? country,
    String? zip,
    double? callRate,
    double? chatRate,
    double? videoRate,
    String? profileImagePath,
    String? accountHolderName,
    String? accountNumber,
    String? bankName,
    String? ifscCode,
    String? panCardImagePath,
  }) async {
    try {
      String? timeOfBirthStr;
      if (timeOfBirth != null) {
        timeOfBirthStr = '${timeOfBirth.hour.toString().padLeft(2, '0')}:${timeOfBirth.minute.toString().padLeft(2, '0')}';
      }

      final role = userType == UserType.customer ? 'customer' : 'astrologer';

      final user = await registerWithEmailPassword(
        name: name,
        email: email,
        password: password,
        phone: phone,
        role: role,
        dateOfBirth: dateOfBirth,
        timeOfBirth: timeOfBirthStr,
        placeOfBirth: placeOfBirth,
        gender: gender,
        experience: experience,
        bio: bio,
        languages: languages,
        qualifications: qualifications,
        skills: skills,
        address: address,
        city: city,
        state: state,
        country: country,
        zip: zip,
        callRate: callRate,
        chatRate: chatRate,
        videoRate: videoRate,
        profileImagePath: profileImagePath,
        accountHolderName: accountHolderName,
        accountNumber: accountNumber,
        bankName: bankName,
        ifscCode: ifscCode,
        panCardImagePath: panCardImagePath,
      );

      return AuthResult.success(message: 'Registration successful', user: user);
    } on AstrologerRegistrationSuccessException catch (e) {
      return AuthResult.success(message: 'Astrologer registration submitted successfully. Please wait for admin approval.', user: e.newUser);
    } catch (e) {
      // Handle registration errors gracefully
      final appError = ErrorHandler.handleError(e, context: 'registration');
      return AuthResult.failure(message: appError.userMessage.isNotEmpty 
          ? appError.userMessage 
          : 'Registration failed. Please try again.');
    }
  }

  Future<app_user.User> registerWithEmailPassword({
    required String name,
    required String email,
    required String password,
    required String phone,
    required String role,
    DateTime? dateOfBirth,
    String? timeOfBirth,
    String? placeOfBirth,
    String? gender,
    String? authType,
    String? googleAccessToken,
    String? googleIdToken,
    String? experience,
    String? bio,
    String? languages,
    String? qualifications,
    String? skills,
    String? address,
    String? city,
    String? state,
    String? country,
    String? zip,
    double? callRate,
    double? chatRate,
    double? videoRate,
    String? profileImagePath,
    String? accountHolderName,
    String? accountNumber,
    String? bankName,
    String? ifscCode,
    String? panCardImagePath,
  }) async {
    try {
      final user = await _userApiService.registerUser(
        name: name,
        email: email,
        password: password,
        phone: phone,
        role: UserRoleExtension.fromString(role),
        dateOfBirth: dateOfBirth,
        timeOfBirth: timeOfBirth,
        placeOfBirth: placeOfBirth,
        gender: gender,
        authType: authType,
        googleAccessToken: googleAccessToken,
        googleIdToken: googleIdToken,
        experience: experience,
        bio: bio,
        languages: languages,
        qualifications: qualifications,
        skills: skills,
        address: address,
        city: city,
        state: state,
        country: country,
        zip: zip,
        callRate: callRate,
        chatRate: chatRate,
        videoRate: videoRate,
        profileImagePath: profileImagePath,
        accountHolderName: accountHolderName,
        accountNumber: accountNumber,
        bankName: bankName,
        ifscCode: ifscCode,
        panCardImagePath: panCardImagePath,
      );

      if (user.role == UserRole.astrologer) {
        if (profileImagePath != null) {
          try {
            final imageUrl = await _uploadProfileImage(profileImagePath, user.id);
            if (imageUrl != null) {
              await _updateUserProfileImage(user.id, imageUrl);
            }
          } catch (imageError) {
            debugPrint('Profile image upload failed: $imageError');
          }
        }
        throw AstrologerRegistrationSuccessException(newUser: user);
      }

      if (user.role == UserRole.customer) {
        try {
          final loginResult = await _userApiService.loginUser(email: email, password: authType == 'google' ? null : password, authType: authType, googleAccessToken: googleAccessToken);

          final loggedInUser = loginResult['user'] as app_user.User;
          final token = loginResult['token'] as String;
          final refreshToken = loginResult['refresh_token'] as String? ?? '';

          await _saveAuthData(loggedInUser, token, refreshToken);

          if (profileImagePath != null) {
            try {
              final updatedUser = await _userApiService.updateUserProfile(token: token, userData: {}, profileImagePath: profileImagePath);
              await _saveAuthData(updatedUser, token);
              return updatedUser;
            } catch (imageError) {
              debugPrint('Profile image update failed: $imageError');
            }
          }

          return loggedInUser;
        } catch (loginError) {
          return user;
        }
      }

      return user;
    } catch (e) {
      if (e.toString().contains('Email already exists') || e.toString().contains('already exists')) {
        try {
          final loginResult = await _userApiService.loginUser(email: email, password: authType == 'google' ? null : password, authType: authType, googleAccessToken: googleAccessToken);

          final existingUser = loginResult['user'] as app_user.User;
          final token = loginResult['token'] as String;

          if (role.toLowerCase() == 'customer' && existingUser.role == UserRole.customer) {
            final updatedProfileData = <String, dynamic>{};
            if (phone.isNotEmpty) updatedProfileData['phone_number'] = phone;
            if (dateOfBirth != null) updatedProfileData['date_of_birth'] = dateOfBirth.toIso8601String();
            if (timeOfBirth != null) updatedProfileData['time_of_birth'] = timeOfBirth;
            if (placeOfBirth != null) updatedProfileData['place_of_birth'] = placeOfBirth;

            if (updatedProfileData.isNotEmpty || profileImagePath != null) {
              try {
                await _userApiService.updateUserProfile(token: token, userData: updatedProfileData, profileImagePath: profileImagePath);
              } catch (updateError) {
                debugPrint('Profile update failed: $updateError');
              }
            }

            throw CustomerExistsException(existingUser: existingUser, token: token);
          } else if (role.toLowerCase() == 'astrologer' && existingUser.role == UserRole.astrologer) {
            throw AstrologerExistsException(existingUser: existingUser);
          }
        } catch (loginError) {
          debugPrint('Login for existing user failed: $loginError');
        }
      }

      if (e is AstrologerRegistrationSuccessException || e is CustomerExistsException || e is AstrologerExistsException) {
        rethrow;
      }

      // Handle registration errors gracefully
      final appError = ErrorHandler.handleError(e, context: 'registration');
      throw Exception(appError.userMessage.isNotEmpty 
          ? appError.userMessage 
          : 'Registration failed. Please try again.');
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

  Future<app_user.User> signInWithGoogle() async {
    try {
      debugPrint('🔵 AuthService: Starting Google Sign-In');
      // Initialize Google Sign-In
      await GoogleSignIn.instance.initialize();

      // Check if authentication is supported
      if (!GoogleSignIn.instance.supportsAuthenticate()) {
        throw Exception('Google Sign-In authentication not supported on this platform');
      }

      GoogleSignInAccount? googleUser;

      // Listen for authentication events
      final subscription = GoogleSignIn.instance.authenticationEvents.listen((event) {
        if (event is GoogleSignInAuthenticationEventSignIn) {
          googleUser = event.user;
        }
      });

      try {
        // Start the authentication flow
        await GoogleSignIn.instance.authenticate(scopeHint: ['email', 'profile']);

        // Wait a moment for the event to be processed
        await Future.delayed(const Duration(milliseconds: 100));

        if (googleUser == null) {
          throw Exception('Sign in was canceled by user');
        }

        // Get the authentication tokens
        final GoogleSignInAuthentication googleAuth = googleUser!.authentication;

        if (googleAuth.idToken == null) {
          throw Exception('Failed to get Google ID token');
        }

        debugPrint('🔵 AuthService: Processing Google user...');
        debugPrint('🔑 Google ID Token: ${googleAuth.idToken != null ? 'Present' : 'Missing'}');
        return await _processGoogleUser(googleUser!, googleAuth.idToken!);
      } finally {
        await subscription.cancel();
      }
    } on PlatformException catch (e) {
      debugPrint('🚨 AuthService: Platform exception: ${e.message}');
      throw Exception('Platform error during Google Sign-In: ${e.message}');
    } on GoogleSignUpRequiredException {
      // Rethrow GoogleSignUpRequiredException so it can be caught by the UI
      debugPrint('🎯 AuthService: Caught and rethrowing GoogleSignUpRequiredException');
      rethrow;
    } catch (e) {
      debugPrint('🚨 AuthService: Generic exception in signInWithGoogle: ${e.runtimeType} - $e');

      // Check if user cancelled Google Sign-In
      final errorString = e.toString().toLowerCase();
      if (errorString.contains('canceled') ||
          errorString.contains('cancelled') ||
          errorString.contains('aborted_by_user') ||
          errorString.contains('cancelled by user') ||
          e.toString().contains('GoogleSignInExceptionCode.canceled')) {
        debugPrint('🚫 User cancelled Google Sign-In - no error message needed');
        // Return silently without throwing an exception or showing error
        return Future.error('USER_CANCELLED');
      }

      // Handle Google Sign-In errors gracefully
      final appError = ErrorHandler.handleError(e, context: 'login');
      throw Exception(appError.userMessage.isNotEmpty
          ? appError.userMessage
          : 'Google Sign-In failed. Please try again.');
    }
  }

  Future<app_user.User> _processGoogleUser(GoogleSignInAccount googleUser, String idToken) async {
    String? profileImageUrl = googleUser.photoUrl;
    if (profileImageUrl != null && profileImageUrl.contains('=s96')) {
      profileImageUrl = profileImageUrl.replaceAll('=s96', '=s400');
    }

    debugPrint('🔍 Google User Data:');
    debugPrint('   Email: ${googleUser.email}');
    debugPrint('   Name: ${googleUser.displayName}');
    debugPrint('   Original Photo URL: ${googleUser.photoUrl}');
    debugPrint('   Enhanced Photo URL: $profileImageUrl');

    try {
      final loginResult = await _userApiService.loginUser(email: googleUser.email, authType: 'google', googleAccessToken: idToken, googlePhotoUrl: profileImageUrl, googleDisplayName: googleUser.displayName);

      final user = loginResult['user'] as app_user.User;
      final token = loginResult['token'] as String;
      final refreshToken = loginResult['refresh_token'] as String? ?? '';

      debugPrint('🔍 Backend Response:');
      debugPrint('   User profile picture from backend: ${user.profilePicture}');
      debugPrint('   Auth type: ${user.authType}');


      await _saveAuthData(user, token, refreshToken);
      return user;
    } catch (loginError) {
      debugPrint('🔍 Login error for Google user: $loginError');
      // Check if this is specifically a USER_NOT_REGISTERED error
      if (loginError.toString().contains('USER_NOT_REGISTERED')) {
        debugPrint('✅ Confirmed USER_NOT_REGISTERED - throwing GoogleSignUpRequiredException');
        throw GoogleSignUpRequiredException(name: googleUser.displayName ?? googleUser.email.split('@')[0], email: googleUser.email, accessToken: idToken, idToken: idToken);
      }
      // For other login errors, rethrow
      debugPrint('❌ Other login error: $loginError');
      rethrow;
    }
  }

  Future<Map<String, dynamic>> checkVerificationStatus() async {
    if (_authToken == null) {
      throw Exception('User not authenticated');
    }

    try {
      return await _userApiService.checkVerificationStatus(_authToken!);
    } catch (e) {
      throw Exception('Failed to check verification status: ${e.toString()}');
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
    return done.future;
  }

  static String _phoneError(fb.FirebaseAuthException e) => switch (e.code) {
        'invalid-phone-number' => 'That mobile number doesn\'t look right. Please check it.',
        'too-many-requests' => 'Too many attempts. Please wait a few minutes and try again.',
        'quota-exceeded' => 'We couldn\'t send the code right now. Please try again later.',
        'operation-not-allowed' => 'Phone login isn\'t available right now. Please continue with Google or Apple.',
        _ => e.message ?? 'Could not send the code. Please try again.',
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
          : e.code == 'session-expired' ? 'The code has expired. Please request a new one.' : (e.message ?? 'Verification failed'));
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
          : e.code == 'session-expired' ? 'The code has expired. Please request a new one.' : (e.message ?? 'Verification failed'));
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
      // IMPORTANT: Cleanup active calls before disconnecting socket
      // This prevents call errors and unexpected disconnections
      try {
        final callService = CallService.instance;
        await callService.cleanup();
        debugPrint('📞 Cleaned up active calls before logout');
      } catch (e) {
        debugPrint('Call cleanup error: $e');
      }

      // Disconnect socket after call cleanup
      try {
        final socketService = getIt<SocketService>();
        await socketService.disconnect();
        debugPrint('🔌 Disconnected socket');
      } catch (e) {
        debugPrint('Socket disconnect error: $e');
      }

      // Sign out from Google if signed in
      try {
        await GoogleSignIn.instance.disconnect();
      } catch (e) {
        debugPrint('Google sign out error: $e');
      }

      // Sign out from your backend
      if (_authToken != null) {
        await _userApiService.logoutUser(_authToken!);
      }
    } catch (e) {
      debugPrint('Logout failed: ${e.toString()}');
    } finally {
      await _clearAuthData();
    }
  }

  Future<app_user.User> updateUserProfile(Map<String, dynamic> userData, {String? profileImagePath, String? panCardImagePath}) async {
    if (_authToken == null) {
      throw Exception('User not authenticated');
    }

    try {
      final updatedUser = await _userApiService.updateUserProfile(token: _authToken!, userData: userData, profileImagePath: profileImagePath, panCardImagePath: panCardImagePath);

      _currentUser = updatedUser;
      await _saveUserData(updatedUser);
      return updatedUser;
    } catch (e) {
      // If we get a 401 error, try to refresh token first
      if (e.toString().contains('401') || e.toString().contains('AUTHENTICATION_REQUIRED')) {
        debugPrint('🔄 Got 401 error, attempting to refresh token or clear auth');
        try {
          await refreshAuthToken();
          // Try the request again with fresh token
          final updatedUser = await _userApiService.updateUserProfile(token: _authToken!, userData: userData, profileImagePath: profileImagePath, panCardImagePath: panCardImagePath);
          _currentUser = updatedUser;
          await _saveUserData(updatedUser);
          return updatedUser;
        } catch (refreshError) {
          // Token refresh failed, user needs to log in again
          debugPrint('🚨 Token refresh failed, clearing auth data');
          await _clearAuthData();
          throw Exception('Session expired. Please log in again.');
        }
      }
      // Show the server's own sentence (e.g. "Your profile is under review…"), never Dio internals
      final serverMsg = e is DioException && e.response?.data is Map ? (e.response!.data as Map)['message']?.toString() : null;
      throw Exception(serverMsg?.isNotEmpty == true
          ? serverMsg
          : e is DioException && e.response == null
              ? 'No internet connection. Please try again.'
              : "Couldn't save your changes. Please try again.");
    }
  }

  Future<void> refreshAuthToken() async {
    if (await DioClient.refreshTokens() == null) {
      await _clearAuthData();
      throw Exception('Session expired. Please log in again.');
    }
  }

  Future<void> _saveAuthData(app_user.User user, String token, [String? refreshToken]) async {
    _currentUser = user;
    _authToken = token;

    // Update theme based on user type
    _updateTheme();

    // Set the global auth token in Dio client
    DioClient.setAuthToken(token);

    // Save to both SharedPreferences (for compatibility) and LocalStorageService (for socket service)
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('auth_token', token);
    await _localStorage.saveAuthToken(token); // Save to secure storage for socket service
    
    if (refreshToken != null && refreshToken.isNotEmpty) {
      await prefs.setString('refresh_token', refreshToken);
      debugPrint('🔐 Saved refresh token: ${refreshToken.length > 10 ? '${refreshToken.substring(0, 10)}...' : refreshToken}');
    }
    await _saveUserData(user);
    
    // Initialize PaymentConfig after successful login
    try {
      debugPrint('🔧 Initializing PaymentConfig...');
      await PaymentConfig.instance.initialize();
      debugPrint('✅ PaymentConfig initialized successfully');
    } catch (e) {
      debugPrint('⚠️ PaymentConfig initialization failed: $e');
      // Don't throw error - payment config is not critical for basic app functionality
    }

    // Initialize CartService after successful login (to fetch GST rate)
    try {
      debugPrint('🛒 Initializing CartService...');
      final cartService = getIt<CartService>();
      await cartService.initialize();
      debugPrint('✅ CartService initialized successfully');
    } catch (e) {
      debugPrint('⚠️ CartService initialization failed: $e');
      // Don't throw error - cart service is not critical for basic app functionality
    }

    // Update FCM token on server with the fresh auth token
    _updateFcmTokenOnServer(token);
  }

  /// Update FCM token on server (runs in background, non-blocking)
  Future<void> _updateFcmTokenOnServer(String authToken) async {
    try {
      debugPrint('🔔 Updating FCM token on server...');
      final notificationService = NotificationService();

      // Check if FCM token is available
      var fcmToken = notificationService.fcmToken;

      // If not available, initialize the notification service first
      if (fcmToken == null || fcmToken.isEmpty) {
        debugPrint('🔔 FCM token not ready, initializing NotificationService...');
        await notificationService.initialize();
        fcmToken = notificationService.fcmToken;
      }

      if (fcmToken != null && fcmToken.isNotEmpty) {
        await _userApiService.updateFcmToken(authToken, fcmToken: fcmToken, voipToken: await notificationService.voipToken());
        debugPrint('✅ FCM token updated successfully');
      } else {
        debugPrint('⚠️ FCM token still not available (notification permissions may be denied)');
      }
    } catch (e) {
      debugPrint('⚠️ FCM token update failed: $e');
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

    // Reset theme to default (customer theme)
    _resetTheme();

    // Clear the global auth token in Dio client
    DioClient.clearAuthToken();

    // Clear from both SharedPreferences and LocalStorageService
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('auth_token');
    await prefs.remove('refresh_token');
    await prefs.remove('user_data');
    
    await _localStorage.removeAuthToken();
    await _localStorage.clearUserMap();
    
    // Clear PaymentConfig credentials
    PaymentConfig.instance.clearCredentials();
    debugPrint('🔧 PaymentConfig credentials cleared');
  }

  bool get needsProfileCompletion {
    return _currentUser?.role == UserRole.astrologer && _currentUser?.accountStatus == AccountStatus.inactive;
  }

  bool get isAstrologerVerified {
    return _currentUser?.role == UserRole.astrologer && _currentUser?.accountStatus == AccountStatus.active && _currentUser?.verificationStatus == VerificationStatus.verified;
  }

  String get userDisplayName => _currentUser?.name ?? 'User';

  String get userRoleDisplay => _currentUser?.role.displayName ?? 'User';

  Future<void> setCurrentUser(app_user.User user, String token) async {
    await _saveAuthData(user, token);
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
      _currentUser = await _userApiService.getCurrentUser(_authToken!);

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

  Future<String?> _uploadProfileImage(String imagePath, String userId) async {
    return await _userApiService.uploadPublicImage(imagePath, userId);
  }

  Future<void> _updateUserProfileImage(String userId, String imageUrl) async {
    return await _userApiService.updateUserProfileImage(userId, imageUrl);
  }

  Future<void> changePassword({required String currentPassword, required String newPassword}) async {
    if (_authToken == null) {
      throw Exception('User not authenticated');
    }

    // Let the userApiService handle the error and propagate it naturally
    // The ErrorHandler will take care of converting DioExceptions to user-friendly messages
    await _userApiService.changePassword(
      token: _authToken!,
      currentPassword: currentPassword,
      newPassword: newPassword,
    );
  }

  // Phone Authentication Methods

  // Unified Authentication Methods

  /// Send OTP to email or phone for authentication
  /// For phone: use countryCode + phoneNumber
  /// For email: use identifier + authType='email'
  Future<Map<String, dynamic>> sendUnifiedOTP({
    String? identifier,
    String? authType,
    String? countryCode,
    String? phoneNumber,
  }) async {
    try {
      return await _userApiService.sendUnifiedOTP(
        identifier: identifier,
        authType: authType,
        countryCode: countryCode,
        phoneNumber: phoneNumber,
      );
    } catch (e) {
      final appError = ErrorHandler.handleError(e, context: 'send-otp');
      return {
        'success': false,
        'error': appError.userMessage.isNotEmpty
            ? appError.userMessage
            : 'Failed to send OTP. Please try again.'
      };
    }
  }

  /// Verify OTP for unified authentication (email or phone)
  ///
  /// Set [skipTokenSave] to true when verifying email for an existing logged-in user
  /// (e.g., adding email to profile). This prevents replacing the current user's auth tokens.
  Future<Map<String, dynamic>> verifyUnifiedOTP({
    required String identifier,
    required String otp,
    required String authType,
    bool skipTokenSave = false,
  }) async {
    try {
      final result = await _userApiService.verifyUnifiedOTP(
        identifier: identifier,
        otp: otp,
        authType: authType,
      );

      // If user exists, save auth data (unless skipped for email verification)
      if (result['success'] && result['user'] != null && !skipTokenSave) {
        final user = result['user'] as app_user.User;
        final token = result['access_token'] as String;
        final refreshToken = result['refresh_token'] as String? ?? '';

        await _saveAuthData(user, token, refreshToken);
      }

      return result;
    } catch (e) {
      final appError = ErrorHandler.handleError(e, context: 'verify-otp');
      return {
        'success': false,
        'error': appError.userMessage.isNotEmpty
            ? appError.userMessage
            : 'Failed to verify OTP. Please try again.'
      };
    }
  }

  /// Link an additional auth method (email or phone) to existing account
  Future<Map<String, dynamic>> linkAccount({
    required String token,
    required String linkType,
    required String identifier,
    required String otp,
  }) async {
    try {
      final result = await _userApiService.linkAccount(
        token: token,
        linkType: linkType,
        identifier: identifier,
        otp: otp,
      );

      // Update current user if successful
      if (result['success'] && result['user'] != null) {
        _currentUser = result['user'] as app_user.User;
        await _saveUserData(_currentUser!);
      }

      return result;
    } catch (e) {
      final appError = ErrorHandler.handleError(e, context: 'link-account');
      return {
        'success': false,
        'error': appError.userMessage.isNotEmpty
            ? appError.userMessage
            : 'Failed to link account. Please try again.'
      };
    }
  }

  /// Get current auth token
  Future<String?> getAuthToken() async {
    return _authToken;
  }

  // Legacy Phone Authentication Methods (for backward compatibility)

  /// Send OTP to phone number for verification (signup)
  @Deprecated('Use sendUnifiedOTP with authType="phone" instead')
  Future<Map<String, dynamic>> sendOTP(String phoneNumber) async {
    try {
      return await _userApiService.sendOTP(phoneNumber);
    } catch (e) {
      final appError = ErrorHandler.handleError(e, context: 'send-otp');
      return {
        'success': false,
        'error': appError.userMessage.isNotEmpty
            ? appError.userMessage
            : 'Failed to send OTP. Please try again.'
      };
    }
  }

  /// Send OTP to phone number for login
  Future<Map<String, dynamic>> sendOTPForLogin(String phoneNumber) async {
    try {
      return await _userApiService.sendOTPForLogin(phoneNumber);
    } catch (e) {
      final appError = ErrorHandler.handleError(e, context: 'send-otp-login');
      return {
        'success': false,
        'error': appError.userMessage.isNotEmpty
            ? appError.userMessage
            : 'Failed to send OTP. Please try again.'
      };
    }
  }

  /// Verify OTP code for phone number
  Future<Map<String, dynamic>> verifyOTP(String phoneNumber, String otp) async {
    try {
      return await _userApiService.verifyOTP(phoneNumber, otp);
    } catch (e) {
      final appError = ErrorHandler.handleError(e, context: 'verify-otp');
      return {
        'success': false,
        'error': appError.userMessage.isNotEmpty
            ? appError.userMessage
            : 'Failed to verify OTP. Please try again.'
      };
    }
  }

  /// Complete phone signup and create user account
  Future<Map<String, dynamic>> phoneSignUp(
    String phoneNumber,
    String fullName,
    String userType, {
    String? dateOfBirth,
    String? timeOfBirth,
    String? placeOfBirth,
    String? gender,
  }) async {
    try {
      final result = await _userApiService.phoneSignUp(
        phoneNumber,
        fullName,
        userType,
        dateOfBirth: dateOfBirth,
        timeOfBirth: timeOfBirth,
        placeOfBirth: placeOfBirth,
        gender: gender,
      );

      if (result['success']) {
        final user = result['user'] as app_user.User;
        final token = result['access_token'] as String;
        final refreshToken = result['refresh_token'] as String? ?? '';

        await _saveAuthData(user, token, refreshToken);

        return {
          'success': true,
          'user': user,
          'token': token,
        };
      }

      return result;
    } catch (e) {
      final appError = ErrorHandler.handleError(e, context: 'phone-signup');
      return {
        'success': false,
        'error': appError.userMessage.isNotEmpty
            ? appError.userMessage
            : 'Failed to create account. Please try again.'
      };
    }
  }

  /// Complete phone login and fetch user data with tokens
  Future<Map<String, dynamic>> phoneLoginComplete(String phoneNumber) async {
    try {
      final result = await _userApiService.phoneLoginComplete(phoneNumber);

      if (result['success']) {
        final user = result['user'] as app_user.User;
        final token = result['access_token'] as String;
        final refreshToken = result['refresh_token'] as String? ?? '';

        await _saveAuthData(user, token, refreshToken);

        return {
          'success': true,
          'user': user,
          'token': token,
        };
      }

      return result;
    } catch (e) {
      final appError = ErrorHandler.handleError(e, context: 'phone-login-complete');
      return {
        'success': false,
        'error': appError.userMessage.isNotEmpty
            ? appError.userMessage
            : 'Failed to login. Please try again.'
      };
    }
  }

  /// Register astrologer with minimal info (name + phone only)
  /// Used for simplified astrologer signup flow
  /// "Join as Astrologer" with Google (no SMS needed): signs in an existing account, or creates a new
  /// astrologer account from the Google token and logs in. The profile is completed afterwards, as with phone signup.
  Future<app_user.User> signUpAstrologerWithGoogle({UserRole role = UserRole.astrologer}) async {
    try {
      return await signInWithGoogle();
    } on GoogleSignUpRequiredException catch (g) {
      await _userApiService.registerUser(
        name: g.name,
        email: g.email,
        password: '',
        phone: '',
        role: role, // astrologer or pandit
        authType: 'google',
        googleIdToken: g.idToken,
        googleAccessToken: g.accessToken,
      );
      final r = await _userApiService.loginUser(email: g.email, authType: 'google', googleAccessToken: g.idToken);
      final user = r['user'] as app_user.User;
      await _saveAuthData(user, r['token'] as String, r['refresh_token'] as String? ?? '');
      return user;
    }
  }

  Future<Map<String, dynamic>> registerAstrologerMinimal({
    required String fullName,
    required String phoneNumber,
  }) async {
    try {
      final result = await _userApiService.registerAstrologerMinimal(
        fullName: fullName,
        phoneNumber: phoneNumber,
      );

      if (result['success']) {
        final user = result['user'] as app_user.User;
        final token = result['access_token'] as String;
        final refreshToken = result['refresh_token'] as String? ?? '';

        await _saveAuthData(user, token, refreshToken);

        return {
          'success': true,
          'user': user,
          'token': token,
        };
      }

      return result;
    } catch (e) {
      final appError = ErrorHandler.handleError(e, context: 'register-astrologer');
      return {
        'success': false,
        'error': appError.userMessage.isNotEmpty
            ? appError.userMessage
            : 'Failed to create account. Please try again.'
      };
    }
  }

}
