/// Converts an OpenKey API base URL into the `/sync/live` WebSocket URI.
Uri syncLiveWebSocketUri(String baseUrl) {
  final trimmed = baseUrl.endsWith('/')
      ? baseUrl.substring(0, baseUrl.length - 1)
      : baseUrl;
  final uri = Uri.parse(trimmed);
  final scheme = switch (uri.scheme) {
    'https' => 'wss',
    'http' => 'ws',
    'wss' => 'wss',
    'ws' => 'ws',
    _ => uri.scheme,
  };
  final path = uri.path.endsWith('/')
      ? '${uri.path}sync/live'
      : '${uri.path}/sync/live';
  return Uri(
    scheme: scheme,
    userInfo: uri.userInfo,
    host: uri.host,
    port: uri.hasPort ? uri.port : null,
    path: path,
  );
}
