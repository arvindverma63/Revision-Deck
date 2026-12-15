package com.revisiondeck.app

import android.content.Intent
import com.google.android.play.core.appupdate.AppUpdateManager
import com.google.android.play.core.appupdate.AppUpdateManagerFactory
import com.google.android.play.core.appupdate.AppUpdateOptions
import com.google.android.play.core.install.InstallStateUpdatedListener
import com.google.android.play.core.install.model.AppUpdateType
import com.google.android.play.core.install.model.InstallStatus
import com.google.android.play.core.install.model.UpdateAvailability
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    companion object {
        private const val UPDATE_REQUEST_CODE = 7102
    }

    private var appUpdateManager: AppUpdateManager? = null
    private var updateChannel: MethodChannel? = null
    private var installListener: InstallStateUpdatedListener? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger

        MethodChannel(messenger, "com.revisiondeck.app/share")
            .setMethodCallHandler { call, result ->
                if (call.method == "shareText") {
                    val text = call.argument<String>("text") ?: ""
                    val subject = call.argument<String>("subject")
                    val sendIntent = Intent(Intent.ACTION_SEND).apply {
                        type = "text/plain"
                        putExtra(Intent.EXTRA_TEXT, text)
                        if (!subject.isNullOrBlank()) {
                            putExtra(Intent.EXTRA_SUBJECT, subject)
                        }
                    }
                    startActivity(Intent.createChooser(sendIntent, "Share via"))
                    result.success(true)
                } else {
                    result.notImplemented()
                }
            }

        val manager = AppUpdateManagerFactory.create(applicationContext)
        appUpdateManager = manager
        val channel = MethodChannel(messenger, "com.revisiondeck.app/update")
        updateChannel = channel

        val listener = InstallStateUpdatedListener { state ->
            if (state.installStatus() == InstallStatus.DOWNLOADED) {
                channel.invokeMethod("onUpdateDownloaded", null)
            }
        }
        installListener = listener
        manager.registerListener(listener)

        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "checkAndStartUpdate" -> checkAndStartUpdate(manager, result)
                "completeUpdate" -> {
                    manager.completeUpdate()
                        .addOnSuccessListener { result.success(true) }
                        .addOnFailureListener { result.success(false) }
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun checkAndStartUpdate(manager: AppUpdateManager, result: MethodChannel.Result) {
        manager.appUpdateInfo
            .addOnSuccessListener { info ->
                try {
                    if (info.installStatus() == InstallStatus.DOWNLOADED) {
                        result.success("downloaded")
                        return@addOnSuccessListener
                    }

                    val availability = info.updateAvailability()
                    val isImmediateAllowed = info.isUpdateTypeAllowed(AppUpdateType.IMMEDIATE)
                    val isFlexibleAllowed = info.isUpdateTypeAllowed(AppUpdateType.FLEXIBLE)

                    if (availability == UpdateAvailability.DEVELOPER_TRIGGERED_UPDATE_IN_PROGRESS && isImmediateAllowed) {
                        manager.startUpdateFlowForResult(
                            info,
                            this,
                            AppUpdateOptions.newBuilder(AppUpdateType.IMMEDIATE).build(),
                            UPDATE_REQUEST_CODE
                        )
                        result.success("resumed")
                    } else if (availability == UpdateAvailability.UPDATE_AVAILABLE) {
                        when {
                            isImmediateAllowed -> {
                                manager.startUpdateFlowForResult(
                                    info,
                                    this,
                                    AppUpdateOptions.newBuilder(AppUpdateType.IMMEDIATE).build(),
                                    UPDATE_REQUEST_CODE
                                )
                                result.success("immediate_started")
                            }
                            isFlexibleAllowed -> {
                                manager.startUpdateFlowForResult(
                                    info,
                                    this,
                                    AppUpdateOptions.newBuilder(AppUpdateType.FLEXIBLE).build(),
                                    UPDATE_REQUEST_CODE
                                )
                                result.success("flexible_started")
                            }
                            else -> result.success("up_to_date")
                        }
                    } else {
                        result.success("up_to_date")
                    }
                } catch (_: Exception) {
                    result.success("unavailable")
                }
            }
            .addOnFailureListener {
                // Expected on sideloaded / non-Play-Store installs.
                result.success("unavailable")
            }
    }

    override fun onResume() {
        super.onResume()
        val manager = appUpdateManager ?: return
        manager.appUpdateInfo.addOnSuccessListener { info ->
            try {
                if (info.installStatus() == InstallStatus.DOWNLOADED) {
                    updateChannel?.invokeMethod("onUpdateDownloaded", null)
                } else if (info.updateAvailability() == UpdateAvailability.DEVELOPER_TRIGGERED_UPDATE_IN_PROGRESS &&
                    info.isUpdateTypeAllowed(AppUpdateType.IMMEDIATE)
                ) {
                    manager.startUpdateFlowForResult(
                        info,
                        this,
                        AppUpdateOptions.newBuilder(AppUpdateType.IMMEDIATE).build(),
                        UPDATE_REQUEST_CODE
                    )
                }
            } catch (_: Exception) {
            }
        }
    }

    override fun onDestroy() {
        installListener?.let { appUpdateManager?.unregisterListener(it) }
        installListener = null
        appUpdateManager = null
        updateChannel = null
        super.onDestroy()
    }
}
