package com.mparticle.react.rokt

import android.annotation.SuppressLint
import android.app.Activity
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleOwner
import androidx.lifecycle.lifecycleScope
import androidx.lifecycle.repeatOnLifecycle
import com.facebook.react.bridge.Arguments
import com.facebook.react.bridge.Promise
import com.facebook.react.bridge.ReactApplicationContext
import com.facebook.react.bridge.ReactContext
import com.facebook.react.bridge.ReadableArray
import com.facebook.react.bridge.ReadableMap
import com.facebook.react.bridge.ReadableType
import com.facebook.react.bridge.UiThreadUtil
import com.facebook.react.bridge.WritableMap
import com.facebook.react.modules.core.DeviceEventManagerModule
import com.mparticle.MParticle
import com.mparticle.WrapperSdk
import com.mparticle.internal.Logger
import com.mparticle.kits.Rokt
import com.mparticle.kits.RoktEmbeddedView
import com.mparticle.kits.rokt
import com.mparticle.react.BuildConfig
import com.rokt.roktsdk.CacheConfig
import com.rokt.roktsdk.RoktConfig
import com.rokt.roktsdk.RoktEvent
import kotlinx.coroutines.Job
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.launch
import java.lang.ref.WeakReference
import java.math.BigDecimal
import java.util.UUID
import java.util.concurrent.atomic.AtomicBoolean

