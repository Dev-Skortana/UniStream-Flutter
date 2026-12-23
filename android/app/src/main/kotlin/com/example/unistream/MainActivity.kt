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
    private var canal: MethodChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Ce que Dart ne peut pas faire seul : savoir si l'appli tourne sur une TV,
        // et passer une touche de la télécommande au lecteur d'une page web.
        canal = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "unistream/plateforme")
        canal?.setMethodCallHandler { appel, resultat ->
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
     * TV : qui reçoit les touches de la télécommande.
     *
     * Un toucher (même simulé, OK sur le lecteur) donne le focus Android à la
     * WebView : les touches partent alors à la page, sans passer par Flutter.
     * - ← → : laissés à la page (son lecteur avance ou recule, vérifié le 12/12) ;
     * - ↑ ↓ : rendus à Flutter, pour atteindre la barre (Retour, épisodes) ;
     * - vue cachée (WebView hors écran, taille nulle) : focus rendu à Flutter.
     */
    override fun dispatchKeyEvent(event: KeyEvent): Boolean {
        if (event.action == KeyEvent.ACTION_DOWN && event.keyCode == KeyEvent.KEYCODE_BACK) {
            Log.i("UniStream", "[Retour natif] touche Retour, focus sur ${currentFocus?.javaClass?.simpleName ?: "aucune"}")
        }
        if (event.action == KeyEvent.ACTION_DOWN && estToucheNavigation(event.keyCode)) {
            val vue = currentFocus
            val flutter = findViewById<View>(FLUTTER_VIEW_ID)
            if (vue !== flutter && flutter != null) {
                val nom = vue?.javaClass?.simpleName ?: "aucune"
                val cachee = vue == null || !vue.isShown || vue.width == 0 || vue.height == 0
                val verticale = event.keyCode == KeyEvent.KEYCODE_DPAD_UP ||
                    event.keyCode == KeyEvent.KEYCODE_DPAD_DOWN
                if (cachee) {
                    Log.i("UniStream", "[Focus natif] touche ${event.keyCode} : focus repris à $nom (cachée)")
                    flutter.requestFocus()
                } else if (verticale) {
                    // Livrer la touche à Flutter ne suffit pas : son focus est
                    // alors dans un état incertain (la WebView vient de le
                    // perdre). On dit directement à l'écran de lecture d'aller
                    // à la barre, et la touche s'arrête ici.
                    Log.i("UniStream", "[Focus natif] touche ${event.keyCode} : focus repris à $nom, vers la barre")
                    flutter.requestFocus()
                    // la touche dit où aller : ↑ la barre du haut, ↓ les lecteurs en bas
                    canal?.invokeMethod("versBarre", event.keyCode)
                    return true
                }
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
     * La WebView prend le focus Android au passage (voir dispatchKeyEvent).
     */
    private fun toucheWebView(code: Int): Boolean {
        val vue = plusGrandeWebView(window.decorView) ?: return false
        // La page n'écoute les flèches que si la WebView a le focus Android ;
        // les suivantes iront alors directement à la page.
        if (!vue.hasFocus()) vue.requestFocus()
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
