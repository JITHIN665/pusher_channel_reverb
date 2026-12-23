package com.pusher.channels_flutter

import com.google.gson.Gson
import com.pusher.client.AuthorizationFailureException
import com.pusher.client.ChannelAuthorizer
import com.pusher.client.Pusher
import com.pusher.client.PusherOptions
import com.pusher.client.channel.*
import com.pusher.client.connection.ConnectionEventListener
import com.pusher.client.connection.ConnectionState
import com.pusher.client.connection.ConnectionStateChange
import com.pusher.client.util.HttpChannelAuthorizer
import io.flutter.Log
import android.os.Handler
import android.os.Looper
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.MethodChannel.MethodCallHandler
import io.flutter.plugin.common.MethodChannel.Result
import java.net.InetSocketAddress
import java.net.Proxy
import java.util.concurrent.CompletableFuture
import java.util.concurrent.TimeUnit

class PusherChannelsFlutterPlugin : FlutterPlugin, MethodCallHandler,
    ConnectionEventListener, ChannelEventListener, SubscriptionEventListener,
    PrivateChannelEventListener, PrivateEncryptedChannelEventListener, PresenceChannelEventListener,
    ChannelAuthorizer {
    private val mainHandler = Handler(Looper.getMainLooper())
    private lateinit var methodChannel: MethodChannel
    private var pusher: Pusher? = null

    private companion object {
        const val TAG = "PusherChannelsFlutter"
        const val AUTHORIZER_TIMEOUT_SECONDS = 30L
    }

    override fun onAttachedToEngine(flutterPluginBinding: FlutterPlugin.FlutterPluginBinding) {
        methodChannel = MethodChannel(
            flutterPluginBinding.binaryMessenger, "pusher_reverb"
        )
        methodChannel.setMethodCallHandler(this)
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        methodChannel.setMethodCallHandler(null)
        // Don't leave an authenticated socket open without anyone listening.
        pusher?.disconnect()
        pusher = null
    }

    override fun onMethodCall(call: MethodCall, result: Result) {
        // Flutter only handles RuntimeExceptions, any other would crash the app.
        try {
            when (call.method) {
                "init" -> init(call, result)
                "connect" -> connect(result)
                "disconnect" -> disconnect(result)
                "subscribe" -> subscribe(call.required("channelName"), result)
                "unsubscribe" -> unsubscribe(call.required("channelName"), result)
                "trigger" -> trigger(
                    call.required("channelName"),
                    call.required("eventName"),
                    call.required("data"),
                    result
                )

                "getSocketId" -> getSocketId(result)
                else -> result.notImplemented()
            }
        } catch (e: Exception) {
            result.error(TAG, e.message, null)
        }
    }

    private fun MethodCall.required(name: String): String =
        requireNotNull(argument<String>(name)) { "$name is required" }

    private fun requirePusher(): Pusher =
        checkNotNull(pusher) { "Call init() first" }

    private fun callback(method: String, args: Any) {
        mainHandler.post { methodChannel.invokeMethod(method, args) }
    }

    private fun init(call: MethodCall, result: Result) {
        pusher?.disconnect()
        val options = PusherOptions()
        // The cluster also sets the host and ports, so it has to come first.
        call.argument<String>("cluster")?.let { options.setCluster(it) }
        call.argument<String>("host")?.let { options.setHost(it) }
        call.argument<Int>("wsPort")?.let { options.setWsPort(it) }
        call.argument<Int>("wssPort")?.let { options.setWssPort(it) }
        call.argument<Boolean>("useTLS")?.let { options.isUseTLS = it }
        // Dart ints arrive as Int or Long, depending on their size.
        call.argument<Number>("activityTimeout")?.let { options.activityTimeout = it.toLong() }
        call.argument<Number>("pongTimeout")?.let { options.pongTimeout = it.toLong() }
        call.argument<Int>("maxReconnectionAttempts")?.let { options.maxReconnectionAttempts = it }
        call.argument<Int>("maxReconnectGapInSeconds")?.let { options.maxReconnectGapInSeconds = it }
        call.argument<String>("authEndpoint")?.let { endpoint ->
            val authorizer = HttpChannelAuthorizer(endpoint)
            val headers = call.argument<Map<String, Map<String, String>>>("authParams")?.get("headers")
            if (!headers.isNullOrEmpty()) authorizer.setHeaders(headers)
            options.channelAuthorizer = authorizer
        }
        if (call.argument<Boolean>("authorizer") == true) options.channelAuthorizer = this
        call.argument<String>("proxy")?.let {
            val port = it.substringAfterLast(':', "").toIntOrNull()
            requireNotNull(port) { "proxy has to be in the form host:port" }
            options.proxy =
                Proxy(Proxy.Type.HTTP, InetSocketAddress(it.substringBeforeLast(':'), port))
        }
        pusher = Pusher(call.required("apiKey"), options)
        result.success(null)
    }

    private fun connect(result: Result) {
        requirePusher().connect(this, ConnectionState.ALL)
        result.success(null)
    }

    private fun disconnect(result: Result) {
        requirePusher().disconnect()
        result.success(null)
    }

    private fun subscribe(channelName: String, result: Result) {
        val channel = when {
            channelName.startsWith("private-encrypted-") -> requirePusher().subscribePrivateEncrypted(
                channelName, this
            )

            channelName.startsWith("private-") -> requirePusher().subscribePrivate(channelName, this)
            channelName.startsWith("presence-") -> requirePusher().subscribePresence(
                channelName, this
            )

            else -> requirePusher().subscribe(channelName, this)
        }
        channel.bindGlobal(this)
        result.success(null)
    }

    private fun unsubscribe(channelName: String, result: Result) {
        requirePusher().unsubscribe(channelName)
        result.success(null)
    }

    private fun trigger(channelName: String, eventName: String, data: String, result: Result) {
        when {
            channelName.startsWith("private-encrypted-") -> throw IllegalArgumentException("It's not currently possible to send a message using private encrypted channels.")
            channelName.startsWith("private-") -> requireNotNull(requirePusher().getPrivateChannel(channelName)) { "Not subscribed to $channelName" }
                .trigger(eventName, data)

            channelName.startsWith("presence-") -> requireNotNull(requirePusher().getPresenceChannel(channelName)) { "Not subscribed to $channelName" }
                .trigger(eventName, data)

            else -> throw IllegalArgumentException("Messages can only be sent to private and presence channels.")
        }
        result.success(null)
    }

    private fun getSocketId(result: Result) {
        val socketId = requirePusher().connection.socketId
        result.success(socketId)
    }

    // Called on a background thread of the Pusher client, which waits for Dart.
    override fun authorize(channelName: String?, socketId: String?): String {
        val response = CompletableFuture<Any?>()
        mainHandler.post {
            methodChannel.invokeMethod("onAuthorizer", mapOf(
                "channelName" to channelName, "socketId" to socketId
            ), object : Result {
                override fun success(o: Any?) {
                    response.complete(o)
                }

                override fun error(code: String, message: String?, details: Any?) {
                    response.completeExceptionally(IllegalStateException(message ?: code))
                }

                override fun notImplemented() {
                    response.completeExceptionally(IllegalStateException("No onAuthorizer"))
                }
            })
        }
        val auth = try {
            response.get(AUTHORIZER_TIMEOUT_SECONDS, TimeUnit.SECONDS)
        } catch (e: Exception) {
            throw AuthorizationFailureException(e)
        } ?: throw AuthorizationFailureException("onAuthorizer returned null")
        return Gson().toJson(auth)
    }

    // Event handlers
    override fun onConnectionStateChange(change: ConnectionStateChange) {
        callback(
            "onConnectionStateChange", mapOf(
                "previousState" to change.previousState.toString(),
                "currentState" to change.currentState.toString()
            )
        )
    }

    override fun onSubscriptionSucceeded(channelName: String) {
        if (!channelName.startsWith("presence-")) {
            callback(
                "onEvent", mapOf(
                    "channelName" to channelName,
                    "eventName" to "pusher:subscription_succeeded",
                    "data" to emptyMap<String, String>()
                )
            )
        }
    }

    override fun onEvent(event: PusherEvent) {
        callback(
            "onEvent", mapOf(
                "channelName" to event.channelName,
                "eventName" to event.eventName,
                "userId" to event.userId,
                "data" to event.data
            )
        )
    }

    override fun onAuthenticationFailure(message: String, e: Exception) {
        callback(
            "onSubscriptionError", mapOf(
                "message" to message, "error" to e.toString()
            )
        )
    }

    // Other ChannelEventListener methods
    override fun onUsersInformationReceived(channelName: String?, users: MutableSet<User>?) {
        val gson = Gson()
        // The channel is gone if it was unsubscribed in the meantime.
        val channel = pusher?.getPresenceChannel(channelName) ?: return
        val hash = mutableMapOf<String, Any?>()
        // convert users back to original structure.
        for (user in users!!) {
            hash[user.id] = gson.fromJson(user.info, Map::class.java)
        }
        val data = mapOf(
            "presence" to mapOf(
                "count" to users.size, "ids" to users.map { it.id }, "hash" to hash
            )
        )
        callback(
            "onEvent", mapOf(
                "channelName" to channelName,
                "eventName" to "pusher:subscription_succeeded",
                "userId" to channel.me.id,
                "data" to data
            )
        )
    }

    override fun onDecryptionFailure(event: String?, reason: String?) {
        callback(
            "onDecryptionFailure", mapOf(
                "event" to event, "reason" to reason
            )
        )
    }

    override fun userSubscribed(channelName: String, user: User) {
        callback(
            "onMemberAdded", mapOf(
                "channelName" to channelName, "user" to mapOf(
                    "userId" to user.id, "userInfo" to user.info
                )
            )
        )
    }

    override fun userUnsubscribed(channelName: String, user: User) {
        callback(
            "onMemberRemoved", mapOf(
                "channelName" to channelName, "user" to mapOf(
                    "userId" to user.id, "userInfo" to user.info
                )
            )
        )
    }

    override fun onError(message: String, code: String?, e: Exception?) {
        callback(
            "onError", mapOf(
                "message" to message, "code" to code?.toIntOrNull(), "error" to e.toString()
            )
        )
    }

    override fun onError(message: String, e: Exception) {
        onError(message, null, e)
    }
}
