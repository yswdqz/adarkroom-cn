// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

package com.godot.game

import android.app.Activity
import android.util.Log
import com.taptap.sdk.compliance.TapTapCompliance
import com.taptap.sdk.compliance.TapTapComplianceCallback
import com.taptap.sdk.compliance.constants.ComplianceMessage
import com.taptap.sdk.compliance.option.TapTapComplianceOptions
import com.taptap.sdk.core.TapTapEventOptions
import com.taptap.sdk.core.TapTapRegion
import com.taptap.sdk.core.TapTapSdk
import com.taptap.sdk.core.TapTapSdkOptions
import com.taptap.sdk.initializer.api.TapInitCallback
import com.taptap.sdk.kit.internal.callback.TapTapCallback
import com.taptap.sdk.kit.internal.exception.TapTapException
import com.taptap.sdk.login.Scopes
import com.taptap.sdk.login.TapTapAccount
import com.taptap.sdk.login.TapTapLogin
import org.godotengine.godot.Godot
import org.godotengine.godot.plugin.GodotPlugin
import org.godotengine.godot.plugin.SignalInfo
import org.godotengine.godot.plugin.UsedByGodot

/**
 * Godot 4.7 Android v2 plugin bridging TapTap SDK v4 (Login + Compliance / Anti-Addiction).
 *
 * Privacy & Lifecycle guarantees:
 * - Zero TapSDK initialization or network access occurs before GDScript explicitly invokes
 *   [initAndLogin] AFTER the user accepts the Privacy Policy.
 * - Strictly waits for [TapInitCallback.onInitSuccess] before invoking TapTapLogin or
 *   TapTapCompliance APIs, preventing "SDK not initialized / initializing" toasts.
 */
class TapTapCompliancePlugin(godot: Godot) : GodotPlugin(godot) {

    companion object {
        private const val TAG = "TapTapCompliancePlugin"

        private val SDK_STATUS_SIGNAL = SignalInfo(
            "sdk_status",
            String::class.java,
            java.lang.Integer::class.java,
            String::class.java
        )
    }

    @Volatile
    private var sdkInitStarted: Boolean = false

    @Volatile
    private var sdkInitSucceeded: Boolean = false

    @Volatile
    private var callbackRegistered: Boolean = false

    @Volatile
    private var currentUserId: String = ""

    @Volatile
    private var pendingAction: (() -> Unit)? = null

    private val complianceCallback = object : TapTapComplianceCallback {
        override fun onComplianceResult(code: Int, extra: Map<String, Any>?) {
            Log.i(TAG, "onComplianceResult: code=$code extra=$extra")
            when (code) {
                ComplianceMessage.LOGIN_SUCCESS -> {
                    emitStatus("compliance_passed", code, "认证通过")
                }
                ComplianceMessage.EXITED -> {
                    emitStatus("compliance_exited", code, "请重新登录 TapTap 账号")
                }
                ComplianceMessage.SWITCH_ACCOUNT -> {
                    safeLogoutAndExit()
                    emitStatus("compliance_switch_account", code, "请切换 TapTap 账号重新登录")
                }
                ComplianceMessage.PERIOD_RESTRICT -> {
                    emitStatus("compliance_restricted", code, "当前时段未成年人不可进入游戏（依据国家防沉迷规定）")
                }
                ComplianceMessage.DURATION_LIMIT -> {
                    emitStatus("compliance_restricted", code, "今日未成年人可用游戏时长已耗尽")
                }
                ComplianceMessage.AGE_LIMIT -> {
                    emitStatus("compliance_restricted", code, "当前账号年龄不符合本游戏适龄要求")
                }
                1095 -> { // ComplianceMessage.OPEN_ALERT_TIP
                    emitStatus("compliance_alert_tip", code, "请注意合理安排游戏时间")
                }
                ComplianceMessage.INVALID_CLIENT_OR_NETWORK_ERROR -> {
                    emitStatus("compliance_network_error", code, "网络连接异常，请检查网络后重新登录")
                }
                9001 -> { // ComplianceMessage.TOKEN_EXPIRED
                    safeLogoutAndExit()
                    emitStatus("compliance_token_expired", code, "登录状态已过期，请重新登录")
                }
                ComplianceMessage.REAL_NAME_STOP -> {
                    emitStatus("compliance_realname_stop", code, "已取消实名认证，完成后方可进入游戏")
                }
                else -> {
                    emitStatus("compliance_other", code, "登录验证未完成，请重新登录")
                }
            }
        }
    }

