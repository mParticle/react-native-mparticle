package com.mparticle.react

import com.facebook.react.bridge.Promise
import com.facebook.react.bridge.ReactApplicationContext
import com.facebook.react.bridge.ReactContextBaseJavaModule
import com.facebook.react.bridge.ReadableArray
import com.facebook.react.bridge.ReadableMap

abstract class NativeMPRoktSpec(
    reactContext: ReactApplicationContext,
) : ReactContextBaseJavaModule(reactContext) {
    companion object {
        private const val MODULE_NAME = "RNMPRokt"
    }

    override fun getName(): String = MODULE_NAME

    abstract fun selectPlacements(
        identifier: String,
        attributes: ReadableMap?,
        placeholders: ReadableArray?,
        roktConfig: ReadableMap?,
        fontFilesMap: ReadableMap?,
    )

    abstract fun selectPlacementsForWrapperRoute(
        identifier: String,
        attributes: ReadableMap?,
        placeholders: ReadableArray?,
        roktConfig: ReadableMap?,
        fontFilesMap: ReadableMap?,
        routeKey: String?,
    )

    abstract fun selectShoppableAds(
        identifier: String,
        attributes: ReadableMap?,
        roktConfig: ReadableMap?,
    )

    abstract fun purchaseFinalized(
        placementId: String,
        catalogItemId: String,
        success: Boolean,
    )

    abstract fun close(promise: Promise)

    abstract fun setSessionId(
        sessionId: String,
        promise: Promise,
    )

    abstract fun getSessionId(promise: Promise)
}