class MPRoktModuleImpl(
    private val reactContext: ReactApplicationContext,
) {
    init {
        setWrapperSdk()
    }

    /**
     * Reports the React Native wrapper SDK type to mParticle so it can be forwarded to kits.
     *
     * Called before every placement selection (mirroring the iOS implementation) rather than
     * only once at module creation, because the one-shot call is silently dropped when
     * MParticle has not been started yet or when kits have not finished initializing.
     */
    fun setWrapperSdk() {
        MParticle.getInstance()?.setWrapperSdk(WrapperSdk.WrapperSdkReactNative, BuildConfig.WRAPPER_SDK_VERSION)
    }

    private val eventSubscriptions = mutableMapOf<String, Job?>()

    fun getName(): String = MODULE_NAME

    @SuppressLint("RestrictedApi")
    fun dispatchSelectPlacements(
        identifier: String,
        attributes: Map<String, String>,
        embeddedViews: Map<String, WeakReference<RoktEmbeddedView>>,
        config: RoktConfig?,
        routeKey: String?,
        rokt: Rokt? = MParticle.getInstance()?.rokt,
    ) {
        val targetRokt = rokt ?: return
        if (routeKey.isNullOrBlank()) {
            targetRokt.selectPlacements(
                identifier = identifier,
                attributes = attributes,
                embeddedViews = embeddedViews,
                fontTypefaces = null,
                config = config,
            )
        } else {
            try {
                targetRokt.selectPlacementsForWrapperRoute(
                    identifier = identifier,
                    attributes = attributes,
                    embeddedViews = embeddedViews,
                    fontTypefaces = null,
                    config = config,
                    routeKey = routeKey,
                )
            } catch (_: NoSuchMethodError) {
                if (loggedLegacyRoktKitFallback.compareAndSet(false, true)) {
                    Logger.warning(
                        "Rokt wrapper route correlation requires com.mparticle:android-rokt-kit 6.3.0 or newer; " +
                            "falling back to selectPlacements.",
                    )
                }
                targetRokt.selectPlacements(
                    identifier = identifier,
                    attributes = attributes,
                    embeddedViews = embeddedViews,
                    fontTypefaces = null,
                    config = config,
                )
            }
        }
    }

    fun selectShoppableAds(
        identifier: String,
        attributes: ReadableMap?,
        roktConfig: ReadableMap?,
    ) {
        Logger.warning("selectShoppableAds is not yet supported on Android")
    }

    fun purchaseFinalized(
        placementId: String,
        catalogItemId: String,
        success: Boolean,
    ) {
        MParticle.getInstance()?.rokt?.purchaseFinalized(placementId, catalogItemId, success)
    }

    fun close(promise: Promise) {
        // rokt.close() dismisses/detaches Compose overlay views, which must happen on the main thread.
        UiThreadUtil.runOnUiThread {
            RoktPlaceholderRegistry.cancelWaits()
            MParticle.getInstance()?.rokt?.close()
            promise.resolve(null)
        }
    }

    private val waitKeyPrefix = UUID.randomUUID().toString()

    private fun waitKey(identifier: String): String = "$waitKeyPrefix:$identifier"

    fun invalidate() {
        UiThreadUtil.runOnUiThread { RoktPlaceholderRegistry.dropWaits("$waitKeyPrefix:") }
    }

    /**
     * Runs [select] on the UI thread once every named placeholder has mounted, or after
     * [PLACEHOLDER_MOUNT_TIMEOUT_MS]. A placeholder may not be mounted yet when selectPlacements
     * arrives, e.g. when it is called from the same useEffect that rendered it: Fabric creates
     * views on the next frame. Must be called on the UI thread.
     */
    fun whenPlaceholdersMounted(
        identifier: String,
        placeholders: ReadableArray?,
        select: () -> Unit,
    ) {
        val key = waitKey(identifier)
        val pending = unmountedPlaceholderNames(placeholders)
        if (pending.isEmpty()) {
            RoktPlaceholderRegistry.cancelWait(key)
            select()
            return
        }
        Logger.debug("Waiting up to ${PLACEHOLDER_MOUNT_TIMEOUT_MS}ms for placeholder(s) to mount: $pending")
        RoktPlaceholderRegistry.awaitNames(
            key,
            pending,
            PLACEHOLDER_MOUNT_TIMEOUT_MS,
            onDiscard = { sendPlacementFailure(identifier) },
            onReady = select,
        )
    }

    // Replaced by a newer call with the same identifier, or cancelled by close(): the SDK is never
    // called, so report the failure in the shape the event listener sends for the SDK's own
    // PlacementFailure (no placementId), keeping the app from waiting on an event that never comes.
    private fun sendPlacementFailure(viewName: String) {
        Logger.debug("Pending selectPlacements dropped for: $viewName")
        val params = Arguments.createMap()
        params.putString("event", "PlacementFailure")
        params.putString("viewName", viewName)
        sendEvent(reactContext, "RoktEvents", params)
    }

    /**
     * Resolves placeholder names to their mounted RoktEmbeddedView instances.
     * Must be called on the UI thread — it resolves live views.
     */
    fun resolvePlaceholders(placeholders: ReadableArray?): Map<String, WeakReference<RoktEmbeddedView>> {
        val names = placeholderNames(placeholders)
        if (names.size != (placeholders?.size() ?: 0)) {
            Logger.warning("Ignoring placeholders that are not placeholderName strings")
        }
        val views = HashMap<String, WeakReference<RoktEmbeddedView>>()
        for (name in names) {
            val view = RoktPlaceholderRegistry.lookup(name) as? RoktEmbeddedView
            if (view != null) {
                views[name] = WeakReference(view)
            } else {
                Logger.warning("Cannot resolve placeholder for key: $name")
            }
        }
        return views
    }

    // Placeholder names that have no mounted view yet.
    internal fun unmountedPlaceholderNames(placeholders: ReadableArray?): List<String> =
        placeholderNames(placeholders).filter { RoktPlaceholderRegistry.lookup(it) == null }

    // Only strings are placeholder names; getString would throw on any other entry.
    private fun placeholderNames(placeholders: ReadableArray?): List<String> {
        if (placeholders == null) return emptyList()
        return (0 until placeholders.size()).mapNotNull { index ->
            if (placeholders.getType(index) == ReadableType.String) placeholders.getString(index) else null
        }
    }

    fun setSessionId(
        sessionId: String,
        promise: Promise,
    ) {
        MParticle.getInstance()?.rokt?.setSessionId(sessionId)
        promise.resolve(null)
    }

    fun getSessionId(promise: Promise) {
        promise.resolve(MParticle.getInstance()?.rokt?.getSessionId())
    }

    fun sendCallback(
        eventValue: String,
        reason: String? = null,
    ) {
        val params = Arguments.createMap()
        params.putString("callbackValue", eventValue)
        if (reason != null) {
            params.putString("reason", reason)
        }
        sendEvent(reactContext, "RoktCallback", params)
    }

    fun sendEvent(
        reactContext: ReactContext?,
        eventName: String,
        params: WritableMap?,
    ) {
        reactContext?.getJSModule(DeviceEventManagerModule.RCTDeviceEventEmitter::class.java)?.emit(eventName, params)
    }

    fun readableMapToMapOfStrings(attributes: ReadableMap?): Map<String, String> {
        if (attributes == null) {
            return emptyMap()
        }

        val result = mutableMapOf<String, String>()
        val iterator = attributes.keySetIterator()
        while (iterator.hasNextKey()) {
            val key = iterator.nextKey()
            when (attributes.getType(key)) {
                ReadableType.String -> attributes.getString(key)?.let { result[key] = it }
                ReadableType.Number -> result[key] = formatNumberAttribute(attributes.getDouble(key))
                ReadableType.Boolean ->
                    result[key] = if (attributes.getBoolean(key)) "true" else "false"
                ReadableType.Map ->
                    attributes.getMap(key)?.toHashMap()?.let { result[key] = it.toString() }
                ReadableType.Array ->
                    attributes.getArray(key)?.toArrayList()?.let { result[key] = it.toString() }
                ReadableType.Null -> Unit
            }
        }
        return result
    }

    fun String.toColorMode(): RoktConfig.ColorMode =
        when (this) {
            "dark" -> RoktConfig.ColorMode.DARK
            "light" -> RoktConfig.ColorMode.LIGHT
            else -> RoktConfig.ColorMode.SYSTEM
        }

    fun buildRoktConfig(roktConfig: ReadableMap?): RoktConfig {
        val builder = RoktConfig.Builder()
        val configMap: Map<String, String> = readableMapToMapOfStrings(roktConfig)
        configMap["colorMode"]?.let {
            builder.colorMode(it.toColorMode())
        }
        roktConfig?.getMap("cacheConfig")?.let {
            builder.cacheConfig(buildCacheConfig(it))
        }
        return builder.build()
    }

    fun buildCacheConfig(cacheConfigMap: ReadableMap?): CacheConfig {
        val cacheDurationInSeconds =
            if (cacheConfigMap?.hasKey("cacheDurationInSeconds") == true) {
                cacheConfigMap.getDouble("cacheDurationInSeconds").toLong()
            } else {
                0L
            }
        val cacheAttributes =
            if (cacheConfigMap?.hasKey("cacheAttributes") == true) {
                cacheConfigMap
                    .getMap("cacheAttributes")
                    ?.toHashMap()
                    ?.mapNotNull { (key, value) -> (value as? String)?.let { key to it } }
                    ?.toMap()
            } else {
                null
            }
        return CacheConfig(
            cacheDurationInSeconds = cacheDurationInSeconds,
            cacheAttributes = cacheAttributes,
        )
    }

    fun startRoktEventListener(
        flow: Flow<RoktEvent>,
        currentActivity: Activity?,
        viewName: String? = null,
    ) {
        val activeJob = eventSubscriptions[viewName.orEmpty()]?.takeIf { it.isActive }
        if (activeJob != null) {
            return
        }
        val job =
            (currentActivity as? LifecycleOwner)?.lifecycleScope?.launch {
                (currentActivity as LifecycleOwner).repeatOnLifecycle(Lifecycle.State.CREATED) {
                    flow.collect { event ->
                        val params = Arguments.createMap()
                        var eventName: String
                        val placementId: String? =
                            when (event) {
                                is RoktEvent.FirstPositiveEngagement -> {
                                    eventName = "FirstPositiveEngagement"
                                    event.identifier
                                }

                                RoktEvent.HideLoadingIndicator -> {
                                    eventName = "HideLoadingIndicator"
                                    sendCallback("onShouldHideLoadingIndicator")
                                    null
                                }

                                is RoktEvent.OfferEngagement -> {
                                    eventName = "OfferEngagement"
                                    event.identifier
                                }

                                is RoktEvent.PlacementClosed -> {
                                    eventName = "PlacementClosed"
                                    sendCallback("onUnLoad")
                                    event.identifier
                                }

                                is RoktEvent.PlacementCompleted -> {
                                    eventName = "PlacementCompleted"
                                    event.identifier
                                }

                                is RoktEvent.PlacementFailure -> {
                                    eventName = "PlacementFailure"
                                    event.identifier
                                }

                                is RoktEvent.PlacementInteractive -> {
                                    eventName = "PlacementInteractive"
                                    event.identifier
                                }

                                is RoktEvent.PlacementReady -> {
                                    eventName = "PlacementReady"
                                    sendCallback("onLoad")
                                    event.identifier
                                }

                                is RoktEvent.PositiveEngagement -> {
                                    eventName = "PositiveEngagement"
                                    event.identifier
                                }

                                RoktEvent.ShowLoadingIndicator -> {
                                    eventName = "ShowLoadingIndicator"
                                    sendCallback("onShouldShowLoadingIndicator")
                                    null
                                }

                                is RoktEvent.InitComplete -> {
                                    eventName = "InitComplete"
                                    params.putString("status", event.success.toString())
                                    null
                                }

                                is RoktEvent.OpenUrl -> {
                                    eventName = "OpenUrl"
                                    params.putString("url", event.url)
                                    event.identifier
                                }

                                is RoktEvent.CartItemInstantPurchase -> {
                                    eventName = "CartItemInstantPurchase"
                                    params.putString("cartItemId", event.cartItemId)
                                    params.putString("catalogItemId", event.catalogItemId)
                                    params.putString("currency", event.currency)
                                    params.putString("description", event.description)
                                    params.putString("linkedProductId", event.linkedProductId)
                                    params.putDouble("totalPrice", event.totalPrice)
                                    params.putInt("quantity", event.quantity)
                                    params.putDouble("unitPrice", event.unitPrice)
                                    event.identifier
                                }

                                else -> {
                                    eventName = "Unknown"
                                    null
                                }
                            }

                        placementId?.let { params.putString("placementId", it) }
                        params.putString("event", eventName)
                        viewName?.let { params.putString("viewName", it) }
                        sendEvent(reactContext, "RoktEvents", params)
                    }
                }
            }
        eventSubscriptions[viewName.orEmpty()] = job
    }

    companion object {
        const val MODULE_NAME = "RNMPRokt"
        private val loggedLegacyRoktKitFallback = AtomicBoolean(false)

        // How long selectPlacements waits for a named placeholder to mount before proceeding without it.
        const val PLACEHOLDER_MOUNT_TIMEOUT_MS = 2000L

        // Match iOS NSNumber stringValue: plain decimals, no trailing ".0", no scientific notation.
        internal fun formatNumberAttribute(value: Double): String {
            if (value.isNaN() || value.isInfinite()) {
                return value.toString()
            }
            val longValue = value.toLong()
            val inLongRange = value >= Long.MIN_VALUE.toDouble() && value < Long.MAX_VALUE.toDouble()
            if (inLongRange && value == longValue.toDouble()) {
                return longValue.toString()
            }
            return BigDecimal.valueOf(value).stripTrailingZeros().toPlainString()
        }
    }
}
