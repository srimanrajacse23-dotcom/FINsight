package com.finsight.app.finsight

import android.content.ContentValues
import android.content.Context
import android.content.pm.PackageManager
import android.net.ConnectivityManager
import android.os.Build
import android.provider.MediaStore
import java.io.File
import java.net.URL
import java.security.MessageDigest
import javax.net.ssl.HttpsURLConnection

internal object ApkUpdate {
    // No launch intent, installer privileges, credentials or user-provided URL.
    @Synchronized
    fun download(c: Context, version: String, build: Int, hash: String, automatic: Boolean): String {
        if (Build.VERSION.SDK_INT < 29) return "unsupported"
        require(version.matches(Regex("[0-9]+[.][0-9]+[.][0-9]+")))
        require(hash.matches(Regex("[0-9a-f]{64}")))
        val preferences = c.getSharedPreferences("updates", Context.MODE_PRIVATE)
        if (automatic) {
            if (!preferences.getBoolean("enabled",false)) return "disabled"
            if (c.getSystemService(ConnectivityManager::class.java).isActiveNetworkMetered) return "metered"
            if (preferences.getString("saved",null)==hash) return "saved"
        }
        val pm = c.packageManager
        val flags = PackageManager.GET_SIGNING_CERTIFICATES
        val installed = pm.getPackageInfo(c.packageName,flags)
        require(build.toLong() > installed.longVersionCode)
        val filename = "FINsight-$version.apk"
        val remote = URL("https://github.com/srimanrajacse23-dotcom/FINsight/releases/download/android-v$version/$filename")
        val file = File.createTempFile("candidate-", ".apk", c.cacheDir)
        try {
            val digest = MessageDigest.getInstance("SHA-256")
            val connection = remote.openConnection() as HttpsURLConnection
            try {
                connection.connectTimeout=15000
                connection.readTimeout=30000
                require(connection.responseCode==200 && connection.url.protocol=="https")
                connection.inputStream.use { input ->
                    file.outputStream().use { output ->
                        var total=0L
                        val buffer=ByteArray(65536)
                        while(true) {
                            val n=input.read(buffer)
                            if(n<0)break
                            total+=n
                            require(total<=200L*1024*1024)
                            digest.update(buffer,0,n)
                            output.write(buffer,0,n)
                        }
                    }
                }
            } finally { connection.disconnect() }
            require(digest.digest().joinToString(""){"%02x".format(it)}==hash)
            val candidate = requireNotNull(pm.getPackageArchiveInfo(file.path,flags))
            require(candidate.packageName==c.packageName && candidate.versionName==version && candidate.longVersionCode==build.toLong())
            val trusted=requireNotNull(installed.signingInfo).apkContentsSigners
            require(trusted.isNotEmpty() && trusted.contentEquals(requireNotNull(candidate.signingInfo).apkContentsSigners))
            val values=ContentValues().apply {
                put(MediaStore.Downloads.DISPLAY_NAME,filename)
                put(MediaStore.Downloads.MIME_TYPE,"application/vnd.android.package-archive")
                put(MediaStore.Downloads.IS_PENDING,1)
            }
            val resolver=c.contentResolver
            val uri=requireNotNull(resolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI,values))
            try {
                requireNotNull(resolver.openOutputStream(uri)).use { out -> file.inputStream().use { it.copyTo(out) } }
                values.clear()
                values.put(MediaStore.Downloads.IS_PENDING,0)
                require(resolver.update(uri,values,null,null)==1)
            } catch(e:Exception) {
                resolver.delete(uri,null,null)
                throw e
            }
            preferences.edit().putString("saved",hash).apply()
            return "saved"
        } finally { file.delete() }
    }
}
