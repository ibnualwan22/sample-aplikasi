package com.example.sample_aplikasi

import android.app.Activity
import android.app.ActivityManager
import android.app.admin.DevicePolicyManager
import android.content.Intent
import android.content.res.Configuration
import android.os.Build
import android.view.WindowManager
import androidx.core.content.pm.PackageInfoCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var saveReply: MethodChannel.Result? = null
    private var document: ByteArray? = null
    private val createDocument = 8051

    private var examChannel: MethodChannel? = null
    private var examActive = false
    private var examPinned = false
    private var pendingBeginReply: MethodChannel.Result? = null
    private var pinDialogObserved = false
    private var beginGeneration = 0

    private fun isExamLocked(): Boolean {
        val manager = getSystemService(ACTIVITY_SERVICE) as ActivityManager
        if (Build.VERSION.SDK_INT < 23) return false
        val state = manager.lockTaskModeState
        return state == ActivityManager.LOCK_TASK_MODE_LOCKED ||
            state == ActivityManager.LOCK_TASK_MODE_PINNED
    }

    private fun setKeepScreenOnFlag(enabled: Boolean) {
        if (enabled) {
            window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        } else if (!examActive) {
            window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        }
    }

    private fun setExamFlags(enabled: Boolean) {
        val flags = WindowManager.LayoutParams.FLAG_SECURE or
            WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
        if (enabled) {
            window.addFlags(flags)
        } else {
            window.clearFlags(flags)
        }
    }

    private fun resolvePendingBegin(locked: Boolean, allowMonitoredFallback: Boolean = true, errorCode: String? = null, errorMessage: String? = null) {
        val reply = pendingBeginReply ?: return
        pendingBeginReply = null
        pinDialogObserved = false
        if (locked) {
            examActive = true
            examPinned = true
            reply.success("locked")
        } else if (allowMonitoredFallback) {
            // Opsi B (Hybrid): HP pribadi/OEM yang tidak mendukung atau melewati
            // Screen Pinning tetap berjalan dengan FLAG_SECURE + pengawasan ketat.
            examActive = true
            examPinned = false
            setExamFlags(true)
            reply.success("monitored")
        } else {
            examActive = false
            examPinned = false
            setExamFlags(false)
            reply.error(
                errorCode ?: "lock_failed",
                errorMessage ?: "Penguncian layar gagal diaktifkan.",
                null
            )
        }
    }

    override fun configureFlutterEngine(engine: FlutterEngine) {
        super.configureFlutterEngine(engine)

        val channel = MethodChannel(engine.dartExecutor.binaryMessenger, "markaz/exam")
        examChannel = channel

        channel.setMethodCallHandler { call, reply ->
            val policy = getSystemService(DEVICE_POLICY_SERVICE) as DevicePolicyManager
            try {
                when (call.method) {
                    "active" -> {
                        val multiWindow = Build.VERSION.SDK_INT >= 24 && isInMultiWindowMode
                        val ok = if (examPinned) {
                            isExamLocked() && !multiWindow
                        } else {
                            examActive && !multiWindow
                        }
                        reply.success(ok)
                    }
                    "keepScreenOn" -> {
                        val enabled = call.argument<Boolean>("enabled") ?: false
                        setKeepScreenOnFlag(enabled)
                        reply.success(null)
                    }
                    "begin" -> {
                        if (Build.VERSION.SDK_INT < 23) {
                            reply.error("unsupported", "Ujian memerlukan Android 6.0 atau lebih baru.", null)
                            return@setMethodCallHandler
                        }
                        if (Build.VERSION.SDK_INT >= 24 && isInMultiWindowMode) {
                            reply.error(
                                "multi_window",
                                "Matikan mode layar terpisah atau jendela mengambang (Pop-up View) sebelum memulai ujian.",
                                null
                            )
                            return@setMethodCallHandler
                        }

                        setExamFlags(true)

                        if (isExamLocked()) {
                            examActive = true
                            examPinned = true
                            reply.success("locked")
                            return@setMethodCallHandler
                        }

                        if (examActive) {
                            // Sesi ujian sudah berjalan dalam mode monitored — jangan tampilkan dialog pin ulang.
                            reply.success("monitored")
                            return@setMethodCallHandler
                        }

                        if (policy.isLockTaskPermitted(packageName)) {
                            // Perangkat MDM/DPC: langsung kunci tanpa dialog pengguna.
                            startLockTask()
                            window.decorView.post {
                                if (isExamLocked()) {
                                    examActive = true
                                    examPinned = true
                                    reply.success("locked")
                                } else {
                                    examActive = false
                                    examPinned = false
                                    setExamFlags(false)
                                    reply.error("lock_failed", "Penguncian perangkat gagal. Ujian belum dimulai.", null)
                                }
                            }
                        } else {
                            // HP Pribadi Santri (BYOD — Opsi B Hybrid): coba Screen Pinning;
                            // jika tidak didukung OEM/dilewati, lanjut dalam mode pengawasan ketat.
                            pendingBeginReply?.let {
                                resolvePendingBegin(false, allowMonitoredFallback = false, errorCode = "cancelled", errorMessage = "Permintaan penguncian baru dimulai.")
                            }
                            pinDialogObserved = false
                            pendingBeginReply = reply
                            val gen = ++beginGeneration

                            try {
                                startLockTask()
                            } catch (_: Exception) {
                                resolvePendingBegin(false, allowMonitoredFallback = true)
                                return@setMethodCallHandler
                            }

                            window.decorView.postDelayed({
                                if (gen == beginGeneration && pendingBeginReply != null && !pinDialogObserved) {
                                    resolvePendingBegin(isExamLocked(), allowMonitoredFallback = true)
                                }
                            }, 900)
                        }
                    }
                    "end" -> {
                        examActive = false
                        examPinned = false
                        pendingBeginReply = null
                        pinDialogObserved = false
                        beginGeneration++
                        if (isExamLocked()) {
                            try {
                                stopLockTask()
                            } catch (_: Exception) {
                            }
                        }
                        setExamFlags(false)
                        reply.success(null)
                    }
                    else -> reply.notImplemented()
                }
            } catch (e: Exception) {
                setExamFlags(false)
                examActive = false
                pendingBeginReply = null
                reply.error("assessment", e.message, null)
            }
        }

        MethodChannel(engine.dartExecutor.binaryMessenger, "markaz/documents").setMethodCallHandler { call, reply ->
            if (call.method != "save") {
                reply.notImplemented()
                return@setMethodCallHandler
            }
            if (saveReply != null) {
                reply.error("busy", "Pemilihan lokasi sedang berlangsung.", null)
                return@setMethodCallHandler
            }
            val bytes = call.argument<ByteArray>("bytes")
            val mime = call.argument<String>("mime")
            if (bytes == null || mime !in listOf("application/pdf", "image/png", "image/jpeg")) {
                reply.error("format", "Format dokumen tidak didukung.", null)
                return@setMethodCallHandler
            }
            saveReply = reply
            document = bytes
            try {
                startActivityForResult(Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                    addCategory(Intent.CATEGORY_OPENABLE)
                    type = mime
                    putExtra(Intent.EXTRA_TITLE, call.argument<String>("name"))
                }, createDocument)
            } catch (_: Exception) {
                saveReply = null
                document = null
                reply.error("picker", "Pemilih berkas tidak tersedia.", null)
            }
        }

        MethodChannel(engine.dartExecutor.binaryMessenger, "markaz/app_info").setMethodCallHandler { call, reply ->
            if (call.method != "getInfo") {
                reply.notImplemented()
                return@setMethodCallHandler
            }
            try {
                val info = packageManager.getPackageInfo(packageName, 0)
                val code = PackageInfoCompat.getLongVersionCode(info)
                reply.success(
                    mapOf(
                        "versionCode" to code,
                        "versionName" to (info.versionName ?: ""),
                        "packageName" to packageName
                    )
                )
            } catch (e: Exception) {
                reply.error("package_info", e.message, null)
            }
        }
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (pendingBeginReply != null) {
            if (!hasFocus) {
                pinDialogObserved = true
            } else if (pinDialogObserved) {
                window.decorView.postDelayed({
                    if (pendingBeginReply != null) {
                        resolvePendingBegin(
                            isExamLocked(),
                            allowMonitoredFallback = true
                        )
                    }
                }, 150)
            }
            return
        }

        if (examActive && !hasFocus) {
            window.decorView.postDelayed({
                if (!examActive) return@postDelayed
                if (examPinned && !isExamLocked()) {
                    examActive = false
                    examPinned = false
                    examChannel?.invokeMethod("interrupted", "unpinned")
                } else {
                    examChannel?.invokeMethod(
                        "violation",
                        mapOf(
                            "type" to "focus_lost",
                            "message" to "Fokus layar terdeteksi berpindah ke luar aplikasi ujian."
                        )
                    )
                }
            }, 150)
        }
    }

    override fun onMultiWindowModeChanged(isInMultiWindowMode: Boolean, newConfig: Configuration) {
        super.onMultiWindowModeChanged(isInMultiWindowMode, newConfig)
        if (examActive && isInMultiWindowMode) {
            examChannel?.invokeMethod(
                "violation",
                mapOf(
                    "type" to "multi_window",
                    "message" to "Mode layar terpisah atau jendela mengambang tidak diizinkan saat ujian."
                )
            )
        }
    }

    @Deprecated("Used for compatibility with FlutterActivity")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != createDocument) return
        val reply = saveReply ?: return
        val bytes = document
        saveReply = null
        document = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null || bytes == null) {
            reply.success(false)
            return
        }
        Thread {
            try {
                val stream = contentResolver.openOutputStream(uri) ?: error("Dokumen tidak dapat dibuka")
                stream.use { it.write(bytes) }
                runOnUiThread { reply.success(true) }
            } catch (_: Exception) {
                runOnUiThread { reply.error("write", "Dokumen gagal disimpan.", null) }
            }
        }.start()
    }
}