    override fun getPluginName(): String = "TapTapCompliancePlugin"

    override fun getPluginSignals(): Set<SignalInfo> = setOf(SDK_STATUS_SIGNAL)

    @UsedByGodot
    fun isConfigured(): Boolean {
        return BuildConfig.TAPTAP_CLIENT_ID.isNotBlank() &&
            BuildConfig.TAPTAP_CLIENT_TOKEN.isNotBlank()
    }

    @UsedByGodot
    fun getLoggedInUserId(): String = currentUserId

    @UsedByGodot
    fun initAndLogin() {
        if (!isConfigured()) {
            emitStatus("not_configured", -3, "")
            return
        }
        val act = activity
        if (act == null) {
            emitStatus("login_failed", -2, "登录初始化失败，请重试")
            return
        }
        act.runOnUiThread {
            ensureSdkReadyThen(act) {
                try {
                    val cached = TapTapLogin.getCurrentTapAccount()
                    val cachedId = extractUserId(cached)
                    if (cachedId.isNotBlank()) {
                        currentUserId = cachedId
                        emitStatus("login_success", 0, cachedId)
                        startComplianceCheck(act, cachedId)
                    } else {
                        launchTapLogin(act)
                    }
                } catch (t: Throwable) {
                    Log.e(TAG, "initAndLogin failed", t)
                    emitStatus("login_failed", -2, "登录失败，请检查网络后重试")
                }
            }
        }
    }

    @UsedByGodot
    fun switchAccount() {
        if (!isConfigured()) {
            emitStatus("not_configured", -3, "")
            return
        }
        val act = activity
        if (act == null) {
            emitStatus("login_failed", -2, "切换账号失败，请重试")
            return
        }
        act.runOnUiThread {
            ensureSdkReadyThen(act) {
                try {
                    safeLogoutAndExit()
                    launchTapLogin(act)
                } catch (t: Throwable) {
                    Log.e(TAG, "switchAccount failed", t)
                    emitStatus("login_failed", -2, "切换账号失败，请重试")
                }
            }
        }
    }

    @UsedByGodot
    fun exitComplianceOnly() {
        val act = activity ?: return
        act.runOnUiThread {
            if (!sdkInitSucceeded) return@runOnUiThread
            try {
                TapTapCompliance.exit()
            } catch (t: Throwable) {
                Log.w(TAG, "TapTapCompliance.exit warning", t)
            }
        }
    }

    @UsedByGodot
    fun logoutAndExitCompliance() {
        val act = activity ?: return
        act.runOnUiThread {
            safeLogoutAndExit()
        }
    }

