package com.example.unistream

import android.content.pm.PackageManager
import android.os.SystemClock
import android.util.Log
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
     * TV : chaque flèche ou OK dit qui a le focus Android. Si une vue cachée
     * (WebView hors écran, vue de taille nulle) l'a pris, les touches ne
     * parviennent plus à Flutter : le focus est rendu à la vue Flutter.
     */
    override fun dispatchKeyEvent(event: KeyEvent): Boolean {
        if (event.action == KeyEvent.ACTION_DOWN && estToucheNavigation(event.keyCode)) {
            val vue = currentFocus
            val flutter = findViewById<View>(FLUTTER_VIEW_ID)
            val nom = vue?.javaClass?.simpleName ?: "aucune"
            if (vue !== flutter) {
                val cachee = vue == null || !vue.isShown || vue.width == 0 || vue.height == 0
                Log.i("UniStream", "[Focus natif] touche ${event.keyCode} : focus sur $nom" +
                    (if (cachee) " (cachée), rendu à Flutter" else ""))
                if (cachee) flutter?.requestFocus()
            }
        }
        return super.dispatchKeyEvent(event)
    }

    private fun estToucheNavigation(code: Int) = when (code) {
        KeyEvent.KEYCODE_DPAD_UP, KeyEvent.KEYCODE_DPAD_DOWN, KeyEvent.KEYCODE_DPAD_LEFT,
        KeyEvent.KEYCODE_DPAD_RIGHT, KeyEvent.KEYCODE_DPAD_CENTER, KeyEvent.KEYCODE_ENTER -> true
        else -> false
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
