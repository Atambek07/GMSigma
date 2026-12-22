package kg.atambek.gmsigma

import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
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
                else -> result.notImplemented()
            }
        }
    }
}
