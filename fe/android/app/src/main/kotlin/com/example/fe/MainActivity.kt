package com.example.fe

import android.content.ComponentName
import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.provider.OpenableColumns
import java.io.File
import java.io.FileOutputStream
import java.util.UUID
import android.content.pm.PackageManager
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Icona dell'app che segue il tema StudentLab.
 *
 * Nel manifest c'è un activity-alias per tema (".LauncherNotte",
 * ".LauncherTerra", …), attivo uno alla volta. Flutter chiede il cambio quando
 * l'utente esce dall'app, così il sistema non chiude l'app mentre la usa.
 */
class MainActivity : FlutterActivity() {
    private val channelName = "studentlab/app_icon"
    private val icons = listOf("notte", "ardesia", "terra", "bosco", "pietra", "fico", "torbiera", "focus", "argilla", "kiwi", "pesca", "antartide", "cocco", "laguna", "set_rosso", "set_blu", "set_verde")

    // Gli alias sono dichiarati come ".LauncherX": il nome completo usa il
    // pacchetto delle classi (namespace), l'app è identificata da packageName.
    private val aliasPrefix = MainActivity::class.java.name.substringBeforeLast('.')

    private fun component(id: String) =
        ComponentName(packageName, "$aliasPrefix.Launcher${id.replaceFirstChar { it.uppercase() }}")

    private fun isEnabled(id: String): Boolean {
        val state = packageManager.getComponentEnabledSetting(component(id))
        return when (state) {
            PackageManager.COMPONENT_ENABLED_STATE_ENABLED -> true
            PackageManager.COMPONENT_ENABLED_STATE_DISABLED -> false
            // Stato di default: quello scritto nel manifest (solo Notte è attivo).
            else -> id == "notte"
        }
    }

    private fun current(): String = icons.firstOrNull { isEnabled(it) } ?: "notte"

    private fun apply(id: String) {
        if (id !in icons) throw IllegalArgumentException("Icona sconosciuta: $id")
        if (current() == id) return
        val pm = packageManager
        // Prima si attiva la nuova, poi si spengono le altre: il launcher non
        // resta mai senza un ingresso per l'app.
        pm.setComponentEnabledSetting(
            component(id),
            PackageManager.COMPONENT_ENABLED_STATE_ENABLED,
            PackageManager.DONT_KILL_APP,
        )
        for (other in icons) {
            if (other == id) continue
            pm.setComponentEnabledSetting(
                component(other),
                PackageManager.COMPONENT_ENABLED_STATE_DISABLED,
                PackageManager.DONT_KILL_APP,
            )
        }
    }

    // ---------------------------------------------------------- Condividi (v44)
    // File ricevuti da altre app con «Condividi → StudentLab». Ogni file viene
    // copiato in cache/shared_incoming/<cartella casuale>/ e a Flutter arriva
    // solo il percorso della copia. Si accettano solo content:// di altre app.
    private val shareChannelName = "studentlab/share"
    private val shareDoneExtra = "studentlab.share.done"
    private val maxSharedFiles = 20
    private var shareChannel: MethodChannel? = null
    private val pendingShared = mutableListOf<Map<String, String>>()
    private var sharedTextRejected = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        cleanOldShared()
        if (savedInstanceState == null) handleShareIntent(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        handleShareIntent(intent)
    }

    private fun sharedRoot(): File = File(cacheDir, "shared_incoming")

    private fun handleShareIntent(intent: Intent?) {
        if (intent == null) return
        val action = intent.action
        if (action != Intent.ACTION_SEND && action != Intent.ACTION_SEND_MULTIPLE) return
        if (intent.getBooleanExtra(shareDoneExtra, false)) return
        if ((intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY) != 0) return
        intent.putExtra(shareDoneExtra, true)

        val uris = sharedUris(intent).filter { isForeignContent(it) }.distinct().take(maxSharedFiles)
        if (uris.isEmpty()) {
            sharedTextRejected = true
            notifyShared()
            return
        }
        Thread {
            val copied = uris.mapNotNull { copyShared(it) }
            runOnUiThread {
                pendingShared.addAll(copied)
                notifyShared()
            }
        }.start()
    }

