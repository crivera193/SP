package com.example.campus_app

import android.annotation.SuppressLint
import android.bluetooth.BluetoothManager
import android.bluetooth.BluetoothServerSocket
import android.bluetooth.BluetoothSocket
import android.content.Context
import android.os.Build
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.BinaryMessenger
import java.io.DataOutputStream
import java.io.DataInputStream
import java.util.UUID
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.Executors

/** Each accepted invitation owns an encrypted LE CoC. GATT carries invitations only. */
@SuppressLint("MissingPermission")
internal class PlayerSockets(context: Context, messenger: BinaryMessenger) {
    private class Link(val id: String, val device: String) {
        @Volatile var listener: BluetoothServerSocket? = null
        @Volatile var socket: BluetoothSocket? = null
        @Volatile var ready = false
        fun close() {
            runCatching { listener?.close() }
            runCatching { socket?.close() }
        }
    }
    private val channel = MethodChannel(messenger, "sp/player_socket")
    private val adapter = context.getSystemService(BluetoothManager::class.java)?.adapter
    private val links = ConcurrentHashMap<String, Link>()
    private val worker = Executors.newCachedThreadPool()
    private val main = Handler(Looper.getMainLooper())

    init { channel.setMethodCallHandler(::handle) }

    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        if (call.method == "supported") {
            result.success(Build.VERSION.SDK_INT >= 29 && adapter != null)
            return
        }
        val id = call.argument<String>("id") ?: ""
        if (runCatching { UUID.fromString(id).toString() }.getOrNull() != id) {
            result.error("id", "Invalid connection request", null); return
        }
        if (call.method == "close") {
            links.remove(id)?.let { worker.execute { it.close() } }
            result.success(null); return
        }
        if (Build.VERSION.SDK_INT < 29) {
            result.error("unsupported", "Bluetooth sockets need Android 10 or later.", null); return
        }
        if (call.method == "send") {
            val data = call.argument<String>("body")?.toByteArray(Charsets.UTF_8)
            if (data == null || data.size !in 1..4096) { result.error("size","Invalid message size",null); return }
            val link = links[id]
            worker.execute {
                runCatching { check(link?.ready == true); synchronized(link!!) { val output = DataOutputStream(link.socket!!.outputStream); output.writeShort(data.size); output.write(data); output.flush() } }
                    .onSuccess { main.post { result.success(null) } }
                    .onFailure { main.post { result.error("closed","Connection ended",null) } }
            }
            return
        }
        if (call.method !in listOf("listen","connect")) { result.notImplemented(); return }
        val link = Link(id, call.argument<String>("device") ?: "")
        if (links.putIfAbsent(id, link) != null) { result.error("busy","Already opening",null); return }
        val psm = call.argument<Int>("psm") ?: 0
        worker.execute {
            var replied = false
            try {
                val radio = checkNotNull(adapter)
                val socket = if (call.method == "listen") {
                    val server = radio.listenUsingL2capChannel()
                    link.listener = server
                    check(links[id] === link)
                    main.post { result.success(server.psm) }; replied = true
                    val accepted = server.accept(30000)
                    link.socket = accepted
                    server.close()
                    check(accepted.remoteDevice.address.equals(link.device, true))
                    accepted
                } else {
                    radio.getRemoteDevice(link.device).createL2capChannel(psm).also {
                        link.socket = it
                        check(links[id] === link)
                        it.connect()
                    }
                }
                check(links[id] === link)
                val token = id.toByteArray(Charsets.US_ASCII)
                val input = DataInputStream(socket.inputStream)
                val proof = ByteArray(token.size)
                if (call.method == "connect") socket.outputStream.write(token)
                input.readFully(proof)
                check(proof.contentEquals(token))
                if (call.method == "listen") socket.outputStream.write(token)
                check(links[id] === link)
                link.ready = true
                if (!replied) { main.post { result.success(null) }; replied = true }
                event(link,"connected")
                while (links[id] === link) {
                    val size = input.readUnsignedShort()
                    check(size in 1..4096)
                    val body = ByteArray(size)
                    input.readFully(body)
                    event(link, "message", String(body, Charsets.UTF_8))
                }
            } catch (_: Exception) {
                if (!replied) main.post { result.error("connection","Bluetooth socket could not open.",null) }
            } finally {
                link.close()
                if (links.remove(id,link)) main.post {
                    channel.invokeMethod("event", mapOf("id" to id, "state" to "closed"))
                }
            }
        }
    }
    private fun event(link: Link, state: String, body: String? = null) = main.post {
        if (links[link.id] === link) channel.invokeMethod("event",mapOf("id" to link.id,"state" to state, "body" to body))
    }
    fun dispose() {
        channel.setMethodCallHandler(null)
        links.values.toList().forEach { links.remove(it.id); it.close() }
        worker.shutdownNow()
    }
}
