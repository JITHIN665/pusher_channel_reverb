import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:flutter/services.dart';
import 'package:flutter_web_plugins/flutter_web_plugins.dart';

@JS('Error')
extension type _JSError._(JSObject _) implements JSObject {
  external _JSError(String message);
}

/// The parts of pusher-js used by this plugin.
@JS('Pusher')
extension type _Pusher._(JSObject _) implements JSObject {
  external _Pusher(String key, JSObject options);
  external static set logToConsole(bool value);
  external _Connection get connection;
  external _Channel? channel(String name);
  external _Channel subscribe(String name);
  external void unsubscribe(String name);
  external void connect();
  external void disconnect();
  @JS('unbind_all')
  external void unbindAll();
}

extension type _Connection._(JSObject _) implements JSObject {
  @JS('socket_id')
  external String? get socketId;
  external void bind(String event, JSFunction callback);
  @JS('unbind_all')
  external void unbindAll();
}

extension type _Channel._(JSObject _) implements JSObject {
  external String get name;
  external _Members? get members;
  external void bind(String event, JSFunction callback);
  external bool trigger(String event, JSAny? data);
  @JS('unbind_all')
  external void unbindAll();
}

extension type _Members._(JSObject _) implements JSObject {
  @JS('myID')
  external JSAny? get myId;
}

/// A web implementation of the PusherChannelsFlutter plugin, using pusher-js.
class PusherChannelsFlutterWeb {
  PusherChannelsFlutterWeb._(this._methodChannel);

  final MethodChannel _methodChannel;
  _Pusher? _pusher;

  static void registerWith(Registrar registrar) {
    final channel = MethodChannel(
      'pusher_reverb',
      const StandardMethodCodec(),
      registrar,
    );
    channel.setMethodCallHandler(
        PusherChannelsFlutterWeb._(channel)._handleMethodCall);
  }

  Future<dynamic> _handleMethodCall(MethodCall call) async {
    if (call.method == 'init') return _init(call.arguments as Map);

    final pusher = _pusher;
    if (pusher == null) {
      throw PlatformException(
          code: 'NOT_INITIALIZED', message: 'Call init() first');
    }
    switch (call.method) {
      case 'connect':
        pusher.connect();
      case 'disconnect':
        pusher.disconnect();
      case 'subscribe':
        _subscribe(pusher, call.arguments['channelName'] as String);
      case 'unsubscribe':
        final name = call.arguments['channelName'] as String;
        final channel = pusher.channel(name);
        pusher.unsubscribe(name);
        channel?.unbindAll();
      case 'trigger':
        final name = call.arguments['channelName'] as String;
        final channel = pusher.channel(name);
        if (channel == null) {
          throw PlatformException(
              code: 'NOT_SUBSCRIBED', message: 'Not subscribed to $name');
        }
        channel.trigger(call.arguments['eventName'] as String,
            (call.arguments['data'] as Object?).jsify());
      case 'getSocketId':
        return pusher.connection.socketId;
      default:
        throw MissingPluginException('Unknown method ${call.method}');
    }
  }

  void _init(Map args) {
    if (!globalContext.has('Pusher')) {
      throw PlatformException(
        code: 'PUSHER_JS_MISSING',
        message: 'pusher-js is not loaded. Add its script tag to '
            'web/index.html, see the pusher_channel_reverb README.',
      );
    }
    _pusher
      ?..connection.unbindAll()
      ..unbindAll()
      ..disconnect();

    final options = JSObject();
    void set(String name, Object? value) {
      if (value != null) options[name] = value.jsify();
    }

    final host = args['host'];
    // pusher-js insists on a cluster, even when it is unused.
    set('cluster', args['cluster'] ?? (host != null ? '' : 'mt1'));
    if (host != null) {
      // The http options keep the fallback transports from contacting Pusher's
      // servers instead of the configured host.
      set('wsHost', host);
      set('httpHost', host);
      set('httpPort', args['wsPort']);
      set('httpsPort', args['wssPort']);
    }
    set('wsPort', args['wsPort']);
    set('wssPort', args['wssPort']);
    set('forceTLS', args['useTLS']);
    set('activityTimeout', args['activityTimeout']);
    set('pongTimeout', args['pongTimeout']);
    set('enableStats', args['enableStats']);
    set('disabledTransports', args['disabledTransports']);
    // Self-hosted servers only speak websocket.
    set('enabledTransports',
        args['enabledTransports'] ?? (host != null ? ['ws', 'wss'] : null));
    set('ignoreNullOrigin', args['ignoreNullOrigin']);
    set('authTransport', args['authTransport']);
    set('authEndpoint', args['authEndpoint']);
    set('auth', args['authParams']);
    if (args['authorizer'] == true) {
      options['authorizer'] = _createAuthorizer.toJS;
    }
    if (args['logToConsole'] != null) {
      _Pusher.logToConsole = args['logToConsole'] as bool;
    }

    // pusher-js connects as soon as it is constructed.
    final pusher = _Pusher(args['apiKey'] as String, options);
    _pusher = pusher;
    pusher.connection
      ..bind('error', _onError.toJS)
      ..bind('message', _onMessage.toJS)
      ..bind('state_change', _onStateChange.toJS);
  }

