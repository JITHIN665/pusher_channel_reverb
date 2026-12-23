import 'package:flutter/material.dart';
import 'package:pusher_channel_reverb/pusher_channel_reverb_flutter.dart';

// Configure with, for example:
// flutter run --dart-define=REVERB_APP_KEY=key --dart-define=REVERB_HOST=ws.example.com
const appKey = String.fromEnvironment('REVERB_APP_KEY');
const host = String.fromEnvironment('REVERB_HOST', defaultValue: 'localhost');
const port = int.fromEnvironment('REVERB_PORT', defaultValue: 443);
const useTLS = bool.fromEnvironment('REVERB_TLS', defaultValue: true);
const authEndpoint = String.fromEnvironment('REVERB_AUTH_ENDPOINT');

void main() => runApp(const MaterialApp(home: ExamplePage()));

class ExamplePage extends StatefulWidget {
  const ExamplePage({super.key});

  @override
  State<ExamplePage> createState() => _ExamplePageState();
}

class _ExamplePageState extends State<ExamplePage> {
  final _pusher = PusherChannelsFlutter.getInstance();
  final _channelName = TextEditingController(text: 'my-channel');
  final _log = <String>[];
  String _state = 'DISCONNECTED';

  void _add(String line) => setState(() => _log.insert(0, line));

  Future<void> _connect() async {
    try {
      await _pusher.init(
        apiKey: appKey,
        host: host,
        wsPort: port,
        wssPort: port,
        useTLS: useTLS,
        authEndpoint: authEndpoint.isEmpty ? null : authEndpoint,
        onConnectionStateChange: (current, _) =>
            setState(() => _state = current),
        onError: (message, code, _) => _add('Error: $message ($code)'),
        onSubscriptionSucceeded: (channel, _) => _add('Subscribed to $channel'),
        onSubscriptionError: (message, _) =>
            _add('Subscription error: $message'),
        onMemberAdded: (channel, member) => _add('Joined $channel: $member'),
        onMemberRemoved: (channel, member) => _add('Left $channel: $member'),
        onEvent: (event) => _add('$event'),
      );
      await _pusher.connect();
    } catch (e) {
      _add('$e');
    }
  }

  Future<void> _subscribe() async {
    try {
      await _pusher.subscribe(channelName: _channelName.text.trim());
    } catch (e) {
      _add('$e');
    }
  }

  @override
  void dispose() {
    _pusher.disconnect();
    _channelName.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final connected = _state == 'CONNECTED';
    return Scaffold(
      appBar: AppBar(title: Text('Reverb: $_state')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FilledButton(
              onPressed: connected ? _pusher.disconnect : _connect,
              child: Text(connected ? 'Disconnect' : 'Connect'),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _channelName,
              decoration: const InputDecoration(labelText: 'Channel'),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: connected ? _subscribe : null,
              child: const Text('Subscribe'),
            ),
            const Divider(),
            Expanded(
              child: ListView(children: [for (final l in _log) Text(l)]),
            ),
          ],
        ),
      ),
    );
  }
}
