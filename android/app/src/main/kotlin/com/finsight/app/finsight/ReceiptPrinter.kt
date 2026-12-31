package com.finsight.app.finsight

import android.app.Activity
import android.app.AlertDialog
import android.bluetooth.BluetoothManager
import android.content.pm.PackageManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.MethodChannel
import java.util.UUID

fun printPaired(activity: Activity, lines: List<String>, result: MethodChannel.Result) {
    if (Build.VERSION.SDK_INT >= 31 && activity.checkSelfPermission(android.Manifest.permission.BLUETOOTH_CONNECT) != PackageManager.PERMISSION_GRANTED) {
        activity.requestPermissions(arrayOf(android.Manifest.permission.BLUETOOTH_CONNECT), 705)
        result.success(false)
        return
    }
    val adapter = activity.getSystemService(BluetoothManager::class.java)?.adapter
    val devices = if (adapter?.isEnabled == true) adapter.bondedDevices.toList() else emptyList()
    val content = lines.joinToString("\n") {
        it.replace("₹", "INR ").replace("×","x").replace("·","-")
          .replace(Regex("[^ -~]"), "?").chunked(32).joinToString("\n")
    }
    if (devices.isEmpty() || content.length > 32768) {
        result.success(false)
        return
    }
    AlertDialog.Builder(activity).setTitle("Send receipt to paired ESC/POS printer")
        .setItems(devices.map { "${it.name} · ${it.address.takeLast(5)}" }.toTypedArray()) { _, index ->
            val device = devices[index]
            Thread {
                val sent = runCatching {
                    device.createRfcommSocketToServiceRecord(UUID.fromString("00001101-0000-1000-8000-00805F9B34FB")).use { socket ->
                        val handler = Handler(Looper.getMainLooper())
                        val timeout = Runnable { runCatching { socket.close() } }
                        handler.postDelayed(timeout, 12000)
                        try {
                            socket.connect()
                            socket.outputStream.write(("\u001b@" + content + "\n\n\n").toByteArray(Charsets.US_ASCII))
                            socket.outputStream.flush()
                        } finally {
                            handler.removeCallbacks(timeout)
                        }
                    }
                }.isSuccess
                activity.runOnUiThread { result.success(sent) }
            }.start()
        }.setOnCancelListener { result.success(false) }
        .setNegativeButton(android.R.string.cancel) { _, _ -> result.success(false) }.show()
}
