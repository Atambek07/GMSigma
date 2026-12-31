package kg.atambek.gmsigma

import android.Manifest
import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var pendingResult: MethodChannel.Result? = null
    private var pendingExport: String? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "gmsigma/engine").setMethodCallHandler { call, result ->
            when (call.method) {
                // Stockfish лежит в jniLibs как libstockfish.so и распаковывается сюда.
                "nativeLibraryDir" -> result.success(applicationInfo.nativeLibraryDir)
                "filesDir" -> result.success(filesDir.absolutePath)
                "openUrl" -> {
                    val url = call.argument<String>("url")
                    if (url == null || !(url.startsWith("https://") || url.startsWith("http://"))) {
                        result.error("bad_url", "Некорректная ссылка", null)
                    } else {
                        try {
                            startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url)).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                            result.success(true)
                        } catch (e: ActivityNotFoundException) {
                            result.error("no_app", "Нет приложения для открытия ссылки", null)
                        }
                    }
                }
                "getReminder" -> result.success(Reminder.get(this))
                "notificationsAllowed" -> result.success(
                    (getSystemService(NOTIFICATION_SERVICE) as android.app.NotificationManager).areNotificationsEnabled(),
                )
                "setReminder" -> {
                    val minutes = call.argument<Int>("minutes")
                    if (minutes != null && Build.VERSION.SDK_INT >= 33 &&
                        checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
                    ) {
                        requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), REQ_NOTIFY)
                    }
                    Reminder.set(this, minutes)
                    result.success(true)
                }
                "testReminder" -> {
                    Reminder.notify(this)
                    result.success(true)
                }
                // Резервная копия: системный диалог выбора файла, без разрешений на хранилище.
                "exportBackup" -> {
                    if (pendingResult != null) return@setMethodCallHandler result.error("busy", "Уже открыт выбор файла", null)
                    pendingResult = result
                    pendingExport = call.argument<String>("content")
                    val i = Intent(Intent.ACTION_CREATE_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE)
                        .setType("application/json").putExtra(Intent.EXTRA_TITLE, call.argument<String>("name") ?: "gmsigma-backup.json")
                    startActivityForResult(i, REQ_EXPORT)
                }
                "importBackup" -> {
                    if (pendingResult != null) return@setMethodCallHandler result.error("busy", "Уже открыт выбор файла", null)
                    pendingResult = result
                    val i = Intent(Intent.ACTION_OPEN_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE).setType("*/*")
                    startActivityForResult(i, REQ_IMPORT)
                }
                else -> result.notImplemented()
            }
        }
    }

    @Deprecated("Простой путь без ActivityResult API: зависимостей не добавляем")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != REQ_EXPORT && requestCode != REQ_IMPORT) return
        val result = pendingResult ?: return
        pendingResult = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            result.success(null) // пользователь отменил выбор
            return
        }
        try {
            if (requestCode == REQ_EXPORT) {
                contentResolver.openOutputStream(uri, "wt")!!.use { it.write((pendingExport ?: "").toByteArray()) }
                result.success("ok")
            } else {
                val text = contentResolver.openInputStream(uri)!!.use { it.readBytes().toString(Charsets.UTF_8) }
                result.success(text)
            }
        } catch (e: Exception) {
            result.error("io", e.message, null)
        } finally {
            pendingExport = null
        }
    }

    companion object {
        private const val REQ_EXPORT = 41
        private const val REQ_IMPORT = 42
        private const val REQ_NOTIFY = 43
    }
}
