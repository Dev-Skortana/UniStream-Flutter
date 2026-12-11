package com.example.unistream

import android.content.pm.PackageManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Ce que Dart ne peut pas savoir seul : l'appli tourne-t-elle sur une TV (Android TV, Google TV) ?
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "unistream/plateforme")
            .setMethodCallHandler { appel, resultat ->
                when (appel.method) {
                    "estTv" -> resultat.success(packageManager.hasSystemFeature(PackageManager.FEATURE_LEANBACK))
                    else -> resultat.notImplemented()
                }
            }
    }
}
