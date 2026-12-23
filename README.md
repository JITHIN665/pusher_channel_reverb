# pusher_channel_reverb

Flutter client for [Laravel Reverb](https://reverb.laravel.com),
[Pusher Channels](https://pusher.com/channels/) and other servers that speak
the Pusher protocol. Based on
[pusher_channels_flutter](https://github.com/pusher/pusher-channels-flutter).

### Deployment targets

- iOS 13.0 and above (CocoaPods and Swift Package Manager)
- Android 5.0 (API 21) and above, or the minimum of your Flutter version
- Web: Chrome, Edge, Firefox and Safari

## Installation

```yaml
dependencies:
  pusher_channel_reverb: ^1.1.0
```

```dart
import 'package:pusher_channel_reverb/pusher_channel_reverb_flutter.dart';
```

### iOS

Xcode 27 can't build for versions older than iOS 15. With it, set the deployment
target of your app and pods to 15.0, as in the `Podfile` of the example.

### Web

Add pusher-js to `web/index.html`, before `flutter_bootstrap.js`. The
`integrity` attribute makes the browser refuse a file that was tampered with,
so keep it, and pin an exact version:

```html
<script
  src="https://js.pusher.com/8.6.0/pusher.min.js"
  integrity="sha384-yz6oLe92Sren05O3WPhu8DK05E9PEkh7kTQJ819acmwKwcCMwJXGu9Kta5wYhfaJ"
  crossorigin="anonymous"></script>
```

## Laravel Reverb

```dart
final pusher = PusherChannelsFlutter.getInstance();
await pusher.init(
  apiKey: 'your-reverb-app-key', // REVERB_APP_KEY, never REVERB_APP_SECRET
  host: 'ws.example.com',        // REVERB_HOST
  wssPort: 443,                  // REVERB_PORT
  authEndpoint: 'https://example.com/broadcasting/auth',
  authParams: {
    'headers': {
      'Authorization': 'Bearer $token',
      'Accept': 'application/json',
    },
  },
  onEvent: (event) => print(event),
);
await pusher.subscribe(channelName: 'private-orders.1');
await pusher.connect();
```

For a local server without TLS pass `useTLS: false` and `wsPort: 8080`.

## Security

- **Never ship your app secret.** An app can be unpacked, and whoever has the
  secret can sign in to every channel and publish events. Only the app key
  belongs in the app; sign private and presence channels on your server with
  `authEndpoint` or `onAuthorizer`.
- **Keep TLS on.** It is the default. With `useTLS: false` or an `http://`
  auth endpoint, events and access tokens can be read by others on the network.
- **Treat client events as untrusted.** Any member of a channel can send them.
  To identify the sender use `event.userId`, which the server sets, and never
  a value inside of `event.data`.
- **Turn off `logToConsole` in production**, as pusher-js logs events and auth
  data.

## Initialization

The PusherChannelFlutter class is a singleton, that
can be instantiated with `getInstance()`. Then you need to initialize the client with a number of configuration options, here is a quick example with a number of callbacks options:

```dart
PusherChannelsFlutter pusher = PusherChannelsFlutter.getInstance();
try {
  await pusher.init(
    apiKey: API_KEY,
    cluster: API_CLUSTER,
    onConnectionStateChange: onConnectionStateChange,
    onError: onError,
    onSubscriptionSucceeded: onSubscriptionSucceeded,
    onEvent: onEvent,
    onSubscriptionError: onSubscriptionError,
    onDecryptionFailure: onDecryptionFailure,
    onMemberAdded: onMemberAdded,
    onMemberRemoved: onMemberRemoved,
    // authEndpoint: "<Your Authendpoint>",
    // onAuthorizer: onAuthorizer
  );
  await pusher.subscribe(channelName: 'presence-chatbox');
  await pusher.connect();
} catch (e) {
  print("ERROR: $e");
}
```

After calling `init(...)` you can connect to the Pusher servers.
You can subscribe to channels before calling `connect()`

## Configuration

There are a number of configuration parameters which can be set for the Pusher client. The following table
describes for which platform the parameter is available:

| parameter                | Android | iOS | Web |
| ------------------------ | ------- | --- | --- |
| activityTimeout          | ✅ | ✅ | ✅ |
| apiKey                   | ✅ | ✅ | ✅ |
| authEndpoint             | ✅ | ✅ | ✅ |
| authParams: headers      | ✅ | ✅ | ✅ |
| authParams: params       | ⬜️ | ⬜️ | ✅ |
| authTransport            | ⬜️ | ⬜️ | ✅ |
| cluster                  | ✅ | ✅ | ✅ |
| disabledTransports       | ⬜️ | ⬜️ | ✅ |
| enabledTransports        | ⬜️ | ⬜️ | ✅ |
| enableStats              | ⬜️ | ⬜️ | ✅ |
| host                     | ✅ | ✅ | ✅ |
| ignoreNullOrigin         | ⬜️ | ⬜️ | ✅ |
| logToConsole             | ⬜️ | ⬜️ | ✅ |
| maxReconnectGapInSeconds | ✅ | ✅ | ⬜️ |
| maxReconnectionAttempts  | ✅ | ✅ | ⬜️ |
| onAuthorizer             | ✅ | ✅ | ✅ |
| pongTimeout              | ✅ | ✅ | ✅ |
| proxy                    | ✅ | ⬜️ | ⬜️ |
| useTLS                   | ✅ | ✅ | ✅ |
| wsPort, wssPort          | ✅ | ✅ | ✅ |

#### `activityTimeout (int)`

After this time (in milliseconds) without any messages received from the server, a ping message will be sent to check if the connection is still working; the default value is supplied by the server, low values will result in unnecessary traffic.

#### `apiKey (String)`

For Reverb this is your `REVERB_APP_KEY`. For Pusher Channels you can get your `API_KEY` and `API_CLUSTER` from the [Pusher Channels dashboard](https://dashboard.pusher.com/).

#### `authParams (Map)`

Allows passing additional data to authorizers. Supports headers, and on web also params. On Android and iOS the headers must not contain `Content-Type`. For example, following will pass `foo=bar` via the query string and `baz: boo` via headers:

```dart
final pusher = PusherChannelsFlutter.getInstance();
await pusher.init(
  apiKey: API_KEY,
  cluster: API_CLUSTER,
  authParams: {
    'params': { 'foo': 'bar' },
    'headers': { 'baz': 'boo' }
  }
);
```


CSRF

If you require a CSRF header for incoming requests to the private channel authentication endpoint on your server, you should add a CSRF token to the `auth` hash under `headers`. This is applicable to frameworks which apply CSRF protection by default.

```dart
await pusher.init(
  apiKey: API_KEY,
  cluster: API_CLUSTER,
  authParams: {
    'params': { 'foo': 'bar' },
    'headers': { 'X-CSRF-Token': 'SOME_CSRF_TOKEN' }
  }
);
```

#### `useTLS (bool)`

Whether to use a TLS encrypted connection. The default is `true`; only turn it off for local development. On web a page served over https always uses TLS.

#### `host (String)`, `wsPort (int)`, `wssPort (int)`

The server to connect to, for Laravel Reverb and other self-hosted servers. `wssPort` is used with TLS (default `443`) and `wsPort` without (default `80`). When `host` is set, `cluster` is ignored.

## Event Callback parameters

The following functions are callbacks that can be passed to the `init()` method. All are optional.

#### `onEvent`

```dart
void onEvent(PusherEvent event) {
  print("onEvent: $event");
}
```

Called when a event is received by the client.
The global event handler will trigger on events from any channel.

#### `onSubscriptionSucceeded`

```dart
void onSubscriptionSucceeded(String channelName, dynamic data) {
  print("onSubscriptionSucceeded: $channelName data: $data");
}
```

use this if you want to be informed of when a channel has successfully been subscribed to, which is useful if you want to perform actions that are only relevant after a subscription has succeeded. For example querying the members for presence channel.

#### `onSubscriptionError`

```dart
void onSubscriptionError(String message, dynamic e) {
  print("onSubscriptionError: $message Exception: $e");
}
```

use this if you want to be informed of a failed subscription attempt, which you could use, for example, to then attempt another subscription or make a call to a service you use to track errors.

#### `onDecryptionFailure`

```dart
void onDecryptionFailure(String event, String reason) {
  print("onDecryptionFailure: $event reason: $reason");
}
```

only used with private encrypted channels - use this if you want to be notified if any messages fail to decrypt.

#### `onMemberAdded`

```dart
void onMemberAdded(String channelName, PusherMember member) {
  print("onMemberAdded: $channelName member: $member");
}
```

Called when a member is added to the presence channel.

#### `onMemberRemoved`

```dart
void onMemberRemoved(String channelName, PusherMember member) {
  print("onMemberRemoved: $channelName member: $member");
}
```

Called when a member is removed to the presence channel.

#### `onAuthorizer`

When passing the `onAuthorizer()` callback to the `init()` method, this callback is called to request auth information. Get it from your server, as only that may know the app secret. On Android it has to complete within 30 seconds.

```dart
dynamic onAuthorizer(String channelName, String socketId, dynamic options) async {
  final response = await http.post(
    Uri.parse("https://example.com/broadcasting/auth"),
    headers: {"Authorization": "Bearer $token", "Accept": "application/json"},
    body: {"socket_id": socketId, "channel_name": channelName},
  );
  if (response.statusCode != 200) throw Exception("Not authorized");
  // {"auth": "...", "channel_data": "...", "shared_secret": "..."}
  return jsonDecode(response.body);
}
```

#### `onConnectionStateChange`

```dart
void onConnectionStateChange(dynamic currentState, dynamic previousState) {
  print("Connection: $currentState");
}
```

use this if you want to use connection state changes to perform different actions / UI updates
The different states that the connection can be in are:

- `CONNECTING` - the connection is about to attempt to be made
- `CONNECTED` - the connection has been successfully made
- `DISCONNECTING` - the connection has been instructed to disconnect and it is just about to do so
- `DISCONNECTED` - the connection has disconnected and no attempt will be made to reconnect automatically
- `RECONNECTING` - an attempt is going to be made to try and re-establish the connection

#### `onError`

```dart
void onError(String message, int? code, dynamic e) {
  print("onError: $message code: $code exception: $e");
}
```


## Connection handling

### Connecting

To connect to the Pusher network, just call the `connect()` method.

```dart
await pusher.connect();
```

### Disconnecting

To disconnect to the Pusher network, just call the `disconnect()` method.

```dart
await pusher.disconnect();
```

### Reconnection

There are three main ways in which a disconnection can occur:

- The client explicitly calls disconnect and a close frame is sent over the websocket connection
- The client experiences some form of network degradation which leads to a heartbeat (ping/pong) message being missed and thus the client disconnects
- The Pusher server closes the websocket connection; typically this will only occur during a restart of the Pusher socket servers and an almost immediate reconnection should occur

In the case of the first type of disconnection the library will (as you'd hope) not attempt a reconnection.

## Subscribing

### Public channels

The default method for subscribing to a channel involves invoking the `subscribe` method of your client object:

```dart
final myChannel = await pusher.subscribe(channelName: "my-channel");
```

### Private channels

Private channels are created in exactly the same way as public channels, except that they reside in the 'private-' namespace. This means prefixing the channel name:

```dart
final myPrivateChannel = await pusher.subscribe(channelName: "private-my-channel")
```

Subscribing to private channels involves the client being authenticated. See the [Configuration](#configuration) section for the authenticated channel example for more information.


#### Limitations

- Client events are not supported on encrypted channels
- On web, events of encrypted channels are delivered without being decrypted

```dart
final privateEncryptedChannel = await pusher.subscribe(channelName: "private-encrypted-my-channel")
```

Pass `onDecryptionFailure` to `init()` to be notified of events that can't be decrypted.

### Presence channels

Presence channels are channels whose names are prefixed by `presence-`.

The resulting channel object has a member: `members` that contains the active members of the channel.

```dart
final myPresenceChannel = await pusher.subscribe(channelName: "presence-my-channel")
```

You can also provide functions that will be called when members are either added to or removed from the channel. These are available as parameters to `init()` globally, or to `subscribe()` per channel.

```dart
void onMemberAdded(String channelName, PusherMember member) {
  print("onMemberAdded: $channelName user: $member");
}
```

```dart
void onMemberRemoved(String channelName, PusherMember member) {
  print("onMemberRemoved: $channelName user: $member");
}
```

**Note**: The `members` property of `PusherChannel` objects will only be set once subscription to the channel has succeeded.

The easiest way to find out when a channel has been successfully subscribed to is to bind to the callback named `onSubscriptionSucceeded` on the channel you're interested in. It would look something like this:

```dart
final pusher = PusherChannelsFlutter.getInstance();
await pusher.init(
  apiKey: API_KEY,
  cluster: API_CLUSTER,
  authEndpoint: "https://your-server.com/auth"
);
final myChannel = await pusher.subscribe(
  channelName:'presence-my-channel',
  onSubscriptionSucceeded: (data) {
    final channel = pusher.getChannel('presence-my-channel');
    print("I can now access me: ${channel?.me}");
    print("And here are the channel members: ${channel?.members}");
  },
  onMemberAdded: (member) {
    print("Member added: $member");
  },
  onMemberRemoved: (member) {
    print("Member removed: $member");
  },
  onEvent: (event) {
    print("Event received: $event");
  },
);
```

Note that both private and presence channels require the user to be authenticated in order to subscribe to the channel. Your server does this, through the `authEndpoint` or `onAuthorizer` you pass to `init()`. Never put the app secret in your app to do it there, see [Security](#security).

### Unsubscribing

To unsubscribe from a channel, call the `unsubscribe()` method:

```dart
await pusher.unsubscribe(channelName: "my-channel");
```

## Binding to events

Events can be bound to at 2 levels; globally and per channel. There is an example of this below.

### Per-channel events

These are bound to a specific channel, and mean that you can reuse event names in different parts of your client application.

```dart
final pusher = PusherChannelsFlutter.getInstance();
await pusher.init(
  apiKey: API_KEY,
  cluster: API_CLUSTER
);
final myChannel = await pusher.subscribe(
  channelName: "my-channel",
  onEvent: (event) {
    print("Got channel event: $event");
  }
);
await pusher.connect();
```

### Global events

You can attach behavior to these events regardless of the channel the event is broadcast to.

```dart
final pusher = PusherChannelsFlutter.getInstance();
await pusher.init(
  apiKey: API_KEY,
  cluster: API_CLUSTER,
  onEvent: (event) {
    print("Got event: $event");
  }
);
final myChannel = await pusher.subscribe(
  channelName: "my-channel"
);
```

### PusherEvent

The callbacks you bind receive a `PusherEvent`:

```dart
class PusherEvent {
  String channelName; // Name of the channel.
  String eventName; // Name of the event.
  dynamic data; // JSON string on Android and iOS, already decoded on web. See [parsing event data](#parsing-event-data).
  String? userId; // UserId of the sending event, only for client events on presence channels.
}
```

#### Parsing event data

The `data` property of [`PusherEvent`](#pusherevent) contains the string representation of the data that you passed when you triggered the event. If you passed an object then that object will have been serialized to JSON. You can parse that JSON as appropriate.

### Receiving errors

Errors received from Pusher Channels can be accessed via the `onError` callback.

```dart
void onError(String message, int? code, dynamic e) {
  print("onError: $message code: $code exception: $e");
}
```


## Triggering client events

Client events have to be enabled on the server and are only available on
private and presence channels. Their name has to start with `client-`:

```dart
await myPrivateChannel.trigger(PusherEvent(
  channelName: "private-my-channel",
  eventName: "client-typing",
  data: {"typing": true},
));
```

## Get a channel by name

To get the `PusherChannel` instance from the `Pusher` instance you can use the `getChannel(<channelName>)` method:

```dart
final channel = pusher.getChannel("presence-channel");
```

## Socket information

To get information from the current socket call the `getSocketId()` method:

```dart
final socketId = await pusher.getSocketId();
```


## License

PusherChannelsFlutter is released under the MIT license. See [LICENSE](https://github.com/JITHIN665/pusher_channel_reverb/blob/main/LICENSE) for details.
