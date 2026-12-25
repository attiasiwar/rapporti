import 'dart:convert';
import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:http/http.dart' as http;

/// 10.0.2.2 = votre PC vu depuis l'émulateur Android.
const _envApiUrl = String.fromEnvironment('API_URL');
String get apiUrl => _envApiUrl.isNotEmpty
    ? _envApiUrl
    : (!kIsWeb && defaultTargetPlatform == TargetPlatform.android
        ? 'http://10.0.2.2:8000'
        : 'http://localhost:8000');
String? token;
String? userName;

Map<String, String> get _auth => {if (token != null) 'Authorization': 'Bearer $token'};

Future<dynamic> _send(http.BaseRequest request) async {
  request.headers.addAll(_auth);
  final r = await http.Response.fromStream(await request.send());
  dynamic data;
  try {
    data = jsonDecode(utf8.decode(r.bodyBytes));
  } on FormatException {
    data = null;
  }
  if (r.statusCode >= 400) {
    final detail = data is Map ? data['detail'] : null;
    throw detail is String ? detail : 'Erreur ${r.statusCode} : vérifiez les champs';
  }
  return data;
}

Future<dynamic> get(String path) => _send(http.Request('GET', Uri.parse('$apiUrl$path')));

Future<dynamic> post(String path, [Map<String, dynamic> body = const {}]) =>
    _send(http.Request('POST', Uri.parse('$apiUrl$path'))
      ..headers['Content-Type'] = 'application/json'
      ..body = jsonEncode(body));

Future<dynamic> put(String path, Map<String, dynamic> body) =>
    _send(http.Request('PUT', Uri.parse('$apiUrl$path'))
      ..headers['Content-Type'] = 'application/json'
      ..body = jsonEncode(body));

Future<dynamic> upload(String path, List<int> bytes, String name) =>
    _send(http.MultipartRequest('POST', Uri.parse('$apiUrl$path'))
      ..files.add(http.MultipartFile.fromBytes('file', bytes, filename: name)));

Future<List<int>> download(String path) async {
  final request = http.Request('GET', Uri.parse('$apiUrl$path'))
    ..headers.addAll(_auth);
  final response = await http.Response.fromStream(await request.send());
  if (response.statusCode >= 400) {
    dynamic data;
    try {
      data = jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      data = null;
    }
    final detail = data is Map ? data['detail'] : null;
    throw detail is String
        ? detail
        : 'Erreur ${response.statusCode} : vérifiez les champs';
  }
  return response.bodyBytes;
}
