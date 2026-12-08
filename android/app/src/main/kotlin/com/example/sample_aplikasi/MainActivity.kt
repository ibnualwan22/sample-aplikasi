package com.example.sample_aplikasi

import android.app.Activity
import android.app.ActivityManager
import android.app.admin.DevicePolicyManager
import android.content.Intent
import android.content.res.Configuration
import android.os.Build
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var saveReply: MethodChannel.Result? = null
    private var document: ByteArray? = null
    private val createDocument = 8051

    private var examChannel: MethodChannel? = null
    private var examActive = false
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

    private fun setExamFlags(enabled: Boolean) {
        val flags = WindowManager.LayoutParams.FLAG_SECURE or
            WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
        if (enabled) {
            window.addFlags(flags)
        } else {
            window.clearFlags(flags)
        }
    }

    private fun resolvePendingBegin(locked: Boolean, errorCode: String? = null, errorMessage: String? = null) {
        val reply = pendingBeginReply ?: return
        pendingBeginReply = null
        pinDialogObserved = false
        if (locked) {
            examActive = true
            reply.success(true)
        } else {
            examActive = false
            setExamFlags(false)
            reply.error(
                errorCode ?: "lock_failed",
                errorMessage ?: "Penguncian layar gagal diaktifkan. Pastikan Penyematan Layar (App Pinning) diaktifkan.",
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
                        reply.success(isExamLocked() && !multiWindow)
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
                            reply.success(true)
                            return@setMethodCallHandler
                        }

                        if (policy.isLockTaskPermitted(packageName)) {
                            // Perangkat MDM/DPC: langsung kunci tanpa dialog pengguna.
                            startLockTask()
                            window.decorView.post {
                                if (isExamLocked()) {
                                    examActive = true
                                    reply.success(true)
                                } else {
                                    setExamFlags(false)
                                    reply.error("lock_failed", "Penguncian perangkat gagal. Ujian belum dimulai.", null)
                                }
                            }
                        } else {
                            // HP Pribadi Santri (BYOD): gunakan Screen Pinning (LOCK_TASK_MODE_PINNED).
                            pendingBeginReply?.let {
                                resolvePendingBegin(false, "cancelled", "Permintaan penguncian baru dimulai.")
                            }
                            pinDialogObserved = false
                            pendingBeginReply = reply
                            val gen = ++beginGeneration

                            startLockTask()

                            window.decorView.postDelayed({
                                if (gen == beginGeneration && pendingBeginReply != null && !pinDialogObserved) {
                                    if (isExamLocked()) {
                                        resolvePendingBegin(true)
                                    } else {
                                        resolvePendingBegin(
                                            false,
                                            "pin_required",
                                            "Aktifkan Penyematan Layar (App/Screen Pinning) di Pengaturan HP dan tekan 'Sematkan' saat diminta agar ujian dapat dimulai."
                                        )
                                    }
                                }
                            }, 900)
                        }
                    }
                    "end" -> {
                        examActive = false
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
                            "pin_denied",
                            "Penyematan aplikasi ditolak. Tekan 'Sematkan' untuk memulai ujian."
                        )
                    }
                }, 150)
            }
            return
        }

        if (examActive && !hasFocus) {
            window.decorView.postDelayed({
                if (!examActive) return@postDelayed
                if (!isExamLocked()) {
                    examActive = false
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
