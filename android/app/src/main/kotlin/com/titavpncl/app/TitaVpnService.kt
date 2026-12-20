package com.titavpncl.app

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Intent
import android.content.pm.ServiceInfo
import android.net.VpnService
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.ParcelFileDescriptor
import androidx.core.app.NotificationCompat
import androidx.core.app.ServiceCompat
import java.util.concurrent.atomic.AtomicBoolean

class TitaVpnService : VpnService() {
    companion object {
        const val ACTION_START = "com.titavpncl.app.action.START"
        const val ACTION_STOP = "com.titavpncl.app.action.STOP"
        const val EXTRA_CONFIG = "extra_config"
        const val EXTRA_LABEL = "extra_label"
        const val EXTRA_IPV6 = "extra_ipv6"

        private const val CHANNEL_ID = "titavpncl_vpn"
        private const val NOTIFICATION_ID = 1001
        private const val PREFS = "titavpn_native"
        private const val KEY_CONFIG = "last_config"
        private const val KEY_LABEL = "last_label"
        private const val KEY_IPV6 = "last_ipv6"
    }

    private val mainHandler = Handler(Looper.getMainLooper())
    private val stopping = AtomicBoolean(false)
    private var tunInterface: ParcelFileDescriptor? = null
    private var isRunning = false

    override fun onCreate() {
        super.onCreate()
        createNotificationChannel()
        // Native core is initialized after the foreground notification is up,
        // so a slow first load can never delay startForeground().

        CoreManager.onConnected = { name ->
            mainHandler.post {
                if (!stopping.get()) {
                    showNotification("Защищено", name)
                }
            }
        }
        CoreManager.onError = { message ->
            mainHandler.post {
                if (!stopping.get()) {
                    showNotification("Ошибка VPN", message)
                    stopTunnel(preserveError = message)
                }
            }
        }
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val action = intent?.action
        if (action == ACTION_STOP) {
            stopTunnel()
            return START_NOT_STICKY
        }

        if (action == ACTION_START) {
            val config = intent.getStringExtra(EXTRA_CONFIG)
            val label = intent.getStringExtra(EXTRA_LABEL) ?: "TitaVpnCL"
            val ipv6 = intent.getBooleanExtra(EXTRA_IPV6, false)
            if (config.isNullOrBlank()) {
                CoreManager.fail("Не передан конфиг VPN")
                return START_NOT_STICKY
            }
            showNotification("Подключение…", label)
            saveLast(config, label, ipv6)
            startTunnel(config, label, ipv6)
            return START_STICKY
        }

        // System restart (including always-on VPN) has no extras.
        val prefs = getSharedPreferences(PREFS, MODE_PRIVATE)
        val config = prefs.getString(KEY_CONFIG, null)
        val label = prefs.getString(KEY_LABEL, "TitaVpnCL") ?: "TitaVpnCL"
        val ipv6 = prefs.getBoolean(KEY_IPV6, false)
        if (config.isNullOrBlank()) {
            stopSelf()
            return START_NOT_STICKY
        }
        showNotification("Восстановление…", label)
        startTunnel(config, label, ipv6)
        return START_STICKY
    }

    override fun onRevoke() {
        stopTunnel()
        super.onRevoke()
    }

    override fun onDestroy() {
        CoreManager.onConnected = null
        CoreManager.onError = null
        if (isRunning) {
            CoreManager.stop()
            closeTun()
        }
        super.onDestroy()
    }

    private fun startTunnel(config: String, label: String, ipv6: Boolean) {
        stopping.set(false)
        closeTun()

        val builder = Builder()
            .setSession("TitaVpnCL")
            .setMtu(1500)
            .addAddress("10.8.0.2", 32)
            .addRoute("0.0.0.0", 0)
            .addDnsServer("1.1.1.1")
            .addDnsServer("8.8.8.8")
            .setBlocking(true)
            .setConfigureIntent(
                PendingIntent.getActivity(
                    this,
                    0,
                    Intent(this, MainActivity::class.java),
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
                )
            )

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            builder.setMetered(false)
        }

