import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';

class ApiService {
  final Dio _dio = Dio();

  static const String _baseUrl = 'https://revision.fakepicker.com/backend/api';
  static const String _testToken = 'RD_TEST_BYPASS_2026';

  static bool testMode = false;

  Future<String?> _getToken() async {
    if (testMode) return _testToken;
    return FirebaseAuth.instance.currentUser?.getIdToken();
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
    return _dio.post(
      '$_baseUrl$endpoint',
      data: data,
      options: Options(headers: {'Authorization': 'Bearer $token'}),
    );
  }
}
