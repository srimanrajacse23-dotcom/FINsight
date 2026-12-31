package com.finsight.app.finsight

import android.Manifest
import android.app.*
import android.content.*
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import android.speech.*
import android.print.PrintManager
import android.text.TextUtils
import android.webkit.WebView
import android.webkit.WebViewClient
import android.widget.Toast
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

private const val channel = "reviews"

class ReviewReminder : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        show(context)
    }

    companion object {
        fun show(c: Context) {
            val service = c.getSystemService(NotificationManager::class.java)
            if (!service.areNotificationsEnabled()) return
            val builder = if (Build.VERSION.SDK_INT >= 26) {
                service.createNotificationChannel(NotificationChannel(channel, "Financial reviews", NotificationManager.IMPORTANCE_DEFAULT))
                Notification.Builder(c, channel)
            } else Notification.Builder(c)
            val open = PendingIntent.getActivity(c, 0, Intent(c, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE)
            service.notify(81, builder.setSmallIcon(android.R.drawable.ic_dialog_info)
                .setContentTitle("FINsight").setContentText("Your financial review is ready.")
                .setVisibility(Notification.VISIBILITY_PRIVATE).setAutoCancel(true).setContentIntent(open).build())
        }
    }
}

class MainActivity : FlutterFragmentActivity() {
    private var save: Pair<MethodChannel.Result, String>? = null
    private var permission: MethodChannel.Result? = null
    private var speech: SpeechRecognizer? = null
    private var dictation: MethodChannel.Result? = null

    private fun finishSpeech(text: String = "") {
        val pending = dictation
        dictation = null
        speech?.destroy()
        speech = null
        pending?.success(text)
    }

