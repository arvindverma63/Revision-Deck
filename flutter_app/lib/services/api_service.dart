import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/ai_quota.dart';
import '../models/aspirant_profile.dart';

class ApiService {
  final Dio _dio = Dio(BaseOptions(
    connectTimeout: const Duration(seconds: 15),
    receiveTimeout: const Duration(seconds: 90),
  ));

  ApiService() {
    _dio.interceptors.add(InterceptorsWrapper(onError: (e, handler) {
      noteBlocked(e.response?.statusCode, e.response?.data);
      handler.next(e);
    }));
  }

  /// Set when the server says this account was blocked by an admin; the app then shows a blocked screen.
  static final ValueNotifier<String?> blocked = ValueNotifier<String?>(null);

  static void noteBlocked(int? status, Object? body) {
    if (status == 403 && body is Map && body['code'] == 'account_blocked') {
      final msg = (body['error'] ?? '').toString();
      blocked.value = msg.isEmpty ? 'Your account has been blocked.' : msg;
    }
  }

  static const String _baseUrl = 'https://revision.fakepicker.com/backend/api';
  static const String _testToken = 'RD_TEST_BYPASS_2026';
  static const String testUid = 'test_user_rd_2026';
  static const String _testModeKey = 'test_mode';
  static const String _demoTokenKey = 'demo_token';
  static const String _demoUidKey = 'demo_uid';

  static bool testMode = false;
  static String? _demoToken;
  static String? _demoUid;

  /// Bumped whenever decks are created elsewhere (AI builder, schedules) so lists can reload.
  static final ValueNotifier<int> decksChanged = ValueNotifier<int>(0);
  static final ValueNotifier<AiQuota?> aiQuota = ValueNotifier<AiQuota?>(null);
  static Map<String, dynamic>? _me;
  static AspirantProfile? _aspirant;
  static bool _aspirantLoaded = false;

  static Future<void> loadTestMode() async {
    final prefs = await SharedPreferences.getInstance();
    testMode = prefs.getBool(_testModeKey) ?? false;
    final tok = prefs.getString(_demoTokenKey);
    final uid = prefs.getString(_demoUidKey);
    _demoToken = (tok != null && tok.isNotEmpty) ? tok : null;
    _demoUid = (uid != null && uid.isNotEmpty) ? uid : null;
  }