        if (ipv6) {
            try {
                builder.addAddress("fd00::2", 128)
                builder.addRoute("::", 0)
            } catch (_: Throwable) {
                // IPv6 may be disabled by the OS; IPv4 still works.
            }
        }

        try {
            builder.addDisallowedApplication(packageName)
        } catch (_: Throwable) {
            // If this fails our own sockets would loop back into the tunnel.
        }

        val tun = try {
            builder.establish()
        } catch (t: Throwable) {
            null
        }

        if (tun == null) {
            CoreManager.fail("Не удалось создать TUN-интерфейс")
            stopTunnel()
            return
        }

        tunInterface = tun
        isRunning = true
        CoreManager.note("TUN создан, fd=${tun.fd}. Запуск Xray-core…")
        CoreManager.start(applicationContext, config, label, tun.fd)
    }

    private fun closeTun() {
        try {
            tunInterface?.close()
        } catch (_: Throwable) {
        }
        tunInterface = null
        isRunning = false
    }

    private fun stopTunnel(preserveError: String? = null) {
        if (!stopping.compareAndSet(false, true)) return
        showNotification("Отключение…", null)
        CoreManager.stop(
            onStopped = {
                mainHandler.post {
                    closeTun()
                    stopForeground()
                    stopSelf()
                }
            },
            preserveError = preserveError,
        )
        // Safety net if the Go core takes too long to shut down.
        mainHandler.postDelayed({
            if (stopping.get()) {
                closeTun()
                stopForeground()
                stopSelf()
            }
        }, 1800)
    }

    private fun stopForeground() {
        ServiceCompat.stopForeground(this, ServiceCompat.STOP_FOREGROUND_REMOVE)
    }

    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                CHANNEL_ID,
                "TitaVpnCL VPN",
                NotificationManager.IMPORTANCE_LOW,
            ).apply {
                description = "Состояние VPN-туннеля"
                setShowBadge(false)
            }
            val manager = getSystemService(NotificationManager::class.java)
            manager.createNotificationChannel(channel)
        }
    }

    private fun showNotification(title: String, text: String?) {
        val notification = buildNotification(title, text)
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                ServiceCompat.startForeground(
                    this,
                    NOTIFICATION_ID,
                    notification,
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE,
                )
            } else {
                startForeground(NOTIFICATION_ID, notification)
            }
        } catch (t: Throwable) {
            // Foreground restrictions on some OEM ROMs; VPN itself still runs.
        }
    }

    private fun buildNotification(title: String, text: String?): Notification {
        val contentIntent = PendingIntent.getActivity(
            this,
            0,
            Intent(this, MainActivity::class.java),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val stopIntent = PendingIntent.getService(
            this,
            1,
            Intent(this, TitaVpnService::class.java).setAction(ACTION_STOP),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        return NotificationCompat.Builder(this, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_stat_penguin)
            .setColor(0xFF22D3EE.toInt())
            .setContentTitle(title)
            .setContentText(text ?: "TitaVpnCL")
            .setStyle(NotificationCompat.BigTextStyle().bigText(text ?: "TitaVpnCL"))
            .setPriority(NotificationCompat.PRIORITY_LOW)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setShowWhen(false)
            .setForegroundServiceBehavior(NotificationCompat.FOREGROUND_SERVICE_IMMEDIATE)
            .setContentIntent(contentIntent)
            .addAction(R.drawable.ic_stat_penguin, "Отключить", stopIntent)
            .build()
    }

    private fun saveLast(config: String, label: String, ipv6: Boolean) {
        getSharedPreferences(PREFS, MODE_PRIVATE)
            .edit()
            .putString(KEY_CONFIG, config)
            .putString(KEY_LABEL, label)
            .putBoolean(KEY_IPV6, ipv6)
            .apply()
    }
}