    private fun listen() {
        if (Build.VERSION.SDK_INT < 31 || !SpeechRecognizer.isOnDeviceRecognitionAvailable(this)) {
            finishSpeech()
            return
        }
        try {
            val recognizer = SpeechRecognizer.createOnDeviceSpeechRecognizer(this)
            speech = recognizer
            recognizer.setRecognitionListener(object : RecognitionListener {
                override fun onResults(data: Bundle) {
                    if (speech === recognizer) finishSpeech(data.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)?.firstOrNull() ?: "")
                }
                override fun onError(code: Int) { if (speech === recognizer) finishSpeech() }
                override fun onReadyForSpeech(params: Bundle?) {}
                override fun onBeginningOfSpeech() {}
                override fun onRmsChanged(volume: Float) {}
                override fun onBufferReceived(buffer: ByteArray?) {}
                override fun onEndOfSpeech() {}
                override fun onPartialResults(data: Bundle?) {}
                override fun onEvent(code: Int, data: Bundle?) {}
            })
            recognizer.startListening(Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH)
                .putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
                .putExtra(RecognizerIntent.EXTRA_PREFER_OFFLINE, true))
            window.decorView.postDelayed({ if (speech === recognizer) finishSpeech() }, 20000)
        } catch (e: Exception) { finishSpeech() }
    }

    override fun onStop() {
        if (speech != null) finishSpeech()
        super.onStop()
    }

    private var printView: WebView? = null

    override fun configureFlutterEngine(engine: FlutterEngine) {
        super.configureFlutterEngine(engine)
        MethodChannel(engine.dartExecutor.binaryMessenger, "finsight/android").setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "receipt" -> printPaired(this, call.argument<List<String>>("lines").orEmpty(), result)
                    "updatePreference" -> {
                        val prefs = getSharedPreferences("updates", MODE_PRIVATE)
                        call.argument<Boolean>("enabled")?.let { prefs.edit().putBoolean("enabled",it).apply() }
                        result.success(prefs.getBoolean("enabled",false))
                    }
                    "downloadUpdate" -> {
                        val version = call.argument<String>("version")!!
                        val build = call.argument<Int>("build")!!
                        val hash = call.argument<String>("hash")!!
                        val automatic = call.argument<Boolean>("automatic")!!
                        Thread {
                            val status = try {
                                ApkUpdate.download(applicationContext,version,build,hash,automatic)
                            } catch (_:Exception) { "failed" }
                            runOnUiThread { result.success(status) }
                        }.start()
                    }
                    "listen" -> {
                        if (dictation != null || Build.VERSION.SDK_INT < 31 || !SpeechRecognizer.isOnDeviceRecognitionAvailable(this)) {
                            result.success("")
                        } else {
                            dictation = result
                            if (checkSelfPermission(Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED) listen()
                            else requestPermissions(arrayOf(Manifest.permission.RECORD_AUDIO), 704)
                        }
                    }
                    "share" -> {
                        val send = Intent(Intent.ACTION_SEND).setType("text/plain")
                            .putExtra(Intent.EXTRA_TEXT, call.argument<String>("content"))
                        startActivity(Intent.createChooser(send, "Share with"))
                        result.success(true)
                    }
                    "save" -> {
                        if (save != null) {
                            result.error("busy", "Finish saving first", null)
                            return@setMethodCallHandler
                        }
                        save = Pair(result, call.argument<String>("content")!!)
                        startActivityForResult(Intent(Intent.ACTION_CREATE_DOCUMENT)
                            .addCategory(Intent.CATEGORY_OPENABLE)
                            .setType(call.argument<String>("mime")!!)
                            .putExtra(Intent.EXTRA_TITLE, call.argument<String>("name")), 702)
                    }
                    "print" -> {
                        val body = TextUtils.htmlEncode(call.argument<String>("content")!!)
                        val view = WebView(this)
                        printView = view
                        view.settings.blockNetworkLoads = true
                        view.settings.allowFileAccess = false
                        view.webViewClient = object : WebViewClient() {
                            override fun onPageFinished(page: WebView, url: String) {
                                if (isFinishing || page != printView) return
                                val manager = getSystemService(PrintManager::class.java)
                                try {
                                    manager.print("FINsight", page.createPrintDocumentAdapter("FINsight"), null)
                                } catch (e: Exception) {
                                    Toast.makeText(this@MainActivity, "Unable to print on this device", Toast.LENGTH_LONG).show()
                                }
                            }
                        }
                        view.loadDataWithBaseURL(null, "<meta charset=utf-8><style>body{font:14px sans-serif;color:#123e33;margin:6%}div{white-space:pre-wrap;overflow-wrap:anywhere;line-height:1.6}</style><h1>FINsight</h1><div>$body</div>", "text/html", "UTF-8", null)
                        result.success(null)
                    }
                    "goldTarget" -> result.success(GoldWatch.current(this))
                    "goldWatch" -> result.success(GoldWatch.schedule(this,call.argument<Number>("target")!!.toLong(),call.argument<Boolean>("above") == true))
                    "enable" -> {
                        if (Build.VERSION.SDK_INT >= 33 && checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) {
                            if (permission != null) result.success(false)
                            else {
                                permission = result
                                requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 703)
                            }
                        } else result.success(getSystemService(NotificationManager::class.java).areNotificationsEnabled())
                    }
                    "schedule" -> {
                        val alarms = getSystemService(AlarmManager::class.java)
                        val times = call.argument<List<Number>>("times")!!
                        for ((i,time) in times.withIndex()) {
                            val action = PendingIntent.getBroadcast(this, 810+i, Intent(this, ReviewReminder::class.java), PendingIntent.FLAG_IMMUTABLE)
                            alarms.cancel(action)
                            if (time.toLong() > System.currentTimeMillis()) alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, time.toLong(), action)
                        }
                        result.success(null)
                    }
                    "notify" -> { ReviewReminder.show(this); result.success(null) }
                    else -> result.notImplemented()
                }
            } catch (e: Exception) {
                if (call.method == "save") save = null
                if (call.method == "enable") permission = null
                result.error("android", "Device action unavailable", null)
            }
        }
    }

    override fun onRequestPermissionsResult(code: Int, permissions: Array<out String>, grants: IntArray) {
        super.onRequestPermissionsResult(code, permissions, grants)
        if (code == 704 && dictation != null) {
            if (grants.firstOrNull() == PackageManager.PERMISSION_GRANTED) listen() else finishSpeech()
        }
        if (code == 703) {
            permission?.success(grants.firstOrNull() == PackageManager.PERMISSION_GRANTED)
            permission = null
        }
    }

    override fun onActivityResult(code: Int, status: Int, data: Intent?) {
        super.onActivityResult(code, status, data)
        if (code != 702) return
        val (result, content) = save ?: return
        save = null
        val uri = data?.data
        if (status != RESULT_OK || uri == null) { result.success(false); return }
        Thread {
            try {
                requireNotNull(contentResolver.openOutputStream(uri, "wt")).use { it.write(content.toByteArray()) }
                runOnUiThread { result.success(true) }
            } catch (e: Exception) {
                runOnUiThread { result.error("save", "Could not save file", null) }
            }
        }.start()
    }
}