    @Suppress("DEPRECATION")
    private fun sharedUris(intent: Intent): List<Uri> {
        val result = mutableListOf<Uri>()
        if (intent.action == Intent.ACTION_SEND) {
            val uri: Uri? = if (Build.VERSION.SDK_INT >= 33) {
                intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
            } else {
                intent.getParcelableExtra(Intent.EXTRA_STREAM)
            }
            if (uri != null) result.add(uri)
        } else {
            val list: List<Uri>? = if (Build.VERSION.SDK_INT >= 33) {
                intent.getParcelableArrayListExtra(Intent.EXTRA_STREAM, Uri::class.java)
            } else {
                intent.getParcelableArrayListExtra(Intent.EXTRA_STREAM)
            }
            if (list != null) result.addAll(list)
        }
        val clip = intent.clipData
        if (result.isEmpty() && clip != null) {
            for (i in 0 until clip.itemCount) clip.getItemAt(i).uri?.let { result.add(it) }
        }
        return result
    }

    // Mai file:// e mai i provider di StudentLab stesso.
    private fun isForeignContent(uri: Uri): Boolean {
        if (uri.scheme != "content") return false
        val authority = uri.authority ?: return false
        return !authority.startsWith(packageName)
    }

    private fun displayName(uri: Uri): String? = try {
        contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { c ->
            if (c.moveToFirst()) c.getString(0) else null
        }
    } catch (e: Exception) {
        null
    }

    // Il nome scelto dall'altra app non decide dove si scrive.
    private fun safeName(raw: String?): String {
        var name = (raw ?: "").substringAfterLast('/').substringAfterLast('\\')
        name = name.filter { it >= ' ' && it !in "\\/:*?\"<>|" }.trim().trimStart('.')
        if (name.length > 120) {
            val ext = name.substringAfterLast('.', "").take(10)
            name = name.take(110) + if (ext.isNotEmpty()) ".$ext" else ""
        }
        return if (name.isEmpty()) "file" else name
    }

    private fun copyShared(uri: Uri): Map<String, String>? {
        return try {
            val dir = File(sharedRoot(), UUID.randomUUID().toString())
            if (!dir.mkdirs()) return null
            val name = safeName(displayName(uri))
            val target = File(dir, name)
            if (!target.canonicalPath.startsWith(dir.canonicalPath + File.separator)) {
                dir.deleteRecursively()
                return null
            }
            val input = contentResolver.openInputStream(uri) ?: run { dir.deleteRecursively(); return null }
            input.use { src -> FileOutputStream(target).use { dst -> src.copyTo(dst) } }
            if (target.length() <= 0L) {
                dir.deleteRecursively()
                return null
            }
            mapOf("path" to target.absolutePath, "name" to name)
        } catch (e: Exception) {
            null
        }
    }

    // Copie mai usate: via dopo 24 ore.
    private fun cleanOldShared() {
        Thread {
            val limit = System.currentTimeMillis() - 24L * 60 * 60 * 1000
            sharedRoot().listFiles()?.forEach { if (it.lastModified() < limit) it.deleteRecursively() }
        }.start()
    }

    private fun notifyShared() {
        shareChannel?.invokeMethod("changed", null)
    }

    private fun setupShareChannel(flutterEngine: FlutterEngine) {
        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, shareChannelName)
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "take" -> {
                    val files = ArrayList(pendingShared)
                    pendingShared.clear()
                    val rejected = sharedTextRejected
                    sharedTextRejected = false
                    result.success(hashMapOf("files" to files, "textRejected" to rejected))
                }
                else -> result.notImplemented()
            }
        }
        shareChannel = channel
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        setupShareChannel(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName).setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "current" -> result.success(current())
                    "set" -> {
                        apply(call.argument<String>("id") ?: "notte")
                        result.success(current())
                    }
                    "sdk" -> result.success(Build.VERSION.SDK_INT)
                    else -> result.notImplemented()
                }
            } catch (error: Exception) {
                result.error("app_icon", error.message, null)
            }
        }
    }
}
