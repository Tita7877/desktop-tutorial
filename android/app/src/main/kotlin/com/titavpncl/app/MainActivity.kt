package com.titavpncl.app

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.net.VpnService
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private companion object {
        const val REQUEST_VPN_PERMISSION = 1002
    }

    private val channelName = "titavpncl/vpn"
    private val mainHandler = Handler(Looper.getMainLooper())

    private var pendingConfig: String? = null
    private var pendingLabel: String? = null
    private var pendingIpv6: Boolean = false
    private var pendingResult: MethodChannel.Result? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
    }

    @Deprecated("Deprecated in Android, but FlutterActivity is a plain Activity")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != REQUEST_VPN_PERMISSION) return

        val config = pendingConfig
        val label = pendingLabel ?: "TitaVpnCL"
        val ipv6 = pendingIpv6
        val pending = pendingResult
        pendingConfig = null
        pendingLabel = null
        pendingResult = null

        if (resultCode == android.app.Activity.RESULT_OK && config != null) {
            CoreManager.note("VPN-разрешение получено")
            startVpnService(config, label, ipv6)
            pending?.success(CoreManager.statusMap())
        } else {
            CoreManager.fail("Пользователь не разрешил VPN-подключение")
            pending?.error(
                "permission_denied",
                "Пользователь не разрешил VPN-подключение",
                null,
            )
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "init" -> initCore(
                        result,
                        call.argument<Boolean>("loadXray") ?: true,
                    )
                    "loadSingBox" -> loadSingBox(result)
                    "isTv" -> result.success(
                        packageManager.hasSystemFeature(PackageManager.FEATURE_LEANBACK),
                    )
                    "version" -> result.success(CoreManager.version())
                    "status" -> result.success(CoreManager.statusMap())
                    "connect" -> connect(call.argument<String>("config"), call.argument<String>("label"), call.argument<Boolean>("ipv6") ?: false, result)
                    "disconnect" -> disconnect(result)
                    "logs" -> {
                        val afterId = (call.argument<Number>("afterId") ?: 0).toLong()
                        result.success(CoreManager.logs(afterId))
                    }
                    "clearLogs" -> {
                        CoreManager.clearLogs()
                        result.success(null)
                    }
                    "measureDelay" -> measureDelay(
                        call.argument<String>("config"),
                        call.argument<String>("url") ?: "https://www.gstatic.com/generate_204",
                        result,
                    )
                    "openSettings" -> openVpnSettings(result)
                    else -> result.notImplemented()
                }
            }
    }

    /**
     * Loads the sing-box Go runtime on demand. Only one gomobile runtime may
     * live in a process, so this is called exclusively when the user selected
     * the sing-box core at launch.
     */
    private fun loadSingBox(result: MethodChannel.Result) {
        try {
            System.loadLibrary("box")
            CoreManager.note("sing-box native загружен")
            result.success(true)
        } catch (t: Throwable) {
            result.error(
                "singbox_native",
                t.message ?: "Не удалось загрузить sing-box",
                null,
            )
        }
    }

    private fun initCore(result: MethodChannel.Result, loadXray: Boolean) {
        try {
            if (loadXray) {
                CoreManager.init(applicationContext)
            }
            result.success(
                mapOf(
                    "version" to if (loadXray) {
                        CoreManager.version()
                    } else {
                        "Xray-core (загрузится при подключении)"
                    },
                    "state" to CoreManager.state,
                )
            )
        } catch (t: Throwable) {
            result.error(
                "native_error",
                t.message ?: "Не удалось загрузить Xray-core",
                null,
            )
        }
    }

    private fun connect(
        config: String?,
        label: String?,
        ipv6: Boolean,
        result: MethodChannel.Result,
    ) {
        if (config.isNullOrBlank()) {
            result.error("bad_config", "Пустой конфиг VPN", null)
            return
        }
        if (CoreManager.state == "connected" || CoreManager.state == "connecting") {
            result.error("busy", "VPN уже запущен или запускается", null)
            return
        }

        val name = label?.takeIf { it.isNotBlank() } ?: "TitaVpnCL"
        CoreManager.markConnecting(name)
        CoreManager.note("Запрос системного VPN-разрешения")

        val prepareIntent = VpnService.prepare(this)
        if (prepareIntent != null) {
            pendingConfig = config
            pendingLabel = name
            pendingIpv6 = ipv6
            pendingResult = result
            try {
                @Suppress("DEPRECATION")
                startActivityForResult(prepareIntent, REQUEST_VPN_PERMISSION)
            } catch (t: Throwable) {
                pendingConfig = null
                pendingLabel = null
                pendingResult = null
                CoreManager.fail(t.message ?: "Не удалось запросить VPN-разрешение")
                result.error("permission_error", t.message, null)
            }
        } else {
            startVpnService(config, name, ipv6)
            result.success(CoreManager.statusMap())
        }
    }

    private fun startVpnService(config: String, label: String, ipv6: Boolean) {
        requestNotificationPermission()
        val intent = Intent(this, TitaVpnService::class.java).apply {
            action = TitaVpnService.ACTION_START
            putExtra(TitaVpnService.EXTRA_CONFIG, config)
            putExtra(TitaVpnService.EXTRA_LABEL, label)
            putExtra(TitaVpnService.EXTRA_IPV6, ipv6)
        }
        try {
            CoreManager.note("Запуск foreground-сервиса VPN")
            ContextCompat.startForegroundService(this, intent)
        } catch (t: Throwable) {
            CoreManager.fail(t.message ?: "Не удалось запустить VPN-сервис")
        }
    }

    private fun disconnect(result: MethodChannel.Result) {
        try {
            val intent = Intent(this, TitaVpnService::class.java).apply {
                action = TitaVpnService.ACTION_STOP
            }
            startService(intent)
            result.success(null)
        } catch (t: Throwable) {
            // Even if the service isn't running, make sure the core stops.
            CoreManager.stop()
            result.success(null)
        }
    }

    private fun measureDelay(
        config: String?,
        url: String,
        result: MethodChannel.Result,
    ) {
        if (config.isNullOrBlank()) {
            result.success(-1)
            return
        }
        Thread {
            val value = try {
                CoreManager.init(applicationContext)
                CoreManager.measureDelay(config, url)
            } catch (_: Throwable) {
                -1L
            }
            mainHandler.post {
                result.success(value.toInt())
            }
        }.start()
    }

    private fun openVpnSettings(result: MethodChannel.Result) {
        try {
            startActivity(Intent(Settings.ACTION_VPN_SETTINGS))
        } catch (_: Throwable) {
            startActivity(Intent(Settings.ACTION_SETTINGS))
        }
        result.success(null)
    }

    private fun requestNotificationPermission() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) !=
            PackageManager.PERMISSION_GRANTED
        ) {
            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 1001)
        }
    }
}
