package com.barnabas.absorb

import android.content.Context
import android.view.accessibility.AccessibilityManager
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/** Athenaeum: tells Dart whether a screen reader is on (lib/stacks/messages/screen_reader.dart). */
object StacksScreenReader {
    fun register(context: Context, messenger: BinaryMessenger) {
        MethodChannel(messenger, "stacks/screen_reader").setMethodCallHandler { call, result ->
            if (call.method == "isOn") {
                val manager = context.getSystemService(Context.ACCESSIBILITY_SERVICE) as? AccessibilityManager
                result.success(manager?.isTouchExplorationEnabled == true)
            } else {
                result.notImplemented()
            }
        }
    }
}
