package com.mparticle.react.rokt

import com.facebook.react.bridge.JavaOnlyArray
import com.facebook.react.bridge.ReactApplicationContext
import com.mparticle.MParticle
import com.mparticle.WrapperSdk
import com.mparticle.kits.Rokt
import com.mparticle.react.BuildConfig
import com.mparticle.react.testutils.MockMap
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.mockito.Mockito
import org.mockito.Mockito.mock
import org.mockito.junit.MockitoJUnitRunner
import java.math.BigDecimal

@RunWith(MockitoJUnitRunner::class)
class MPRoktModuleImplTest {
    private val impl = MPRoktModuleImpl(mock(ReactApplicationContext::class.java))

    @Test
    fun readableMapToMapOfStrings_coercesNumbersAndBooleans() {
        val attributes =
            MockMap(
                mapOf(
                    "amount" to 23.47,
                    "confirmationref" to 4600097641L,
                    "sandbox" to true,
                    "country" to "US",
                ),
            )

        val result = impl.readableMapToMapOfStrings(attributes)

        assertEquals("23.47", result["amount"])
        assertEquals("4600097641", result["confirmationref"])
        assertEquals("true", result["sandbox"])
        assertEquals("US", result["country"])
    }

    @Test
    fun readableMapToMapOfStrings_skipsNullValues() {
        val attributes = MockMap()
        attributes.putString("country", "US")
        attributes.putNull("amount")

        val result = impl.readableMapToMapOfStrings(attributes)

        assertEquals(mapOf("country" to "US"), result)
    }

    @Test
    fun readableMapToMapOfStrings_formatsWholeNumberDoublesWithoutTrailingDecimal() {
        val attributes = MockMap(mapOf("quantity" to 100.0))

        val result = impl.readableMapToMapOfStrings(attributes)

        assertEquals("100", result["quantity"])
    }

    @Test
    fun formatNumberAttribute_avoidsScientificNotation() {
        assertEquals("10000000000", MPRoktModuleImpl.formatNumberAttribute(1.0e10))
        assertEquals("12345678.5", MPRoktModuleImpl.formatNumberAttribute(12345678.5))
        assertEquals("0.0001", MPRoktModuleImpl.formatNumberAttribute(0.0001))
        val belowTwoTo63 = Long.MAX_VALUE - 1023
        assertEquals(belowTwoTo63.toString(), MPRoktModuleImpl.formatNumberAttribute(belowTwoTo63.toDouble()))
        assertEquals(Long.MIN_VALUE.toString(), MPRoktModuleImpl.formatNumberAttribute(Long.MIN_VALUE.toDouble()))
        val twoTo63 = Long.MAX_VALUE.toDouble()
        val twoTo63Decimal = BigDecimal.valueOf(twoTo63)
        assertEquals(twoTo63Decimal.toPlainString(), MPRoktModuleImpl.formatNumberAttribute(twoTo63))
    }

    @Test
    fun `wrapper SDK version is read from package json`() {
        assertTrue(BuildConfig.WRAPPER_SDK_VERSION.isNotEmpty())
    }

    @Test
    fun `setWrapperSdk is reported on module creation`() {
        val mParticle = Mockito.mock(MParticle::class.java)
        MParticle.setInstance(mParticle)

        MPRoktModuleImpl(Mockito.mock(ReactApplicationContext::class.java))

        Mockito.verify(mParticle).setWrapperSdk(WrapperSdk.WrapperSdkReactNative, BuildConfig.WRAPPER_SDK_VERSION)
    }

    @Test
    fun `setWrapperSdk reports wrapper type on each call`() {
        val mParticle = Mockito.mock(MParticle::class.java)
        MParticle.setInstance(mParticle)
        val impl = MPRoktModuleImpl(Mockito.mock(ReactApplicationContext::class.java))

        impl.setWrapperSdk()
        impl.setWrapperSdk()

        Mockito.verify(mParticle, Mockito.times(3)).setWrapperSdk(WrapperSdk.WrapperSdkReactNative, BuildConfig.WRAPPER_SDK_VERSION)
    }

    @Test
    fun `setWrapperSdk does not crash when MParticle is not started`() {
        MParticle.setInstance(null)

        val impl = MPRoktModuleImpl(Mockito.mock(ReactApplicationContext::class.java))

        impl.setWrapperSdk()
    }

    @Test
    fun `unmountedPlaceholderNames waits only for unmounted placeholderName strings`() {
        val mounted = Mockito.mock(android.view.View::class.java)
        RoktPlaceholderRegistry.register(mounted, "Mounted")
        try {
            val placeholders = JavaOnlyArray.of("Location1", "Mounted", 42.0)

            assertEquals(listOf("Location1"), impl.unmountedPlaceholderNames(placeholders))
            assertEquals(emptyList<String>(), impl.unmountedPlaceholderNames(null))
        } finally {
            RoktPlaceholderRegistry.unregister(mounted)
        }
    }

