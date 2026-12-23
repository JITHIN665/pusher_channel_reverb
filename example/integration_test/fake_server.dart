import 'dart:convert';
import 'dart:io';

/// A minimal server speaking the Pusher protocol, as Laravel Reverb does.
class FakeServer {
  FakeServer._(this._server);

  static const socketId = '123.456';

  final HttpServer _server;

  /// The bodies of the received auth requests, decoded.
  final authRequests = <Map<String, String>>[];

  /// The headers of the last auth request.
  HttpHeaders? authHeaders;

  /// All messages received from clients.
  final messages = <Map<String, dynamic>>[];

  int get port => _server.port;

  static Future<FakeServer> start({int port = 0}) async {
    final server =
        FakeServer._(await HttpServer.bind(InternetAddress.loopbackIPv4, port));
    server._server.listen(server._handle);
    return server;
  }

  Future<void> stop() => _server.close(force: true);

  Future<void> _handle(HttpRequest request) async {
    if (WebSocketTransformer.isUpgradeRequest(request)) {
      final socket = await WebSocketTransformer.upgrade(request);
      _send(socket, 'pusher:connection_established',
          {'socket_id': socketId, 'activity_timeout': 30});
      socket.listen((message) => _onMessage(socket, jsonDecode(message)));
      return;
    }
    final response = request.response;
    response.headers
      ..set('Access-Control-Allow-Origin', '*')
      ..set('Access-Control-Allow-Headers', '*');
    if (request.method == 'POST') {
      final body =
          Uri.splitQueryString(await utf8.decoder.bind(request).join());
      authRequests.add(body);
      authHeaders = request.headers;
      final channel = body['channel_name']!;
      if (channel.contains('forbidden')) {
        response.statusCode = 403;
      } else {
        response.headers.contentType = ContentType.json;
        response.write(jsonEncode({
          'auth': 'key:signature',
          if (channel.startsWith('presence-'))
            'channel_data': '{"user_id":"me","user_info":{"name":"Me"}}',
        }));
      }
    }
    await response.close();
  }

  void _onMessage(WebSocket socket, Map<String, dynamic> message) {
    messages.add(message);
    final data = message['data'];
    switch (message['event']) {
      case 'pusher:ping':
        _send(socket, 'pusher:pong', {});
      case 'pusher:subscribe':
        final String channel = data['channel'];
        final presence = channel.startsWith('presence-');
        _send(
            socket,
            'pusher_internal:subscription_succeeded',
            presence
                ? {
                    'presence': {
                      'count': 1,
                      'ids': ['me'],
                      'hash': {
                        'me': {'name': 'Me'}
                      }
                    }
                  }
                : {},
            channel);
        if (presence) {
          _send(
              socket,
              'pusher_internal:member_added',
              {
                'user_id': 'other',
                'user_info': {'name': 'Other'}
              },
              channel);
          // Claims to be from somebody else than the server says it is.
          _send(socket, 'client-spoof', {'user_id': 'admin'}, channel, 'other');
        }
        _send(socket, 'greeting', {'hello': 'world'}, channel);
    }
  }

  void _send(WebSocket socket, String event, Object data,
      [String? channel, String? userId]) {
    socket.add(jsonEncode({
      'event': event,
      'data': jsonEncode(data),
      if (channel != null) 'channel': channel,
      if (userId != null) 'user_id': userId,
    }));
  }
}
