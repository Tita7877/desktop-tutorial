package com.titavpncl.app

import android.content.Context
import android.provider.Settings
import android.util.Base64
import android.util.Log
import go.Seq
import libv2ray.CoreCallbackHandler
import libv2ray.CoreController
import libv2ray.Libv2ray
import java.io.File
import java.io.FileOutputStream
import java.security.MessageDigest
import java.util.ArrayDeque
import java.util.UUID
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean

/**
 * Owns the native Xray-core controller and exposes a thread-safe snapshot
 * for the Flutter UI. All start/stop operations run on one worker thread so
 * the UI thread never blocks on Go.
 */
object CoreManager : CoreCallbackHandler {
    private const val TAG = "TitaVpnCore"
    private const val MAX_LOGS = 300

    private data class LogEntry(val id: Long, val message: String, val time: Long)

    private val executor = Executors.newSingleThreadExecutor { runnable ->
        Thread(runnable, "titavpn-core").apply { isDaemon = true }
    }
    private val lock = Any()
    private val statsLock = Any()
    private val logLock = Any()
    private val logs = ArrayDeque<LogEntry>()
    private val initialized = AtomicBoolean(false)

    private var controller: CoreController? = null
    private var generation = 0L
    private var nextLogId = 1L
    private var localLogId = -1L
    private var totalRx = 0L
    private var totalTx = 0L

    @Volatile
    var state: String = "disconnected"
        private set

    @Volatile
    var label: String? = null
        private set

    @Volatile
    var error: String? = null
        private set

    @Volatile
    var connectedAt: Long = 0L
        private set

    var onConnected: ((String) -> Unit)? = null
    var onError: ((String) -> Unit)? = null

    fun init(context: Context) {
        if (initialized.get()) return
        synchronized(lock) {
            if (initialized.get()) return
            try {
                // The Java go.* classes come from the sing_box AAR; libv2ray
                // ships this native Go runtime. Load it explicitly before
                // touching the bindings.
                System.loadLibrary("gojni")
                Seq.setContext(context.applicationContext)
                val assetDir = context.getDir("assets", Context.MODE_PRIVATE)
                copyGeoAssets(context, assetDir)
                Libv2ray.initCoreEnv(assetDir.absolutePath, deviceKey(context))
                initialized.set(true)
                addLog("Ядро готово: ${Libv2ray.checkVersionX()}")
            } catch (t: Throwable) {
                val message = t.message ?: t.javaClass.simpleName
                addLog("Не удалось загрузить ядро: $message")
                throw t
            }
        }
    }

    fun version(): String {
        if (!initialized.get()) return "Xray-core"
        return try {
            Libv2ray.checkVersionX()
        } catch (t: Throwable) {
            "Xray-core"
        }
    }

    fun markConnecting(name: String) {
        synchronized(lock) {
            state = "connecting"
            label = name
            error = null
            connectedAt = 0L
            resetTotalsLocked()
            addLog("Подключение к «$name»…")
        }
    }

    fun note(message: String) {
        addLog(message)
    }

    /**
     * Xray reads geoip.dat/geosite.dat from the directory passed to
     * initCoreEnv(). The AAR ships them in APK assets, but Xray uses os.Stat()
     * and does not always fall back to AssetManager, so copy them into the
     * app-private files directory first. Without this, any JSON profile using
     * geoip:private / geosite:... fails with "failed to open geoip.dat".
     */
    private fun copyGeoAssets(context: Context, targetDir: File) {
        val names = arrayOf(
            "geoip.dat",
            "geosite.dat",
            "geoip-only-cn-private.dat",
        )
        for (name in names) {
            val target = File(targetDir, name)
            if (target.exists() && target.length() > 0) continue
            try {
                val temp = File(targetDir, "$name.tmp")
                context.assets.open(name).use { input ->
                    FileOutputStream(temp).use { output ->
                        input.copyTo(output)
                    }
                }
                if (!temp.renameTo(target)) {
                    temp.copyTo(target, overwrite = true)
                    temp.delete()
                }
                addLog("Подготовлен $name (${target.length()} байт)")
            } catch (t: Throwable) {
                addLog(
                    "Не удалось подготовить $name: ${t.message ?: t.javaClass.simpleName}"
                )
            }
        }
    }

    fun fail(message: String) {
        synchronized(lock) {
            state = "error"
            error = message
            connectedAt = 0L
            addLog("Ошибка: $message")
        }
        onError?.invoke(message)
    }

    fun start(context: Context, config: String, name: String, tunFd: Int) {
        try {
            init(context)
        } catch (t: Throwable) {
            fail("Инициализация ядра: ${t.message ?: t.javaClass.simpleName}")
            return
        }

        val taskGeneration: Long
        synchronized(lock) {
            generation++
            taskGeneration = generation
            state = "connecting"
            label = name
            error = null
            connectedAt = 0L
            resetTotalsLocked()
            addLog("Запуск Xray-core ($name), TUN fd=$tunFd")
        }

        executor.execute {
            var newController: CoreController? = null
            try {
                val created = Libv2ray.newCoreController(this)
                newController = created
                synchronized(lock) {
                    if (generation != taskGeneration) {
                        try {
                            created.stopLoop()
                        } catch (_: Throwable) {
                        }
                        return@execute
                    }
                    controller = created
                }

                created.startLoop(config, tunFd)
                if (!created.getIsRunning()) {
                    throw IllegalStateException(
                        "Ядро не запустилось: startLoop вернул управление без активного core"
                    )
                }

                synchronized(lock) {
                    if (generation != taskGeneration) {
                        try {
                            newController.stopLoop()
                        } catch (_: Throwable) {
                        }
                        return@execute
                    }
                    state = "connected"
                    connectedAt = System.currentTimeMillis()
                    error = null
                    addLog("Туннель подключён")
                }
                onConnected?.invoke(name)
            } catch (t: Throwable) {
                val message = t.message ?: t.javaClass.simpleName
                synchronized(lock) {
                    if (generation == taskGeneration) {
                        state = "error"
                        error = message
                        connectedAt = 0L
                    }
                    if (controller === newController) {
                        controller = null
                    }
                    addLog("Не удалось запустить ядро: $message")
                }
                onError?.invoke(message)
            }
        }
    }

