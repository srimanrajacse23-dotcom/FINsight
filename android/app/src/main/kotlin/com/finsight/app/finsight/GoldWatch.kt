package com.finsight.app.finsight

import android.app.*
import android.app.job.*
import android.content.*
import android.os.Build
import android.os.PersistableBundle
import org.json.JSONObject
import java.math.BigDecimal
import java.math.RoundingMode
import java.net.URL
import java.time.Instant
import javax.net.ssl.HttpsURLConnection

// Device-wide public quote watch. No account data or credentials.
class GoldWatch : JobService() {
    companion object {
        private const val id = 961
        fun schedule(c: Context, target: Long, above: Boolean): Boolean {
            val jobs = c.getSystemService(JobScheduler::class.java)
            if (target == 0L) {
                jobs.cancel(id)
                c.getSystemService(NotificationManager::class.java).cancel(id)
                return true
            }
            if (Build.VERSION.SDK_INT < 26 || target !in 1L..999999999999L) return false
            val data = PersistableBundle().apply {
                putLong("target", target)
                putBoolean("above", above)
            }
            val job = JobInfo.Builder(id, ComponentName(c, GoldWatch::class.java))
                .setRequiredNetworkType(JobInfo.NETWORK_TYPE_ANY)
                .setPeriodic(30 * 60 * 1000L)
                .setExtras(data)
                .build()
            return jobs.schedule(job) == JobScheduler.RESULT_SUCCESS
        }
        fun current(c: Context): Long {
            val args = c.getSystemService(JobScheduler::class.java).getPendingJob(id)?.extras ?: return 0
            return args.getLong("target") * (if (args.getBoolean("above")) 1L else -1L)
        }
    }

    private var active: JobParameters? = null
    override fun onStartJob(params: JobParameters): Boolean {
        if (Build.VERSION.SDK_INT < 26) return false
        active = params
        Thread {
            val price = runCatching {
                val connection = URL("https://api.gold-api.com/price/XAU/INR").openConnection() as HttpsURLConnection
                try {
                    connection.connectTimeout = 8000
                    connection.readTimeout = 8000
                    connection.instanceFollowRedirects = false
                    check(connection.responseCode == 200)
                    val quote = JSONObject(connection.inputStream.bufferedReader().use { it.readText() })
                    check(quote.getString("currency") == "INR" && quote.getString("symbol") == "XAU")
                    val age = Instant.now().epochSecond - Instant.parse(quote.getString("updatedAt")).epochSecond
                    check(age in -30L..300L)
                    val value = BigDecimal(quote.getString("price"))
                    check(value.signum() > 0 && value < BigDecimal("100000000"))
                    value.movePointRight(2).divide(BigDecimal("31.1034768"),0,RoundingMode.HALF_UP).longValueExact()
                } finally {
                    connection.disconnect()
                }
            }.getOrNull()
            android.os.Handler(mainLooper).post {
                if (active !== params) return@post
                active = null
                val target = params.extras.getLong("target")
                val above = params.extras.getBoolean("above")
                if (price != null && price > 0 && (if (above) price >= target else price <= target)
                    && current(this) == (if (above) target else -target)) {
                    val manager = getSystemService(NotificationManager::class.java)
                    if (manager.areNotificationsEnabled()) runCatching {
                        manager.createNotificationChannel(NotificationChannel("gold", "Gold price", NotificationManager.IMPORTANCE_DEFAULT))
                        check(manager.getNotificationChannel("gold").importance != NotificationManager.IMPORTANCE_NONE)
                        val open = PendingIntent.getActivity(this,id,Intent(this,MainActivity::class.java),PendingIntent.FLAG_IMMUTABLE)
                        manager.notify(id, Notification.Builder(this,"gold")
                            .setSmallIcon(android.R.drawable.ic_dialog_info)
                            .setContentTitle("FINsight · Gold alert")
                            .setContentText("Your price was reached. Check the latest 24K quote.")
                            .setVisibility(Notification.VISIBILITY_PRIVATE).setContentIntent(open).setAutoCancel(true).build())
                        getSystemService(JobScheduler::class.java).cancel(id)
                    }
                }
                jobFinished(params,false)
            }
        }.start()
        return true
    }
    override fun onStopJob(params: JobParameters): Boolean {
        if (active === params) active = null
        return false
    }
}
