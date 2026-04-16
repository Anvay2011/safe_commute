package com.safecommute.app

import android.content.pm.PackageManager
import android.telephony.SmsManager
import android.telephony.SubscriptionManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val channelName = "com.safecommute/sms"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                if (call.method != "sendSms") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                try {
                    if (checkSelfPermission(android.Manifest.permission.SEND_SMS)
                        != PackageManager.PERMISSION_GRANTED
                    ) {
                        result.error("PERMISSION_DENIED", "SEND_SMS permission not granted", null)
                        return@setMethodCallHandler
                    }
                    val args = call.arguments as? Map<*, *>
                        ?: throw IllegalArgumentException("Invalid arguments")
                    val rawNumbers = args["numbers"] as? List<*>
                        ?: throw IllegalArgumentException("numbers must be a list")
                    val message = args["message"] as? String
                        ?: throw IllegalArgumentException("message must be provided")
                    val numbers = rawNumbers.mapNotNull { it?.toString()?.trim() }.filter { it.isNotEmpty() }
                    if (numbers.isEmpty()) {
                        throw IllegalArgumentException("No valid recipient numbers")
                    }
                    val subscriptionId = SubscriptionManager.getDefaultSmsSubscriptionId()
                    val smsManager = SmsManager.getSmsManagerForSubscriptionId(subscriptionId)
                    for (number in numbers) {
                        if (message.length > 160) {
                            val parts = smsManager.divideMessage(message)
                            smsManager.sendMultipartTextMessage(number, null, parts, null, null)
                        } else {
                            smsManager.sendTextMessage(number, null, message, null, null)
                        }
                    }
                    result.success("success")
                } catch (e: Exception) {
                    result.error("SMS_FAILED", e.message, null)
                }
            }
    }
}
