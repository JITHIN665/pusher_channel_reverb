# pusher_channel_reverb example

Connects to a Laravel Reverb server and shows the events of a channel.

```sh
flutter run \
  --dart-define=REVERB_APP_KEY=your-app-key \
  --dart-define=REVERB_HOST=ws.example.com \
  --dart-define=REVERB_AUTH_ENDPOINT=https://example.com/broadcasting/auth
```

`integration_test` tests the native clients against a server that runs on the
device. Run it with a device, emulator or simulator connected:

```sh
flutter test integration_test
```
