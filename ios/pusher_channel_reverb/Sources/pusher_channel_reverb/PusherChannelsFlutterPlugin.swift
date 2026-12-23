import Flutter
import Foundation
import PusherSwift
import UIKit

public class PusherChannelsFlutterPlugin: NSObject, FlutterPlugin, PusherDelegate, Authorizer {
  private var pusher: Pusher?
  public var methodChannel: FlutterMethodChannel!

  public static func register(with registrar: FlutterPluginRegistrar) {
    let instance = PusherChannelsFlutterPlugin()
    instance.methodChannel = FlutterMethodChannel(
      name: "pusher_reverb", binaryMessenger: registrar.messenger())
    registrar.addMethodCallDelegate(instance, channel: instance.methodChannel)
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any] ?? [:]
    if call.method == "init" {
      initChannels(args: args, result: result)
      return
    }
    guard let pusher = pusher else {
      result(error("Call init() first"))
      return
    }
    switch call.method {
    case "connect":
      pusher.connect()
      result(nil)
    case "disconnect":
      pusher.disconnect()
      result(nil)
    case "getSocketId":
      result(pusher.connection.socketId)
    case "subscribe":
      subscribe(pusher, args: args, result: result)
    case "unsubscribe":
      unsubscribe(pusher, args: args, result: result)
    case "trigger":
      trigger(pusher, args: args, result: result)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func error(_ message: String) -> FlutterError {
    return FlutterError(code: "PusherChannelsFlutter", message: message, details: nil)
  }

  /// Platform channels may only be used on the main thread, but failed auth
  /// requests are reported on a background one.
  private func invoke(_ method: String, _ arguments: [String: Any?], result: FlutterResult? = nil) {
    if Thread.isMainThread {
      methodChannel.invokeMethod(method, arguments: arguments, result: result)
    } else {
      DispatchQueue.main.async {
        self.methodChannel.invokeMethod(method, arguments: arguments, result: result)
      }
    }
  }

  private func initChannels(args: [String: Any], result: @escaping FlutterResult) {
    guard let apiKey = args["apiKey"] as? String else {
      result(error("apiKey is required"))
      return
    }
    pusher?.disconnect()

    var authMethod: AuthMethod = .noMethod
    if let authEndpoint = args["authEndpoint"] as? String {
      if let authParams = args["authParams"] as? [String: Any],
        let headers = authParams["headers"] as? [String: String], !headers.isEmpty
      {
        authMethod = .authRequestBuilder(
          authRequestBuilder: PusherAuthRequestBuilder(baseURL: authEndpoint, headers: headers))
      } else {
        authMethod = .endpoint(authEndpoint: authEndpoint)
      }
    } else if args["authorizer"] as? Bool == true {
      authMethod = .authorizer(authorizer: self)
    }
    var host: PusherHost = .defaultHost
    if let name = args["host"] as? String {
      host = .host(name)
    } else if let cluster = args["cluster"] as? String {
      host = .cluster(cluster)
    }
    let useTLS = args["useTLS"] as? Bool ?? true
    let port = useTLS ? args["wssPort"] as? Int ?? 443 : args["wsPort"] as? Int ?? 80
    let options = PusherClientOptions(
      authMethod: authMethod,
      host: host,
      port: port,
      useTLS: useTLS,
      activityTimeout: (args["activityTimeout"] as? Double).map { $0 / 1000 }
    )
    let pusher = Pusher(key: apiKey, options: options)
    if let attempts = args["maxReconnectionAttempts"] as? Int {
      pusher.connection.reconnectAttemptsMax = attempts
    }
    if let gap = args["maxReconnectGapInSeconds"] as? Double {
      pusher.connection.maxReconnectGapInSeconds = gap
    }
    if let pongTimeout = args["pongTimeout"] as? Double {
      pusher.connection.pongResponseTimeoutInterval = pongTimeout / 1000
    }
    pusher.connection.delegate = self
    pusher.bind(eventCallback: { [weak self] event in self?.onEvent(event: event) })
    self.pusher = pusher
    result(nil)
  }

  public func fetchAuthValue(
    socketID: String, channelName: String, completionHandler: @escaping (PusherAuth?) -> Void
  ) {
    invoke(
      "onAuthorizer",
      [
        "socketId": socketID,
        "channelName": channelName,
      ]
    ) { [weak self] authData in
      // This is a FlutterError if onAuthorizer has thrown.
      guard let values = authData as? [String: Any], let auth = values["auth"] as? String else {
        // PusherSwift doesn't report a missing auth value.
        self?.invoke(
          "onSubscriptionError",
          [
            "message": (authData as? FlutterError)?.message ?? "onAuthorizer returned no auth",
            "error": "Authorization of \(channelName) failed",
          ])
        completionHandler(nil)
        return
      }
      completionHandler(
        PusherAuth(
          auth: auth,
          channelData: values["channel_data"] as? String,
          sharedSecret: values["shared_secret"] as? String
        ))
    }
  }

  public func changedConnectionState(from old: ConnectionState, to new: ConnectionState) {
    invoke(
      "onConnectionStateChange",
      [
        "previousState": old.stringValue(),
        "currentState": new.stringValue(),
      ])
  }

  public func debugLog(message _: String) {
    // print("DEBUG:", message)
  }

  public func subscribedToChannel(name _: String) {
    // Handled by global handler
  }

  public func failedToSubscribeToChannel(
    name _: String, response _: URLResponse?, data _: String?, error: NSError?
  ) {
    invoke(
      "onSubscriptionError",
      [
        "message": error?.localizedDescription ?? "Subscription failed",
        "error": error.debugDescription,
      ])
  }

  public func receivedError(error: PusherError) {
    invoke(
      "onError",
      [
        "message": error.message,
        "code": error.code ?? -1,
        "error": error.debugDescription,
      ])
  }

  public func failedToDecryptEvent(eventName: String, channelName _: String, data: String?) {
    invoke(
      "onDecryptionFailure",
      [
        "event": eventName,
        "reason": data,
      ])
  }

  func onEvent(event: PusherEvent) {
    var userId: String?
    if event.eventName == "pusher:subscription_succeeded" {
      if let name = event.channelName,
        let channel = pusher?.connection.channels.findPresence(name: name)
      {
        userId = channel.myId
      }
    }
    invoke(
      "onEvent",
      [
        "channelName": event.channelName,
        "eventName": event.eventName,
        "userId": event.userId ?? userId,
        "data": event.data,
      ])
  }

  private func subscribe(_ pusher: Pusher, args: [String: Any], result: @escaping FlutterResult) {
    guard let channelName = args["channelName"] as? String else {
      result(error("channelName is required"))
      return
    }
    if channelName.hasPrefix("presence-") {
      let onMemberAdded: (PusherPresenceChannelMember) -> Void = { [weak self] user in
        self?.invoke(
          "onMemberAdded",
          [
            "channelName": channelName,
            "user": ["userId": user.userId, "userInfo": user.userInfo],
          ])
      }
      let onMemberRemoved: (PusherPresenceChannelMember) -> Void = { [weak self] user in
        self?.invoke(
          "onMemberRemoved",
          [
            "channelName": channelName,
            "user": ["userId": user.userId, "userInfo": user.userInfo],
          ])
      }
      pusher.subscribeToPresenceChannel(
        channelName: channelName,
        onMemberAdded: onMemberAdded,
        onMemberRemoved: onMemberRemoved
      )
    } else {
      let onSubscriptionCount: (Int) -> Void = { [weak self] subscriptionCount in
        self?.invoke(
          "onEvent",
          [
            "channelName": channelName,
            "eventName": "pusher:subscription_count",
            "userId": nil,
            "data": [
              "subscription_count": subscriptionCount
            ],
          ])
      }
      pusher.subscribe(
        channelName: channelName,
        onSubscriptionCountChanged: onSubscriptionCount)
    }
    result(nil)
  }

  private func unsubscribe(_ pusher: Pusher, args: [String: Any], result: @escaping FlutterResult) {
    guard let channelName = args["channelName"] as? String else {
      result(error("channelName is required"))
      return
    }
    pusher.unsubscribe(channelName)
    result(nil)
  }

  private func trigger(_ pusher: Pusher, args: [String: Any], result: @escaping FlutterResult) {
    guard let channelName = args["channelName"] as? String else {
      result(error("channelName is required"))
      return
    }
    guard let eventName = args["eventName"] as? String, let data = args["data"] as? String else {
      result(error("eventName and data are required"))
      return
    }
    guard let channel = pusher.connection.channels.find(name: channelName) else {
      result(error("Not subscribed to \(channelName)"))
      return
    }
    channel.trigger(eventName: eventName, data: data)
    result(nil)
  }

  public func detachFromEngine(for registrar: FlutterPluginRegistrar) {
    // Don't leave an authenticated socket open without anyone listening.
    pusher?.disconnect()
    pusher = nil
  }
}

class PusherAuthRequestBuilder: NSObject, AuthRequestBuilderProtocol {
  let baseURL: String
  let headers: [String: String]
  init(baseURL: String, headers: [String: String]) {
    self.baseURL = baseURL
    self.headers = headers
  }

  func requestFor(socketID: String, channelName: String) -> URLRequest? {
    guard let url = URL(string: baseURL) else {
      return nil
    }

    var request = URLRequest(url: url)
    request.httpMethod = "POST"
    request.httpBody = "socket_id=\(encode(socketID))&channel_name=\(encode(channelName))".data(
      using: .utf8)

    for (key, value) in headers {
      request.setValue(value, forHTTPHeaderField: key)
    }

    return request
  }

  /// Escapes a form value, so that it can't add or override parameters.
  private func encode(_ value: String) -> String {
    let allowed = CharacterSet(
      charactersIn:
        "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
    return value.addingPercentEncoding(withAllowedCharacters: allowed) ?? ""
  }
}