    private fun ensureSdkReadyThen(act: Activity, action: () -> Unit) {
        if (sdkInitSucceeded) {
            registerComplianceCallbackOnce()
            action()
            return
        }
        pendingAction = action
        if (sdkInitStarted) {
            return
        }
        sdkInitStarted = true
        try {
            val initCallback = object : TapInitCallback {
                override fun onInitSuccess() {
                    TapTapSdk.removeInitCallback(this)
                    sdkInitSucceeded = true
                    Log.i(TAG, "TapTapSdk v4 onInitSuccess")
                    act.runOnUiThread {
                        registerComplianceCallbackOnce()
                        val toRun = pendingAction
                        pendingAction = null
                        toRun?.invoke()
                    }
                }

                override fun onInitFail(code: Int, message: String) {
                    TapTapSdk.removeInitCallback(this)
                    sdkInitStarted = false
                    sdkInitSucceeded = false
                    pendingAction = null
                    Log.e(TAG, "TapTapSdk v4 onInitFail: code=$code msg=$message")
                    emitStatus("login_failed", code, "连接 TapTap 服务失败，请检查网络后重试")
                }
            }
            TapTapSdk.addInitCallback(initCallback)
            val sdkOptions = TapTapSdkOptions(
                BuildConfig.TAPTAP_CLIENT_ID,
                BuildConfig.TAPTAP_CLIENT_TOKEN,
                TapTapRegion.CN
            )
            val complianceOptions = TapTapComplianceOptions(
                true,  // showSwitchAccount
                false  // useAgeRange
            )
            val eventOptions = TapTapEventOptions.builder()
                .enableTapTapEvent(false)
                .disableAutoLogDeviceLogin(true)
                .disableReflectionOAID(true)
                .build()
            TapTapSdk.init(act.applicationContext, sdkOptions, complianceOptions, eventOptions)
        } catch (t: Throwable) {
            sdkInitStarted = false
            sdkInitSucceeded = false
            pendingAction = null
            Log.e(TAG, "TapTapSdk.init exception", t)
            emitStatus("login_failed", -2, "连接 TapTap 服务失败，请检查网络后重试")
        }
    }

    private fun registerComplianceCallbackOnce() {
        if (!sdkInitSucceeded || callbackRegistered) return
        try {
            TapTapCompliance.registerComplianceCallback(complianceCallback)
            callbackRegistered = true
        } catch (t: Throwable) {
            Log.e(TAG, "registerComplianceCallback failed", t)
        }
    }

    private fun launchTapLogin(act: Activity) {
        emitStatus("login_started", 0, "正在登录 TapTap…")
        TapTapLogin.loginWithScopes(
            act,
            arrayOf(Scopes.SCOPE_BASIC_INFO),
            object : TapTapCallback<TapTapAccount> {
                override fun onSuccess(result: TapTapAccount) {
                    val uid = extractUserId(result)
                    if (uid.isBlank()) {
                        emitStatus("login_failed", -2, "登录未完成，请重新登录")
                        return
                    }
                    currentUserId = uid
                    emitStatus("login_success", 0, uid)
                    act.runOnUiThread {
                        startComplianceCheck(act, uid)
                    }
                }

                override fun onCancel() {
                    Log.i(TAG, "TapTapLogin cancelled by user")
                    emitStatus("login_cancelled", -1, "已取消 TapTap 登录")
                }

                override fun onFail(exception: TapTapException) {
                    Log.e(TAG, "TapTapLogin failed: ${exception.message}", exception)
                    emitStatus("login_failed", -2, "TapTap 登录失败，请检查网络后重试")
                }
            }
        )
    }

    private fun startComplianceCheck(act: Activity, userId: String) {
        try {
            Log.i(TAG, "Starting TapTapCompliance.startup")
            TapTapCompliance.startup(act, userId)
        } catch (t: Throwable) {
            Log.e(TAG, "TapTapCompliance.startup failed", t)
            emitStatus("compliance_network_error", 1200, "网络连接异常，请检查网络后重新登录")
        }
    }

    private fun safeLogoutAndExit() {
        currentUserId = ""
        if (!sdkInitSucceeded) return
        try {
            TapTapCompliance.exit()
        } catch (t: Throwable) {
            Log.w(TAG, "TapTapCompliance.exit warning", t)
        }
        try {
            TapTapLogin.logout()
        } catch (t: Throwable) {
            Log.w(TAG, "TapTapLogin.logout warning", t)
        }
    }

    private fun extractUserId(account: TapTapAccount?): String {
        if (account == null) return ""
        val union = account.unionId ?: ""
        if (union.isNotBlank()) return union
        return account.openId ?: ""
    }

    private fun emitStatus(status: String, code: Int, message: String) {
        emitSignal(SDK_STATUS_SIGNAL, status, Integer.valueOf(code), message)
    }
}
