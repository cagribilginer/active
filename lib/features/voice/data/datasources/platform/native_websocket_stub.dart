import 'package:web_socket_channel/web_socket_channel.dart';

WebSocketChannel connectNativeWebSocket(Uri uri, String apiKey) {
  throw UnsupportedError(
    'Native WebSocket connections are not available on Flutter Web.',
  );
}
