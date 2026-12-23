import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pusher_channel_reverb/pusher_channel_reverb_flutter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('pusher_reverb');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late PusherChannelsFlutter pusher;
  late List<MethodCall> calls;

  /// Sends a call from the platform side to the plugin.
  Future<dynamic> fromPlatform(String method, Map<String, dynamic> args) async {
    const codec = StandardMethodCodec();
    final reply = await messenger.handlePlatformMessage(
        channel.name, codec.encodeMethodCall(MethodCall(method, args)), null);
    return codec.decodeEnvelope(reply!);
  }

  setUp(() {
    pusher = PusherChannelsFlutter();
    calls = [];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return null;
    });
  });

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  group('init', () {
    test('leaves the host to the platform when only a cluster is set',
        () async {
      await pusher.init(apiKey: 'key', cluster: 'eu');
      final args = calls.single.arguments as Map;
      expect(args['cluster'], 'eu');
      expect(args['host'], isNull);
      expect(args['wssPort'], isNull);
    });

    test('allows an Accept header but no Content-Type', () async {
      await pusher.init(apiKey: 'key', authParams: {
        'headers': {'Accept': 'application/json'}
      });
      await expectLater(
          pusher.init(apiKey: 'key', authParams: {
            'headers': {'CONTENT-TYPE': 'text/plain'}
          }),
          throwsAssertionError);
    });
  });

  group('platform calls', () {
    test('onError accepts any kind of code', () async {
      final codes = <int?>[];
      await pusher.init(
          apiKey: 'key', onError: (_, code, __) => codes.add(code));
      for (final code in [4001, '4001', '', null]) {
        await fromPlatform('onError', {'message': 'm', 'code': code});
      }
      expect(codes, [4001, 4001, null, null]);
    });

    test('onDecryptionFailure tolerates missing values', () async {
      String? event;
      await pusher.init(
          apiKey: 'key', onDecryptionFailure: (e, _) => event = e);
      await fromPlatform('onDecryptionFailure', {'event': 'e', 'reason': null});
      expect(event, 'e');
    });

    test('onAuthorizer returns its result', () async {
      await pusher.init(
          apiKey: 'key',
          onAuthorizer: (name, id, _) async => {'auth': '$name:$id'});
      expect(
          await fromPlatform(
              'onAuthorizer', {'channelName': 'private-a', 'socketId': '1.2'}),
          {'auth': 'private-a:1.2'});
    });

    test('presence members are tracked', () async {
      await pusher.init(apiKey: 'key');
      final room = await pusher.subscribe(channelName: 'presence-a');
      await fromPlatform('onEvent', {
        'channelName': 'presence-a',
        'eventName': 'pusher:subscription_succeeded',
        'userId': 'me',
        'data': '{"presence":{"hash":{"me":{"name":"Me"}}}}',
      });
      expect(room.me?.userInfo, {'name': 'Me'});
      final other = {
        'channelName': 'presence-a',
        'user': {'userId': 'other', 'userInfo': null},
      };
      await fromPlatform('onMemberAdded', other);
      expect(room.members.keys, ['me', 'other']);
      await fromPlatform('onMemberRemoved', other);
      expect(room.members.keys, ['me']);
    });

    test('unexpected subscription data does not lose the event', () async {
      final events = <PusherEvent>[];
      await pusher.init(apiKey: 'key', onEvent: events.add);
      for (final data in [
        null,
        '',
        'no json',
        '[]',
        '{"presence":{"hash":[]}}'
      ]) {
        for (final name in ['subscription_succeeded', 'subscription_count']) {
          await fromPlatform('onEvent',
              {'channelName': 'a', 'eventName': 'pusher:$name', 'data': data});
        }
      }
      expect(events, hasLength(10));
    });
  });

  group('subscribe', () {
    test('events that arrive before it completes are delivered', () async {
      final events = <PusherEvent>[];
      await pusher.init(apiKey: 'key');
      messenger.setMockMethodCallHandler(channel, (_) async {
        await fromPlatform(
            'onEvent', {'channelName': 'a', 'eventName': 'e', 'data': '{}'});
        return null;
      });
      await pusher.subscribe(channelName: 'a', onEvent: (e) => events.add(e));
      expect(events, hasLength(1));
    });

    test('a failure does not leave a channel behind', () async {
      messenger.setMockMethodCallHandler(
          channel, (_) async => throw PlatformException(code: 'x'));
      await expectLater(pusher.subscribe(channelName: 'a'),
          throwsA(isA<PlatformException>()));
      expect(pusher.getChannel('a'), isNull);
    });
  });

  group('trigger', () {
    PusherEvent event(String channelName, [Object? data]) => PusherEvent(
        channelName: channelName, eventName: 'client-e', data: data);

    test('encodes data as JSON', () async {
      await pusher.trigger(event('private-a', {'a': 1}));
      await pusher.trigger(event('private-a', '{"b":2}'));
      await pusher.trigger(event('private-a'));
      expect(
          calls.map((c) => c.arguments['data']), ['{"a":1}', '{"b":2}', '{}']);
    });

    test('rejects channels without client events', () async {
      for (final name in ['public', 'private-encrypted-a']) {
        await expectLater(pusher.trigger(event(name)), throwsArgumentError);
      }
      expect(calls, isEmpty);
    });
  });

  test('getSocketId is empty without a connection', () async {
    expect(await pusher.getSocketId(), '');
  });
}