  static Future<void> setTestMode(bool value) async {
    testMode = value;
    clearSession();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_testModeKey, value);
  }

  static Future<void> setDemoSession(String? token, [String? uid]) async {
    final valid = token != null && token.isNotEmpty && uid != null && uid.isNotEmpty;
    _demoToken = valid ? token : null;
    _demoUid = valid ? uid : null;
    if (valid) testMode = false;
    clearSession();
    final prefs = await SharedPreferences.getInstance();
    if (valid) {
      await prefs.setString(_demoTokenKey, token);
      await prefs.setString(_demoUidKey, uid);
      await prefs.setBool(_testModeKey, false);
    } else {
      await prefs.remove(_demoTokenKey);
      await prefs.remove(_demoUidKey);
    }
  }

  static bool get _hasFirebaseApp => Firebase.apps.isNotEmpty;

  static bool get isSignedIn =>
      (_demoToken != null && _demoToken!.isNotEmpty) ||
      testMode ||
      (_hasFirebaseApp && FirebaseAuth.instance.currentUser != null);

  static String? get currentUid =>
      _demoUid ??
      (testMode
          ? testUid
          : (_hasFirebaseApp ? FirebaseAuth.instance.currentUser?.uid : null));

  static void clearSession() {
    blocked.value = null;
    _me = null;
    _aspirant = null;
    _aspirantLoaded = false;
    aiQuota.value = null;
  }

  static void _syncQuotaFromMap(dynamic payload) {
    if (payload is Map && payload['ai_quota'] is Map) {
      aiQuota.value = AiQuota.fromJson(Map<String, dynamic>.from(payload['ai_quota'] as Map));
    }
  }

  Future<String?> _getToken() async {
    if (_demoToken != null && _demoToken!.isNotEmpty) return _demoToken;
    if (testMode) return _testToken;
    return FirebaseAuth.instance.currentUser?.getIdToken();
  }

  /// Signs into a pre-provisioned Pro demo account for Play Console / reviewer access.
  Future<void> demoLogin({required String email, required String password}) async {
    final res = await _dio.post('$_baseUrl/auth/demo-login', data: {
      'email': email.trim(),
      'password': password,
    });
    final body = res.data;
    if (body is! Map || body['success'] != true || body['data'] is! Map) {
      throw StateError('Unexpected server response');
    }
    final data = Map<String, dynamic>.from(body['data'] as Map);
    final token = (data['token'] ?? '').toString();
    final uid = (data['uid'] ?? '').toString();
    if (token.isEmpty || uid.isEmpty) {
      throw StateError('Missing reviewer session token');
    }
    await setDemoSession(token, uid);
  }

  Future<Response> get(String endpoint, {Map<String, dynamic>? params}) async {
    final token = await _getToken();
    return _dio.get(
      '$_baseUrl$endpoint',
      queryParameters: params,
      options: Options(headers: {'Authorization': 'Bearer $token'}),
    );
  }

  Future<Response> post(String endpoint, Map<String, dynamic> data) async {
    final token = await _getToken();
    try {
      final res = await _dio.post(
        '$_baseUrl$endpoint',
        data: data,
        options: Options(headers: {'Authorization': 'Bearer $token'}),
      );
      if (endpoint == '/users/update') _me = null;
      // A non-JSON body (PHP notice, proxy page) arrives as a String; don't crash the caller on it.
      if (res.data is Map) _syncQuotaFromMap(res.data['data']);
      if (endpoint == '/ai/generate-flashcards') {
        refreshAiQuota();
      }
      return res;
    } on DioException catch (e) {
      if (e.response?.statusCode == 429) {
        refreshAiQuota();
      }
      rethrow;
    }
  }

  Future<Response> postMultipart(
    String endpoint,
    FormData data, {
    ProgressCallback? onSendProgress,
    CancelToken? cancelToken,
  }) async {
    final token = await _getToken();
    try {
      final res = await _dio.post(
        '$_baseUrl$endpoint',
        data: data,
        options: Options(headers: {'Authorization': 'Bearer $token'}),
        onSendProgress: onSendProgress,
        cancelToken: cancelToken,
      );
      if (res.data is Map) _syncQuotaFromMap(res.data['data']);
      return res;
    } on DioException catch (e) {
      if (e.response?.statusCode == 429) refreshAiQuota();
      rethrow;
    }
  }

  Future<Map<String, dynamic>> me({bool refresh = false}) async {
    if (_me != null && !refresh) return _me!;
    // Several widgets ask at startup (each tab's profile button); share one request.
    if (!refresh && _meInFlight != null) return _meInFlight!;
    final f = () async {
      final res = await get('/users/me');
      _me = Map<String, dynamic>.from(res.data['data'] as Map);
      _syncQuotaFromMap(_me);
      return _me!;
    }();
    _meInFlight = f;
    try {
      return await f;
    } finally {
      if (identical(_meInFlight, f)) _meInFlight = null;
    }
  }

  Future<Map<String, dynamic>>? _meInFlight;

  Future<AiQuota?> refreshAiQuota() async {
    try {
      final res = await get('/ai/usage');
      final data = res.data['data'];
      if (data is Map) {
        final q = AiQuota.fromJson(Map<String, dynamic>.from(data));
        aiQuota.value = q;
        return q;
      }
    } catch (_) {}
    return aiQuota.value;
  }

  /// Returns null when the student hasn't created an aspirant profile yet.
  Future<AspirantProfile?> aspirant({bool refresh = false}) async {
    if (_aspirantLoaded && !refresh) return _aspirant;
    final res = await get('/profile/aspirant');
    final data = res.data['data'];
    _aspirant = data is Map ? AspirantProfile.fromJson(Map<String, dynamic>.from(data)) : null;
    _aspirantLoaded = true;
    return _aspirant;
  }

  Future<void> saveAspirant(AspirantProfile profile) async {
    await post('/profile/aspirant', profile.toJson());
    _aspirant = profile.copy();
    _aspirantLoaded = true;
  }
}

String apiErrorMessage(Object e, [String fallback = 'Something went wrong. Please try again.']) {
  if (e is DioException) {
    final data = e.response?.data;
    if (data is Map && data['error'] is String) return data['error'] as String;
    switch (e.type) {
      case DioExceptionType.connectionError:
      case DioExceptionType.connectionTimeout:
        return 'No internet connection. Check your network and try again.';
      case DioExceptionType.receiveTimeout:
        return 'The server took too long to respond. Please try again.';
      default:
        break;
    }
  }
  return fallback;
}
