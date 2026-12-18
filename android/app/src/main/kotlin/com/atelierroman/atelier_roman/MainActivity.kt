package com.atelierroman.atelier_roman

import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.Settings
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import java.util.Locale
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var voix: TextToSpeech? = null
    private var voixPrete = false

    override fun onDestroy() {
        voix?.shutdown()
        super.onDestroy()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Lecture à voix haute avec la voix du système (Google, Samsung…), en français.
        // « lire » répond quand le texte a été entièrement prononcé (ou interrompu).
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "graphiarium/voix").setMethodCallHandler { appel, resultat ->
            when (appel.method) {
                "lire" -> {
                    val texte = appel.argument<String>("texte") ?: ""
                    val vitesse = (appel.argument<Double>("vitesse") ?: 1.0).toFloat()
                    val dire = dire@{
                        val v = voix
                        if (v == null || !voixPrete) {
                            resultat.error("voix", "Aucune voix de synthèse disponible sur cet appareil.", null)
                            return@dire
                        }
                        var repondu = false
                        val repondre = { ok: Boolean ->
                            runOnUiThread {
                                if (!repondu) {
                                    repondu = true
                                    resultat.success(ok)
                                }
                            }
                        }
                        v.setSpeechRate(vitesse)
                        v.setOnUtteranceProgressListener(object : UtteranceProgressListener() {
                            override fun onStart(id: String?) {}
                            override fun onDone(id: String?) { repondre(true) }
                            @Deprecated("Deprecated in Java")
                            override fun onError(id: String?) { repondre(false) }
                            override fun onStop(id: String?, interrupted: Boolean) { repondre(false) }
                        })
                        v.speak(texte, TextToSpeech.QUEUE_FLUSH, null, "graphiarium")
                    }
                    if (voix == null) {
                        voix = TextToSpeech(this) { etat ->
                            voixPrete = etat == TextToSpeech.SUCCESS
                            if (voixPrete) voix?.setLanguage(Locale.FRANCE)
                            runOnUiThread { dire() }
                        }
                    } else {
                        dire()
                    }
                }
                "arreter" -> {
                    voix?.stop()
                    resultat.success(null)
                }
                else -> resultat.notImplemented()
            }
        }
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
