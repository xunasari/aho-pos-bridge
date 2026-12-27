/// Temporary TEST-only configuration.
/// Do not replace this value with production data while testing.
class TestEnvironment {
  static const restaurantId = '0e8715e7-ccf7-4e26-8bd0-4bd8572f9fd1';

  /// Configure this per device, for example:
  /// --dart-define=LOCAL_API_BASE_URL=http://192.168.1.50:8080
  static const localApiBaseUrl = String.fromEnvironment('LOCAL_API_BASE_URL');

  static Uri localApiUri(String path) {
    final baseUrl = localApiBaseUrl.trim();

    if (baseUrl.isEmpty) {
      throw StateError(
        'LOCAL_API_BASE_URL is not configured. '
        'Set it to the restaurant server address.',
      );
    }

    return Uri.parse('${baseUrl.replaceFirst(RegExp(r'/$'), '')}/$path');
  }

  static Uri localWebSocketUri() {
    final baseUrl = localApiBaseUrl.trim();

    if (baseUrl.isEmpty) {
      throw StateError(
        'LOCAL_API_BASE_URL is not configured. '
        'Set it to the restaurant server address.',
      );
    }

    final apiUri = Uri.parse(baseUrl);
    final webSocketScheme = switch (apiUri.scheme) {
      'http' => 'ws',
      'https' => 'wss',
      _ => throw StateError('LOCAL_API_BASE_URL must use http or https.'),
    };

    return apiUri.replace(
      scheme: webSocketScheme,
      path: '/ws',
      query: null,
      fragment: null,
    );
  }
}