  void _subscribe(_Pusher pusher, String name) {
    final isNew = pusher.channel(name) == null;
    final channel = pusher.subscribe(name);
    if (isNew) {
      // A failed auth request is only reported on the channel itself.
      channel.bind(
          'pusher:subscription_error',
          ((JSAny? error) {
            final details = _toMap(error);
            _methodChannel.invokeMethod('onSubscriptionError', {
              'message': details['error']?.toString() ?? 'Subscription failed',
              'error': details.toString(),
            });
          }).toJS);
    }
  }

  JSObject _createAuthorizer(JSObject channel, JSObject options) {
    final channelName = (channel as _Channel).name;
    void authorize(String socketId, JSFunction callback) {
      _authorize(channelName, socketId, options).then(
        (auth) => callback.callAsFunction(null, null, auth),
        onError: (Object e) =>
            callback.callAsFunction(null, _JSError(e.toString()), null),
      );
    }

    return JSObject()..['authorize'] = authorize.toJS;
  }

  Future<JSAny?> _authorize(
      String channelName, String socketId, JSObject options) async {
    final data = await _methodChannel.invokeMethod<Map>('onAuthorizer', {
      'channelName': channelName,
      'socketId': socketId,
      'options': {
        for (final key in ['authTransport', 'authEndpoint', 'auth'])
          key: options[key].dartify(),
      },
    });
    if (data?['auth'] is! String) {
      throw StateError('onAuthorizer returned no auth for $channelName');
    }
    return {
      for (final key in ['auth', 'channel_data', 'shared_secret'])
        if (data![key] != null) key: data[key],
    }.jsify();
  }

  void _onError(JSAny? jsError) {
    final error = _toMap(jsError);
    // Protocol errors carry {code, message}, the others only have a type.
    final data = error['data'];
    final details = data is Map ? data : const {};
    _methodChannel.invokeMethod('onError', {
      'message': (details['message'] ?? error['type'] ?? 'Connection error')
          .toString(),
      'code': details['code'],
      'error': error.toString(),
    });
  }

  void _onMessage(JSAny? jsMessage) {
    final message = _toMap(jsMessage);
    final event = message['event']?.toString() ?? '';
    final channel = message['channel']?.toString() ?? '';
    final data = message['data'];

    switch (event) {
      case 'pusher_internal:subscription_error':
        _methodChannel.invokeMethod('onSubscriptionError', {
          'message': 'Subscription to $channel failed',
          'error': data?.toString(),
        });
      case 'pusher_internal:member_added':
      case 'pusher_internal:member_removed':
        if (data is! Map) return;
        _methodChannel.invokeMethod(
            event.endsWith('added') ? 'onMemberAdded' : 'onMemberRemoved', {
          'channelName': channel,
          'user': {
            'userId': data['user_id']?.toString(),
            'userInfo': data['user_info'],
          },
        });
      default:
        // Only the top level user_id is set by the server. One inside of data
        // is chosen by the sender and must not be used to identify them.
        Object? userId = message['user_id'];
        if (event == 'pusher_internal:subscription_succeeded' &&
            channel.startsWith('presence-')) {
          userId = _pusher?.channel(channel)?.members?.myId.dartify();
        }
        _methodChannel.invokeMethod('onEvent', {
          'channelName': channel,
          'eventName': event,
          'data': data,
          'userId': userId?.toString(),
        });
    }
  }

  void _onStateChange(JSAny? jsState) {
    final state = _toMap(jsState);
    _methodChannel.invokeMethod('onConnectionStateChange', {
      'currentState': state['current']?.toString() ?? '',
      'previousState': state['previous']?.toString() ?? '',
    });
  }

  static Map _toMap(JSAny? value) {
    final converted = value.dartify();
    return converted is Map ? converted : const {};
  }
}
