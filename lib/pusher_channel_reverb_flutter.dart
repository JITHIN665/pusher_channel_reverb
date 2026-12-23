import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// An event received from, or sent to, a channel.
class PusherEvent {
  String channelName;
  String eventName;
  dynamic data;

  /// The server-verified id of the member that sent a client event on a
  /// presence channel, or null for every other event.
  String? userId;

  PusherEvent({
    required this.channelName,
    required this.eventName,
    this.data,
    this.userId,
  });

  @override
  String toString() =>
      '{ channelName: $channelName, eventName: $eventName, data: $data, userId: $userId }';
}

/// A member of a presence channel.
class PusherMember {
  String userId;
  dynamic userInfo;

  PusherMember(this.userId, this.userInfo);

  @override
  String toString() => '{ userId: $userId, userInfo: $userInfo }';
}

/// A channel subscription created by [PusherChannelsFlutter.subscribe].
class PusherChannel {
  String channelName;
  Map<String, PusherMember> members = {};
  PusherMember? me;
  int subscriptionCount = 0;

  Function(dynamic data)? onSubscriptionSucceeded;
  Function(dynamic event)? onEvent;
  Function(PusherMember member)? onMemberAdded;
  Function(PusherMember member)? onMemberRemoved;
  Function(int subscriptionCount)? onSubscriptionCount;

  PusherChannel({
    required this.channelName,
    this.onSubscriptionSucceeded,
    this.onEvent,
    this.onMemberAdded,
    this.onMemberRemoved,
    this.onSubscriptionCount,
    this.me,
  });

  Future<void> unsubscribe() async {
    return PusherChannelsFlutter.getInstance()
        .unsubscribe(channelName: channelName);
  }

  Future<void> trigger(PusherEvent event) async {
    if (event.channelName != channelName) {
      throw ArgumentError('Event is not for this channel');
    }
    return PusherChannelsFlutter.getInstance().trigger(event);
  }
}

/// Client for Laravel Reverb, Pusher Channels and compatible servers.
class PusherChannelsFlutter {
  static PusherChannelsFlutter? _instance;

  MethodChannel methodChannel = const MethodChannel('pusher_reverb');
  Map<String, PusherChannel> channels = {};
  String connectionState = 'DISCONNECTED';
  Function(String currentState, String previousState)? onConnectionStateChange;
  Function(String channelName, dynamic data)? onSubscriptionSucceeded;
  Function(String message, dynamic error)? onSubscriptionError;
  Function(String event, String reason)? onDecryptionFailure;
  Function(String message, int? code, dynamic error)? onError;
  Function(PusherEvent event)? onEvent;
  Function(String channelName, PusherMember member)? onMemberAdded;
  Function(String channelName, PusherMember member)? onMemberRemoved;
  Function(String channelName, String socketId, dynamic options)? onAuthorizer;
  Function(String channelName, int subscriptionCount)? onSubscriptionCount;

  /// The shared client instance.
  static PusherChannelsFlutter getInstance() {
    _instance ??= PusherChannelsFlutter();
    return _instance!;
  }

