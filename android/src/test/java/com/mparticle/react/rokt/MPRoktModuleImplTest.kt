package com.mparticle.react.rokt

import com.facebook.react.bridge.JavaOnlyArray
import com.facebook.react.bridge.ReactApplicationContext
import com.mparticle.MParticle
import com.mparticle.WrapperSdk
import com.mparticle.react.BuildConfig
import com.mparticle.react.testutils.MockMap
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.mockito.Mockito
import org.mockito.Mockito.mock
import org.mockito.junit.MockitoJUnitRunner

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
}