    fun stop(onStopped: (() -> Unit)? = null, preserveError: String? = null) {
        val shouldRun: Boolean
        synchronized(lock) {
            generation++
            if (controller == null && state == "disconnected") {
                if (preserveError != null) {
                    state = "error"
                    error = preserveError
                }
                shouldRun = false
            } else {
                state = "disconnecting"
                shouldRun = true
                addLog("Остановка ядра…")
            }
        }

        if (!shouldRun) {
            onStopped?.invoke()
            return
        }

        executor.execute {
            val active = synchronized(lock) { controller }
            try {
                active?.stopLoop()
            } catch (t: Throwable) {
                addLog("Остановка с ошибкой: ${t.message ?: t.javaClass.simpleName}")
            }
            synchronized(lock) {
                controller = null
                state = if (preserveError != null) "error" else "disconnected"
                error = preserveError
                label = null
                connectedAt = 0L
                resetTotalsLocked()
                addLog("Туннель остановлен")
            }
            onStopped?.invoke()
        }
    }

    fun statusMap(): Map<String, Any?> {
        if (state == "connected") {
            refreshStats()
        }
        synchronized(lock) {
            return mapOf(
                "state" to state,
                "label" to label,
                "error" to error,
                "since" to connectedAt,
                "rxTotal" to totalRx,
                "txTotal" to totalTx,
            )
        }
    }

    fun logs(afterId: Long): List<Map<String, Any?>> {
        synchronized(logLock) {
            return logs
                .filter { it.id > afterId }
                .map {
                    mapOf(
                        "id" to it.id,
                        "message" to it.message,
                        "time" to it.time,
                    )
                }
        }
    }

    fun clearLogs() {
        synchronized(logLock) {
            logs.clear()
            nextLogId = 1L
            localLogId = -1L
        }
    }

    fun measureDelay(config: String, url: String): Long {
        return try {
            Libv2ray.measureOutboundDelay(config, url)
        } catch (t: Throwable) {
            Log.w(TAG, "measureOutboundDelay failed", t)
            -1L
        }
    }

    private fun refreshStats() {
        val active = synchronized(lock) { controller } ?: return
        try {
            synchronized(statsLock) {
                val payload = active.queryAllOutboundTrafficStats()
                if (payload.isNullOrBlank()) return
                var rx = 0L
                var tx = 0L
                payload.split(';').forEach { entry ->
                    if (entry.isBlank()) return@forEach
                    val parts = entry.split(',', limit = 3)
                    if (parts.size != 3) return@forEach
                    val value = parts[2].toLongOrNull() ?: return@forEach
                    when (parts[1].lowercase()) {
                        "downlink" -> rx += value
                        "uplink" -> tx += value
                    }
                }
                synchronized(lock) {
                    totalRx += rx
                    totalTx += tx
                }
            }
        } catch (t: Throwable) {
            Log.d(TAG, "Traffic stats unavailable: ${t.message}")
        }
    }

    private fun addLog(message: String) {
        val clean = message.trim().take(2000)
        if (clean.isEmpty()) return
        if (clean.contains("###XrayBridge")) return
        synchronized(logLock) {
            val entry = if (clean.startsWith("· ")) {
                LogEntry(localLogId--, clean.removePrefix("· "), System.currentTimeMillis())
            } else {
                LogEntry(nextLogId++, clean, System.currentTimeMillis())
            }
            while (logs.size >= MAX_LOGS) {
                logs.removeFirst()
            }
            logs.addLast(entry)
        }
    }

    private fun resetTotalsLocked() {
        totalRx = 0L
        totalTx = 0L
    }

    private fun deviceKey(context: Context): String {
        val androidId = Settings.Secure.getString(
            context.contentResolver,
            Settings.Secure.ANDROID_ID,
        ) ?: UUID.randomUUID().toString()
        return try {
            val digest = MessageDigest.getInstance("SHA-256")
                .digest(androidId.toByteArray(Charsets.UTF_8))
            Base64.encodeToString(
                digest,
                Base64.NO_WRAP or Base64.NO_PADDING or Base64.URL_SAFE,
            )
        } catch (_: Throwable) {
            UUID.randomUUID().toString()
        }
    }

    // Xray lifecycle callbacks (called from the Go worker thread).
    override fun startup(): Long {
        addLog("Xray-core стартовал")
        return 0L
    }

    override fun shutdown(): Long {
        addLog("Xray-core остановлен")
        return 0L
    }

    override fun onEmitStatus(code: Long, message: String?): Long {
        if (!message.isNullOrBlank()) {
            addLog(message)
        }
        return 0L
    }
}
