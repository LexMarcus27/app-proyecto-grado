import 'dart:convert';
import 'dart:io';

const emulatorProjectId = 'demo-contigo-sesion2';

/// An opt-in transport confined to the local Firebase emulators.
final class EmulatorClient {
  EmulatorClient() : _host = Platform.isAndroid ? '10.0.2.2' : '127.0.0.1';

  final String _host;
  final HttpClient _http = HttpClient()
    ..connectionTimeout = const Duration(seconds: 3)
    ..findProxy = (_) => 'DIRECT';
  bool _closed = false;

  static const _timeout = Duration(seconds: 4);
  static const _database =
      '/v1/projects/$emulatorProjectId/databases/(default)/documents';

  Future<Map<String, Object?>> signIn(String email, String password) async =>
      _object(
        await _request(
          'POST',
          Uri.http(
            '$_host:9099',
            '/identitytoolkit.googleapis.com/v1/accounts:signInWithPassword',
            {'key': 'local-emulator-only'},
          ),
          body: {
            'email': email,
            'password': password,
            'returnSecureToken': true,
          },
        ),
      );

  Future<EmulatorDocument> document(
    String collection,
    String id,
    String token,
  ) async => EmulatorDocument.fromJson(
    _object(
      await _request(
        'GET',
        Uri(
          scheme: 'http',
          host: _host,
          port: 8080,
          pathSegments: [..._database.substring(1).split('/'), collection, id],
        ),
        token: token,
      ),
    ),
  );

  /// The rules require this identity field and the active filter.
  Future<List<EmulatorDocument>> associations({
    required String identityField,
    required String uid,
    required String token,
  }) async {
    Map<String, Object> equals(String key, Map<String, Object> value) => {
      'fieldFilter': {
        'field': {'fieldPath': key},
        'op': 'EQUAL',
        'value': value,
      },
    };

    final rows = await _request(
      'POST',
      Uri.http('$_host:8080', '$_database:runQuery'),
      token: token,
      body: {
        'structuredQuery': {
          'from': [
            {'collectionId': 'associations'},
          ],
          'where': {
            'compositeFilter': {
              'op': 'AND',
              'filters': [
                equals(identityField, {'stringValue': uid}),
                equals('active', {'booleanValue': true}),
              ],
            },
          },
        },
      },
    );
    if (rows is! List<Object?>) {
      throw const FormatException('Consulta inválida');
    }
    return [
      for (final row in rows)
        if (_object(row)['document'] case final Map<String, Object?> document)
          EmulatorDocument.fromJson(document),
    ];
  }

  Future<Object?> _request(
    String method,
    Uri uri, {
    String? token,
    Map<String, Object>? body,
  }) async {
    if (_closed) throw const SocketException('Transporte local cerrado');
    final request = await _http.openUrl(method, uri).timeout(_timeout);
    request.followRedirects = false;
    if (token != null) {
      request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
    }
    if (body != null) {
      request.headers.contentType = ContentType.json;
      request.write(jsonEncode(body));
    }
    try {
      final response = await request.close().timeout(_timeout);
      final payload = await utf8.decoder
          .bind(response)
          .join()
          .timeout(_timeout);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw EmulatorRequestException(response.statusCode);
      }
      return jsonDecode(payload);
    } on Exception {
      request.abort();
      rethrow;
    }
  }

  void close() {
    _closed = true;
    _http.close(force: true);
  }
}

Map<String, Object?> _object(Object? input) {
  if (input is Map<String, Object?>) return input;
  throw const FormatException('Respuesta inválida del emulador');
}

final class EmulatorRequestException implements Exception {
  const EmulatorRequestException(this.statusCode);
  final int statusCode;

  bool get accessDenied => statusCode == 401 || statusCode == 403;
  @override
  String toString() => 'EmulatorRequestException($statusCode)';
}

final class EmulatorDocument {
  EmulatorDocument.fromJson(Map<String, Object?> json)
    : id = (json['name'] as String).split('/').last,
      _fields = _object(json['fields']);

  final String id;
  final Map<String, Object?> _fields;

  String? string(String field) => switch (_fields[field]) {
    {'stringValue': final String value} when value.isNotEmpty => value,
    _ => null,
  };

  bool flag(String field) => switch (_fields[field]) {
    {'booleanValue': true} => true,
    _ => false,
  };
}