    @Test
    fun `whenPlaceholdersMounted fast path cancels earlier pending wait for same identifier`() {
        val posted = mutableListOf<Runnable>()
        val delayed = mutableListOf<Runnable>()
        val original = RoktPlaceholderRegistry.scheduler
        RoktPlaceholderRegistry.scheduler =
            object : RoktPlaceholderRegistry.Scheduler {
                override fun post(runnable: Runnable) {
                    posted.add(runnable)
                }

                override fun postDelayed(
                    runnable: Runnable,
                    delayMillis: Long,
                ) {
                    delayed.add(runnable)
                }

                override fun cancel(runnable: Runnable) {
                    delayed.remove(runnable)
                }
            }
        try {
            var oldRuns = 0
            var newRuns = 0
            impl.whenPlaceholdersMounted("placement", JavaOnlyArray.of("Unmounted")) { oldRuns++ }
            assertEquals(1, delayed.size)

            impl.whenPlaceholdersMounted("placement", null) { newRuns++ }
            assertEquals(0, delayed.size)
            assertEquals(1, posted.size)
            assertEquals(1, newRuns)
            assertEquals(0, oldRuns)
        } finally {
            RoktPlaceholderRegistry.cancelWaits()
            RoktPlaceholderRegistry.scheduler = original
        }
    }

    @Test
    fun `dispatchSelectPlacements uses selectPlacementsForWrapperRoute when routeKey is non-blank`() {
        val rokt = Mockito.mock(Rokt::class.java)
        val attributes = mapOf("country" to "US")

        impl.dispatchSelectPlacements(
            identifier = "CheckoutPlacement",
            attributes = attributes,
            embeddedViews = emptyMap(),
            config = null,
            routeKey = "Checkout-42",
            rokt = rokt,
        )

        Mockito.verify(rokt).selectPlacementsForWrapperRoute(
            identifier = "CheckoutPlacement",
            attributes = attributes,
            embeddedViews = emptyMap(),
            fontTypefaces = null,
            config = null,
            routeKey = "Checkout-42",
        )
        Mockito.verifyNoMoreInteractions(rokt)
    }

    @Test
    fun `dispatchSelectPlacements uses selectPlacements when routeKey is null or blank`() {
        val rokt = Mockito.mock(Rokt::class.java)
        val attributes = mapOf("country" to "US")

        impl.dispatchSelectPlacements(
            identifier = "HomePlacement",
            attributes = attributes,
            embeddedViews = emptyMap(),
            config = null,
            routeKey = null,
            rokt = rokt,
        )
        impl.dispatchSelectPlacements(
            identifier = "HomePlacement",
            attributes = attributes,
            embeddedViews = emptyMap(),
            config = null,
            routeKey = "   ",
            rokt = rokt,
        )

        Mockito.verify(rokt, Mockito.times(2)).selectPlacements(
            identifier = "HomePlacement",
            attributes = attributes,
            embeddedViews = emptyMap(),
            fontTypefaces = null,
            config = null,
        )
        Mockito.verifyNoMoreInteractions(rokt)
    }

    @Test
    fun `dispatchSelectPlacements falls back to selectPlacements when kit lacks selectPlacementsForWrapperRoute`() {
        val rokt = Mockito.mock(Rokt::class.java)
        val attributes = mapOf("country" to "US")
        Mockito
            .doThrow(NoSuchMethodError("selectPlacementsForWrapperRoute"))
            .`when`(rokt)
            .selectPlacementsForWrapperRoute(
                identifier = "CheckoutPlacement",
                attributes = attributes,
                embeddedViews = emptyMap(),
                fontTypefaces = null,
                config = null,
                routeKey = "Checkout-42",
            )

        impl.dispatchSelectPlacements(
            identifier = "CheckoutPlacement",
            attributes = attributes,
            embeddedViews = emptyMap(),
            config = null,
            routeKey = "Checkout-42",
            rokt = rokt,
        )

        Mockito.verify(rokt).selectPlacementsForWrapperRoute(
            identifier = "CheckoutPlacement",
            attributes = attributes,
            embeddedViews = emptyMap(),
            fontTypefaces = null,
            config = null,
            routeKey = "Checkout-42",
        )
        Mockito.verify(rokt).selectPlacements(
            identifier = "CheckoutPlacement",
            attributes = attributes,
            embeddedViews = emptyMap(),
            fontTypefaces = null,
            config = null,
        )
        Mockito.verifyNoMoreInteractions(rokt)
    }
}