  /// Configures the client. Call this before any other method.
  ///
  /// For Laravel Reverb or another self-hosted server pass [host] and, when it
  /// isn't on the default port, [wssPort] (or [wsPort] with [useTLS] false).
  /// For Pusher Channels pass [cluster].
  ///
  /// [activityTimeout] and [pongTimeout] are in milliseconds.
  Future<void> init({
    required String apiKey,
    String? cluster,
    String? host,
    int? wsPort, // The port to which non TLS connections will be made.
    int? wssPort, // The port to which encrypted connections will be made.
    bool? useTLS, // Defaults to true. Only disable for local development.
    int? activityTimeout,
    int? pongTimeout,
    int? maxReconnectionAttempts,
    int? maxReconnectGapInSeconds,
    String? proxy, // pusher-websocket-java only
    bool? enableStats, // pusher-js only
    List<String>? disabledTransports, // pusher-js only
    List<String>? enabledTransports, // pusher-js only
    bool? ignoreNullOrigin, // pusher-js only
    String? authEndpoint,
    String? authTransport, // pusher-js only
    Map<String, Map<String, String>>? authParams, // 'params' is pusher-js only
    bool? logToConsole, // pusher-js only
    Function(String currentState, String previousState)?
        onConnectionStateChange,
    Function(String channelName, dynamic data)? onSubscriptionSucceeded,
    Function(String message, dynamic error)? onSubscriptionError,
    Function(String event, String reason)? onDecryptionFailure,
    Function(String message, int? code, dynamic error)? onError,
    Function(PusherEvent event)? onEvent,
    Function(String channelName, PusherMember member)? onMemberAdded,
    Function(String channelName, PusherMember member)? onMemberRemoved,
    Function(String channelName, String socketId, dynamic options)?
        onAuthorizer,
    Function(String channelName, int subscriptionCount)? onSubscriptionCount,
  }) async {
    methodChannel.setMethodCallHandler(_platformCallHandler);
    this.onConnectionStateChange = onConnectionStateChange;
    this.onError = onError;
    this.onSubscriptionSucceeded = onSubscriptionSucceeded;
    this.onEvent = onEvent;
    this.onSubscriptionError = onSubscriptionError;
    this.onDecryptionFailure = onDecryptionFailure;
    this.onMemberAdded = onMemberAdded;
    this.onMemberRemoved = onMemberRemoved;
    this.onAuthorizer = onAuthorizer;
    this.onSubscriptionCount = onSubscriptionCount;
    if (!kIsWeb) {
      // The native clients send a form encoded body, so overriding its
      // content type makes the server unable to read the auth request.
      assert(
          !(authParams?['headers'] ?? const {})
              .keys
              .any((name) => name.toLowerCase() == 'content-type'),
          'authParams headers must not contain Content-Type');
    }
    await methodChannel.invokeMethod('init', {
      "apiKey": apiKey,
      "cluster": cluster,
      "useTLS": useTLS,
      "wsPort": wsPort,
      "wssPort": wssPort,
      "host": host,
      "activityTimeout": activityTimeout,
      "pongTimeout": pongTimeout,
      "maxReconnectionAttempts": maxReconnectionAttempts,
      "maxReconnectGapInSeconds": maxReconnectGapInSeconds,
      "authorizer": onAuthorizer != null ? true : null,
      "proxy": proxy,
      "enableStats": enableStats,
      "disabledTransports": disabledTransports,
      "enabledTransports": enabledTransports,
      "ignoreNullOrigin": ignoreNullOrigin,
      "authEndpoint": authEndpoint,
      "authTransport": authTransport,
      "authParams": authParams,
      "logToConsole": logToConsole,
    });
  }

  Future<dynamic> _platformCallHandler(MethodCall call) async {
    final String? channelName = call.arguments['channelName'];
    final String? eventName = call.arguments['eventName'];
    final dynamic data = call.arguments['data'];
    final dynamic user = call.arguments['user'];
    final String? userId = call.arguments["userId"];
    switch (call.method) {
      case 'onConnectionStateChange':
        connectionState = call.arguments['currentState'].toUpperCase();
        onConnectionStateChange?.call(
            call.arguments['currentState'].toUpperCase(),
            call.arguments['previousState'].toUpperCase());
        return Future.value(null);
      case 'onError':
        onError?.call(call.arguments['message']?.toString() ?? '',
            _toInt(call.arguments['code']), call.arguments['error']);
        return Future.value(null);
      case 'onEvent':
        switch (eventName) {
          case 'pusher:subscription_succeeded':
          case 'pusher_internal:subscription_succeeded':
            // Depending on the platform implementation we get json or a Map.
            final decodedData = _decode(data);
            final presence =
                decodedData is Map ? decodedData['presence'] : null;
            final hash = presence is Map ? presence['hash'] : null;
            // An empty PHP array is encoded as a list instead of a map.
            (hash is Map ? hash : const {}).forEach((userId_, userInfo) {
              var member = PusherMember(userId_, userInfo);
              channels[channelName]?.members[userId_] = member;
              if (userId_ == userId) {
                channels[channelName]?.me = member;
              }
            });
            onSubscriptionSucceeded?.call(channelName!, decodedData);
            channels[channelName]?.onSubscriptionSucceeded?.call(decodedData);
            break;
          case 'pusher:subscription_count':
          case 'pusher_internal:subscription_count':
            // Depending on the platform implementation we get json or a Map.
            final decodedData = _decode(data);
            final subscriptionCount = _toInt(
                decodedData is Map ? decodedData['subscription_count'] : null);
            if (subscriptionCount == null) break;
            channels[channelName]?.subscriptionCount = subscriptionCount;
            onSubscriptionCount?.call(channelName!, subscriptionCount);
            channels[channelName]?.onSubscriptionCount?.call(subscriptionCount);
            break;
        }
        final event = PusherEvent(
            channelName: channelName!,
            eventName: eventName!.replaceFirst("pusher_internal", "pusher"),
            data: data,
            userId: call.arguments['userId']);
        onEvent?.call(event);
        channels[channelName]?.onEvent?.call(event);
        return Future.value(null);
      case 'onSubscriptionError':
        onSubscriptionError?.call(call.arguments['message']?.toString() ?? '',
            call.arguments['error']);
        return Future.value(null);
      case 'onDecryptionFailure':
        onDecryptionFailure?.call(call.arguments['event']?.toString() ?? '',
            call.arguments['reason']?.toString() ?? '');
        return Future.value(null);
      case 'onMemberAdded':
        var member = PusherMember(user["userId"], user["userInfo"]);
        channels[channelName]?.members[member.userId] = member;
        onMemberAdded?.call(channelName!, member);
        channels[channelName]?.onMemberAdded?.call(member);
        return Future.value(null);
      case 'onMemberRemoved':
        var member = PusherMember(user["userId"], user["userInfo"]);
        channels[channelName]?.members.remove(member.userId);
        onMemberRemoved?.call(channelName!, member);
        channels[channelName]?.onMemberRemoved?.call(member);
        return Future.value(null);
      case 'onAuthorizer':
        return await onAuthorizer?.call(channelName!,
            call.arguments['socketId'], call.arguments['options']);
      default:
        throw MissingPluginException('Unknown method ${call.method}');
    }
  }

