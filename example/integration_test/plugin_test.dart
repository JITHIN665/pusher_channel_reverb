import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:pusher_channel_reverb/pusher_channel_reverb_flutter.dart';

import 'fake_server.dart';

/// Runs the native clients against a server on the device itself:
/// `flutter test integration_test` with a device or simulator connected.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  final pusher = PusherChannelsFlutter.getInstance();
  late FakeServer server;
  final events = <PusherEvent>[];
  final members = <PusherMember>[];
  final subscriptionErrors = <String>[];

  Future<void> eventually(bool Function() condition, String what) async {
    for (var i = 0; i < 100; i++) {
      if (condition()) return;
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    fail('Timed out waiting for $what');
  }

  Future<void> connect(
      {bool useAuthEndpoint = false,
      Future<dynamic> Function(String, String, dynamic)? onAuthorizer}) async {
    await pusher.init(
      apiKey: 'app-key',
      host: '127.0.0.1',
      wsPort: server.port,
      useTLS: false,
      activityTimeout: 30000,
      pongTimeout: 5000,
      authEndpoint:
          useAuthEndpoint ? 'http://127.0.0.1:${server.port}/auth' : null,
      authParams: useAuthEndpoint
          ? {
              'headers': {
                'Authorization': 'Bearer token',
                'Accept': 'application/json',
              }
            }
          : null,
      onAuthorizer: onAuthorizer,
      onEvent: events.add,
      onMemberAdded: (_, member) => members.add(member),
      onSubscriptionError: (message, _) => subscriptionErrors.add(message),
    );
    await pusher.connect();
    await eventually(() => pusher.connectionState == 'CONNECTED', 'connection');
  }

  bool received(String channel) =>
      events.any((e) => e.channelName == channel && e.eventName == 'greeting');

  setUp(() async {
    server = await FakeServer.start();
    events.clear();
    members.clear();
    subscriptionErrors.clear();
  });

  tearDown(() async {
    await pusher.disconnect();
    await eventually(
        () => pusher.connectionState == 'DISCONNECTED', 'disconnect');
    pusher.channels.clear();
    await server.stop();
  });

  testWidgets('receives events of a public channel', (_) async {
    await connect();
    expect(await pusher.getSocketId(), FakeServer.socketId);
    await pusher.subscribe(channelName: 'news');
    await eventually(() => received('news'), 'event');
  });

  testWidgets('uses the auth endpoint and keeps parameters intact', (_) async {
    await connect(useAuthEndpoint: true);
    const channel = 'private-a&socket_id=evil';
    await pusher.subscribe(channelName: channel);
    await eventually(() => server.authRequests.isNotEmpty, 'auth request');
    expect(server.authRequests.single,
        {'socket_id': FakeServer.socketId, 'channel_name': channel});
    expect(server.authHeaders!.value('authorization'), 'Bearer token');
    await eventually(() => received(channel), 'event');
  });

  testWidgets('reports a refused auth request', (_) async {
    await connect(useAuthEndpoint: true);
    await pusher.subscribe(channelName: 'private-forbidden');
    await eventually(() => subscriptionErrors.isNotEmpty, 'error');
  });

  testWidgets('presence channel, onAuthorizer and trigger', (_) async {
    await connect(
        onAuthorizer: (_, __, ___) async => {
              'auth': 'key:signature',
              'channel_data': '{"user_id":"me","user_info":{"name":"Me"}}',
            });
    final channel = await pusher.subscribe(channelName: 'presence-room');
    await eventually(() => received('presence-room'), 'event');
    expect(channel.me?.userId, 'me');
    expect(channel.members.keys, containsAll(['me', 'other']));
    expect(members.single.userId, 'other');
    expect(events.singleWhere((e) => e.eventName == 'client-spoof').userId,
        'other');

    await channel.trigger(PusherEvent(
        channelName: 'presence-room',
        eventName: 'client-typing',
        data: {'typing': true}));
    await eventually(
        () => server.messages.any((m) => m['event'] == 'client-typing'),
        'client event');
  });

  testWidgets('a throwing onAuthorizer is reported', (_) async {
    await connect(onAuthorizer: (_, __, ___) async => throw StateError('no'));
    await pusher.subscribe(channelName: 'private-room');
    await eventually(() => subscriptionErrors.isNotEmpty, 'error');
  });

  testWidgets('invalid calls fail without crashing', (_) async {
    await connect();
    await expectLater(
        pusher.trigger(PusherEvent(
            channelName: 'private-unknown', eventName: 'client-a', data: {})),
        throwsA(isA<Exception>()));
  });
}
