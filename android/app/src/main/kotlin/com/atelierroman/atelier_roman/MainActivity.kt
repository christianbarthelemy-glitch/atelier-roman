package com.atelierroman.atelier_roman

import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Dossier « Documents » partagé et autorisation « Accès à tous les fichiers »,
        // pour ranger les romans hors de l'espace privé de l'application.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "graphiarium/stockage").setMethodCallHandler { appel, resultat ->
            when (appel.method) {
                "dossierDocuments" ->
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                        resultat.success(Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOCUMENTS).absolutePath)
                    } else {
                        resultat.success(null)
                    }
                "accesTousFichiers" ->
                    resultat.success(Build.VERSION.SDK_INT >= Build.VERSION_CODES.R && Environment.isExternalStorageManager())
                "demanderAccesTousFichiers" -> {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                        val intention = Intent(Settings.ACTION_MANAGE_APP_ALL_FILES_ACCESS_PERMISSION, Uri.parse("package:$packageName"))
                        try {
                            startActivity(intention)
                        } catch (e: Exception) {
                            startActivity(Intent(Settings.ACTION_MANAGE_ALL_FILES_ACCESS_PERMISSION))
                        }
                    }
                    resultat.success(null)
                }
                else -> resultat.notImplemented()
            }
        }
    }
}