  /// Decodes JSON [data], which some platforms deliver as a [Map] already.
  static dynamic _decode(dynamic data) {
    if (data is! String) return data;
    try {
      return jsonDecode(data);
    } on FormatException {
      return null;
    }
  }

  static int? _toInt(dynamic value) => value is num
      ? value.toInt()
      : value is String
          ? int.tryParse(value)
          : null;

  /// Opens the connection.
  Future<void> connect() async {
    await methodChannel.invokeMethod('connect');
  }

  /// Closes the connection. It is not reopened until [connect] is called.
  Future<void> disconnect() async {
    await methodChannel.invokeMethod('disconnect');
  }

  /// Subscribes to a channel. The callbacks only receive its own events.
  Future<PusherChannel> subscribe(
      {required String channelName,
      var onSubscriptionSucceeded,
      var onSubscriptionError,
      var onMemberAdded,
      var onMemberRemoved,
      var onEvent,
      var onSubscriptionCount}) async {
    var channel = PusherChannel(
        channelName: channelName,
        onSubscriptionSucceeded: onSubscriptionSucceeded,
        onMemberAdded: onMemberAdded,
        onMemberRemoved: onMemberRemoved,
        onSubscriptionCount: onSubscriptionCount,
        onEvent: onEvent);
    // Registered first, so events that arrive before the call returns are seen.
    final previous = channels[channelName];
    channels[channelName] = channel;
    try {
      await methodChannel
          .invokeMethod("subscribe", {"channelName": channelName});
    } catch (_) {
      if (previous != null) {
        channels[channelName] = previous;
      } else {
        channels.remove(channelName);
      }
      rethrow;
    }
    return channel;
  }

  /// Unsubscribes from a channel.
  Future<void> unsubscribe({required String channelName}) async {
    channels.remove(channelName);
    await methodChannel
        .invokeMethod("unsubscribe", {"channelName": channelName});
  }

  /// Sends a client event. The event name has to start with `client-`.
  ///
  /// Only private and presence channels support this, encrypted ones do not.
  Future<void> trigger(PusherEvent event) async {
    final name = event.channelName;
    if (name.startsWith('private-encrypted-') ||
        !(name.startsWith('private-') || name.startsWith('presence-'))) {
      throw ArgumentError(
          'Trigger event is only for private/presence channels');
    }
    final data = event.data;
    await methodChannel.invokeMethod('trigger', {
      "channelName": name,
      "eventName": event.eventName,
      // The native clients take a JSON string, pusher-js encodes by itself.
      "data": kIsWeb || data is String ? data : jsonEncode(data ?? const {}),
    });
  }

  /// The id of the current connection, or an empty string without one.
  Future<String> getSocketId() async {
    return (await methodChannel.invokeMethod('getSocketId'))?.toString() ?? '';
  }

  /// The subscribed channel with this name, if any.
  PusherChannel? getChannel(String channelName) {
    return channels[channelName];
  }
}
