## 1.1.0

**Security**

* Web: `PusherEvent.userId` of client events was read from the event's data, which let a sender pretend to be another member. It now is the id set by the server.
* iOS: channel names are now escaped in requests to the `authEndpoint`, so they can't add or override parameters.
* Web: `host`, `wsPort`, `wssPort` and `useTLS` were ignored, which sent connections meant for your own server to Pusher.
* Android: use exact versions of the native dependencies instead of the latest ones at build time.
* Android and iOS: close the connection when the Flutter engine is destroyed.
* README: removed the advice to put the app secret in the app, and added a security section.

**Fixed**

* iOS and web: the plugin did not work at all, as the native and Dart code used different channel names (and pod names on iOS).
* Android: builds with Android Gradle Plugin 8 and newer.
* Web: builds with current Dart versions, and supports WebAssembly.
* `cluster` was ignored on Android and iOS unless `host` was set as well.
* `onError` on Android and `onDecryptionFailure` on iOS were never called because of a type error.
* iOS: a failing `onAuthorizer` is now reported to `onSubscriptionError`.
* An `Accept: application/json` header is no longer rejected in debug builds.
* iOS: the future returned by `trigger` never completed.
* Web: failed channel authorization is now reported to `onSubscriptionError`.
* Android: events and `onAuthorizer` work without a visible activity, and `onAuthorizer` times out after 30 seconds instead of blocking the connection forever.
* Calls before `init`, invalid client events and failing `onAuthorizer` callbacks no longer crash the app.

**Changed**

* Requires Flutter 3.24 and Dart 3.5. Android requires API level 21 and Java 17.
* iOS: support for Swift Package Manager.
* Web: replaced the discontinued `js` package and its bindings in `lib/pusher-js` with `dart:js_interop`.
* `trigger` encodes data that isn't a string as JSON.
* Added an example app and tests.

## 1.0.2

* Updated analysis options to use prefer_const for better performance and linting.


## 1.0.1

* Initial release
