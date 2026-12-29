import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// Something the user can be told. [status] is 0 when there is no connection.
class ApiError implements Exception {
  const ApiError(this.status, this.message);

  final int status;
  final String message;

  bool get offline => status == 0;

  @override
  String toString() => message;
}

/// Sends requests to the KashFlow backend. Tests replace it with a fake.
abstract interface class Api {
  Future<Map<String, Object?>> post(
    String path,
    Map<String, Object?> body, {
    String? token,
    Duration wait,
  });
}

class HttpApi implements Api {
  static const _host = 'kash-flow-psi.vercel.app';

  final _client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 15);

  @override
  Future<Map<String, Object?>> post(
    String path,
    Map<String, Object?> body, {
    String? token,
    Duration wait = const Duration(seconds: 30),
  }) async {
    final int status;
    final String text;
    try {
      final request = await _client.postUrl(Uri.https(_host, path));
      request.headers.contentType = ContentType.json;
      if (token != null) {
        request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      }
      request.write(jsonEncode(body));
      final response = await request.close().timeout(wait);
      status = response.statusCode;
      text = await utf8.decodeStream(response).timeout(
        const Duration(seconds: 30),
      );
    } on IOException {
      throw const ApiError(0, _offline);
    } on TimeoutException {
      throw const ApiError(0, _offline);
    }

    Object? reply;
    try {
      reply = text.isEmpty ? null : jsonDecode(text);
    } on FormatException {
      reply = null; // An error page instead of an answer.
    }
    if (status >= 200 && status < 300) {
      return reply is Map<String, Object?> ? reply : const {};
    }
    final detail = reply is Map<String, Object?> ? reply['detail'] : null;
    throw ApiError(
      status,
      detail is String
          ? detail
          : status == 422
          ? 'Check what you typed and try again.'
          : 'KashFlow is not answering. Try again in a minute.',
    );
  }

  static const _offline =
      'Can\'t reach KashFlow. Check your internet and try again.';
}
