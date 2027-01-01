package com.austeregrim.gitstore

import android.content.Context
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.content.pm.PackageInfo
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.security.KeyStore
import java.security.MessageDigest
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

class MainActivity : FlutterActivity() {
    private val channelName = "com.austeregrim.gitstore/platform"
    private val prefsName = "gitstore_secrets"
    private val keyAlias = "gitstore_secrets_v1"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                try {
                    handleCall(call, result)
                } catch (e: Exception) {
                    result.error("NATIVE_ERROR", e.message ?: e.javaClass.simpleName, null)
                }
            }
    }

    private fun handleCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "getDeviceAbis" -> {
                result.success(Build.SUPPORTED_ABIS.toList())
            }
            "getInstalledPackages" -> {
                result.success(getInstalledPackages())
            }
            "getPackageInfo" -> {
                val pkgName = call.argument<String>("packageName")
                if (pkgName.isNullOrBlank()) {
                    result.success(null)
                } else {
                    result.success(getPackageInfoMap(pkgName))
                }
            }
            "inspectApk" -> {
                val path = call.argument<String>("filePath")
                if (path.isNullOrBlank()) {
                    result.error("BAD_ARGS", "filePath is required", null)
                } else {
                    result.success(inspectApk(path))
                }
            }
            "canRequestPackageInstalls" -> {
                val allowed = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    packageManager.canRequestPackageInstalls()
                } else {
                    true
                }
                result.success(allowed)
            }
            "openUnknownSourcesSettings" -> {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    val intent = Intent(
                        Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                        Uri.parse("package:$packageName")
                    ).apply {
                        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    }
                    startActivity(intent)
                }
                result.success(true)
            }
            "installApk" -> {
                val path = call.argument<String>("filePath")
                if (path.isNullOrBlank()) {
                    result.error("BAD_ARGS", "filePath is required", null)
                } else {
                    installApk(path)
                    result.success(true)
                }
            }
            "uninstallPackage" -> {
                val pkgName = call.argument<String>("packageName")
                if (pkgName.isNullOrBlank()) {
                    result.error("BAD_ARGS", "packageName is required", null)
                } else {
                    val intent = Intent(Intent.ACTION_DELETE, Uri.parse("package:$pkgName")).apply {
                        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    }
                    startActivity(intent)
                    result.success(true)
                }
            }
            "launchPackage" -> {
                val pkgName = call.argument<String>("packageName")
                if (pkgName.isNullOrBlank()) {
                    result.success(false)
                } else {
                    val launchIntent = packageManager.getLaunchIntentForPackage(pkgName)
                    if (launchIntent != null) {
                        launchIntent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        startActivity(launchIntent)
                        result.success(true)
                    } else {
                        result.success(false)
                    }
                }
            }
            "saveSecret" -> {
                val key = call.argument<String>("key")
                val value = call.argument<String>("value")
                if (key.isNullOrBlank() || value == null) {
                    result.error("BAD_ARGS", "key and value required", null)
                } else {
                    saveSecret(key, value)
                    result.success(true)
                }
            }
            "readSecret" -> {
                val key = call.argument<String>("key")
                if (key.isNullOrBlank()) {
                    result.success(null)
                } else {
                    result.success(readSecret(key))
                }
            }
            "deleteSecret" -> {
                val key = call.argument<String>("key")
                if (!key.isNullOrBlank()) {
                    deleteSecret(key)
                }
                result.success(true)
            }
            else -> result.notImplemented()
        }
    }

    private fun signingFlags(): Long {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            PackageManager.GET_SIGNING_CERTIFICATES.toLong()
        } else {
            @Suppress("DEPRECATION")
            PackageManager.GET_SIGNATURES.toLong()
        }
    }

    private fun getInstalledPackages(): List<Map<String, Any?>> {
        val flags = signingFlags()
        val list = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            packageManager.getInstalledPackages(PackageManager.PackageInfoFlags.of(flags))
        } else {
            @Suppress("DEPRECATION")
            packageManager.getInstalledPackages(flags.toInt())
        }
        return list.mapNotNull { info -> packageInfoToMap(info) }
    }

    private fun getPackageInfoMap(pkgName: String): Map<String, Any?>? {
        return try {
            val flags = signingFlags()
            val info = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                packageManager.getPackageInfo(pkgName, PackageManager.PackageInfoFlags.of(flags))
            } else {
                @Suppress("DEPRECATION")
                packageManager.getPackageInfo(pkgName, flags.toInt())
            }
            packageInfoToMap(info)
        } catch (_: PackageManager.NameNotFoundException) {
            null
        }
    }

    private fun inspectApk(filePath: String): Map<String, Any?>? {
        val file = File(filePath)
        if (!file.exists()) return null
        val flags = signingFlags()
        val info = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            packageManager.getPackageArchiveInfo(filePath, PackageManager.PackageInfoFlags.of(flags))
        } else {
            @Suppress("DEPRECATION")
            packageManager.getPackageArchiveInfo(filePath, flags.toInt())
        } ?: return null
        info.applicationInfo?.let {
            it.sourceDir = filePath
            it.publicSourceDir = filePath
        }
        return packageInfoToMap(info)
    }

    private fun packageInfoToMap(info: PackageInfo): Map<String, Any?>? {
        val pkgName = info.packageName ?: return null
        val appInfo = info.applicationInfo
        val appName = try {
            appInfo?.loadLabel(packageManager)?.toString() ?: pkgName
        } catch (_: Exception) {
            pkgName
        }
        val versionCode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            info.longVersionCode
        } else {
            @Suppress("DEPRECATION")
            info.versionCode.toLong()
        }
        val isSystem = appInfo != null && (appInfo.flags and ApplicationInfo.FLAG_SYSTEM) != 0
        return mapOf(
            "packageName" to pkgName,
            "appName" to appName,
            "versionName" to (info.versionName ?: ""),
            "versionCode" to versionCode,
            "certSha256" to extractCertSha256(info),
            "isSystemApp" to isSystem
        )
    }

    private fun extractCertSha256(info: PackageInfo): String? {
        val certBytes = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            val signingInfo = info.signingInfo ?: return null
            val sigs = if (signingInfo.hasMultipleSigners()) {
                signingInfo.apkContentsSigners
            } else {
                signingInfo.signingCertificateHistory
            }
            sigs?.firstOrNull()?.toByteArray()
        } else {
            @Suppress("DEPRECATION")
            info.signatures?.firstOrNull()?.toByteArray()
        } ?: return null

        val digest = MessageDigest.getInstance("SHA-256").digest(certBytes)
        return digest.joinToString("") { "%02x".format(it) }
    }

    private fun installApk(filePath: String) {
        val file = File(filePath)
        val uri = FileProvider.getUriForFile(this, "$packageName.fileprovider", file)
        val intent = Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(uri, "application/vnd.android.package-archive")
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        startActivity(intent)
    }

    private fun getOrCreateSecretKey(): SecretKey {
        val keyStore = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        val existing = keyStore.getKey(keyAlias, null)
        if (existing is SecretKey) return existing
        val generator = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore")
        generator.init(
            KeyGenParameterSpec.Builder(
                keyAlias,
                KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT
            )
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .setKeySize(256)
                .build()
        )
        return generator.generateKey()
    }

    private fun saveSecret(key: String, value: String) {
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.ENCRYPT_MODE, getOrCreateSecretKey())
        val iv = cipher.iv
        val encrypted = cipher.doFinal(value.toByteArray(Charsets.UTF_8))
        val encoded = Base64.encodeToString(iv, Base64.NO_WRAP) + ":" +
            Base64.encodeToString(encrypted, Base64.NO_WRAP)
        getSharedPreferences(prefsName, Context.MODE_PRIVATE)
            .edit()
            .putString(key, encoded)
            .apply()
    }

    private fun readSecret(key: String): String? {
        val raw = getSharedPreferences(prefsName, Context.MODE_PRIVATE).getString(key, null)
            ?: return null
        val parts = raw.split(":")
        if (parts.size != 2) return null
        return try {
            val iv = Base64.decode(parts[0], Base64.NO_WRAP)
            val encrypted = Base64.decode(parts[1], Base64.NO_WRAP)
            val cipher = Cipher.getInstance("AES/GCM/NoPadding")
            cipher.init(Cipher.DECRYPT_MODE, getOrCreateSecretKey(), GCMParameterSpec(128, iv))
            String(cipher.doFinal(encrypted), Charsets.UTF_8)
        } catch (_: Exception) {
            null
        }
    }

    private fun deleteSecret(key: String) {
        getSharedPreferences(prefsName, Context.MODE_PRIVATE)
            .edit()
            .remove(key)
            .apply()
    }
}
