package com.example.unistream

import android.content.pm.PackageManager
import android.os.SystemClock
import android.view.KeyEvent
import android.view.View
import android.view.ViewGroup
import android.webkit.WebView
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Ce que Dart ne peut pas faire seul : savoir si l'appli tourne sur une TV,
        // et passer une touche de la télécommande au lecteur d'une page web.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "unistream/plateforme")
            .setMethodCallHandler { appel, resultat ->
                when (appel.method) {
                    "estTv" -> resultat.success(packageManager.hasSystemFeature(PackageManager.FEATURE_LEANBACK))
                    "toucheWebView" -> {
                        val code = appel.argument<Int>("code")
                        resultat.success(if (code == null) false else toucheWebView(code))
                    }
                    else -> resultat.notImplemented()
                }
            }
    }

    /**
     * Envoie une touche (appui puis relâchement) à la plus grande WebView affichée.
     * Chromium la livre à l'élément qui a le focus dans la page, iframe comprise :
     * la plupart des lecteurs vidéo avancent ou reculent aux flèches.
     * Le focus Android, lui, ne bouge pas : la télécommande reste à Flutter.
     */
    private fun toucheWebView(code: Int): Boolean {
        val vue = plusGrandeWebView(window.decorView) ?: return false
        val t = SystemClock.uptimeMillis()
        vue.dispatchKeyEvent(KeyEvent(t, t, KeyEvent.ACTION_DOWN, code, 0))
        vue.dispatchKeyEvent(KeyEvent(t, t + 50, KeyEvent.ACTION_UP, code, 0))
        return true
    }

    private fun plusGrandeWebView(racine: View): WebView? {
        var meilleure: WebView? = null
        var aire = 0
        fun parcourir(v: View) {
            if (v is WebView && v.isShown) {
                val a = v.width * v.height
                if (a > aire) { aire = a; meilleure = v }
            }
            if (v is ViewGroup) for (i in 0 until v.childCount) parcourir(v.getChildAt(i))
        }
        parcourir(racine)
        return meilleure
    }
}
