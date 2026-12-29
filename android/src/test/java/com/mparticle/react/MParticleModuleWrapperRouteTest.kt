package com.mparticle.react

import android.app.Activity
import com.facebook.react.bridge.ReactApplicationContext
import com.facebook.react.bridge.UiThreadUtil
import com.mparticle.MParticle
import com.mparticle.react.testutils.MockMap
import org.junit.Assert.assertEquals
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.mockito.Mockito
import org.mockito.junit.MockitoJUnitRunner
import org.mockito.stubbing.Answer

@RunWith(MockitoJUnitRunner::class)
class MParticleModuleWrapperRouteTest {
    private lateinit var mParticle: MParticle
    private lateinit var internal: MParticle.Internal
    private lateinit var reactContext: ReactApplicationContext
    private lateinit var module: MParticleModule

    @Before
    fun before() {
        mParticle = Mockito.mock(MParticle::class.java)
        internal = Mockito.mock(MParticle.Internal::class.java)
        Mockito.lenient().`when`(mParticle.Internal()).thenReturn(internal)
        MParticle.setInstance(mParticle)
        reactContext = Mockito.mock(ReactApplicationContext::class.java)
        module = MParticleModule(reactContext)
    }

    private fun mockUiThread(captured: MutableList<Runnable>): Answer<Any?> =
        Answer { invocation ->
            if (invocation.method.name == "runOnUiThread" && invocation.arguments.size == 1) {
                captured.add(invocation.arguments[0] as Runnable)
                null
            } else {
                Mockito.RETURNS_DEFAULTS.answer(invocation)
            }
        }

    @Test
    fun `reportWrapperRoute dispatches normalized route on UI thread`() {
        val activity = Mockito.mock(Activity::class.java)
        Mockito.`when`(reactContext.currentActivity).thenReturn(activity)
        val captured = mutableListOf<Runnable>()

        Mockito.mockStatic(UiThreadUtil::class.java, mockUiThread(captured)).use {
            module.reportWrapperRoute(
                "Checkout",
                "Checkout-42",
                MockMap(mapOf("step" to 1, "empty" to null)),
            )

            assertEquals(1, captured.size)
            captured.single().run()
        }

        Mockito.verify(internal).reportWrapperRoute(
            "Checkout",
            "Checkout-42",
            mapOf("step" to "1", "empty" to ""),
            activity,
        )
    }

    @Test
    fun `reportWrapperRoute normalizes blank routeKey to null`() {
        val activity = Mockito.mock(Activity::class.java)
        Mockito.`when`(reactContext.currentActivity).thenReturn(activity)
        val captured = mutableListOf<Runnable>()

        Mockito.mockStatic(UiThreadUtil::class.java, mockUiThread(captured)).use {
            module.reportWrapperRoute("Checkout", "   ", null)

            assertEquals(1, captured.size)
            captured.single().run()
        }

        Mockito.verify(internal).reportWrapperRoute("Checkout", null, null, activity)
    }

    @Test
    fun `reportWrapperRoute skips blank screenName and null currentActivity`() {
        val captured = mutableListOf<Runnable>()

        Mockito.mockStatic(UiThreadUtil::class.java, mockUiThread(captured)).use { uiThreadMock ->
            module.reportWrapperRoute("   ", "Route-1", null)
            uiThreadMock.verifyNoInteractions()

            Mockito.`when`(reactContext.currentActivity).thenReturn(null)
            module.reportWrapperRoute("Checkout", "Route-2", null)
            assertEquals(1, captured.size)
            captured.single().run()
        }

        Mockito.verifyNoInteractions(internal)
    }

    @Test
    fun `invalidate invokes clearWrapperRouteState only for hosts reported by this module`() {
        val firstHost = Mockito.mock(Activity::class.java)
        val unrelatedHost = Mockito.mock(Activity::class.java)
        Mockito.`when`(reactContext.currentActivity).thenReturn(firstHost)
        val captured = mutableListOf<Runnable>()
        val clearedHosts = mutableListOf<Activity?>()
        module.clearWrapperRouteStateInvoker = { _, host ->
            clearedHosts.add(host)
            true
        }

        Mockito.mockStatic(UiThreadUtil::class.java, mockUiThread(captured)).use {
            module.reportWrapperRoute("Page1", "route-1", null)
            captured.single().run()
            captured.clear()

            Mockito.lenient().`when`(reactContext.currentActivity).thenReturn(unrelatedHost)
            module.invalidate()
            assertEquals(1, captured.size)
            captured.single().run()
        }

        assertEquals(listOf<Activity?>(firstHost), clearedHosts)
        Mockito.verify(internal).reportWrapperRoute("Page1", "route-1", null, firstHost)
        Mockito.verifyNoMoreInteractions(internal)
    }

    @Test
    fun `onHostDestroy clears reported host once and later invalidate does not clear again`() {
        val activity = Mockito.mock(Activity::class.java)
        Mockito.`when`(reactContext.currentActivity).thenReturn(activity)
        val captured = mutableListOf<Runnable>()
        val clearedHosts = mutableListOf<Activity?>()
        module.clearWrapperRouteStateInvoker = { _, host ->
            clearedHosts.add(host)
            true
        }

        Mockito.mockStatic(UiThreadUtil::class.java, mockUiThread(captured)).use {
            module.reportWrapperRoute("Page1", "route-1", null)
            captured.single().run()
            captured.clear()

            module.onHostDestroy()
            assertEquals(0, captured.size)
            assertEquals(listOf<Activity?>(activity), clearedHosts)

            module.invalidate()
            assertEquals(0, captured.size)
        }

        assertEquals(listOf<Activity?>(activity), clearedHosts)
        Mockito.verify(reactContext).addLifecycleEventListener(module)
        Mockito.verify(reactContext).removeLifecycleEventListener(module)
        Mockito.verify(internal).reportWrapperRoute("Page1", "route-1", null, activity)
        Mockito.verifyNoMoreInteractions(internal)
    }

    @Test
    fun `invalidate handles older core without clearWrapperRouteState without blank route reports`() {
        val activity = Mockito.mock(Activity::class.java)
        Mockito.`when`(reactContext.currentActivity).thenReturn(activity)
        val captured = mutableListOf<Runnable>()
        val attemptedHosts = mutableListOf<Activity?>()
        module.clearWrapperRouteStateInvoker = { _, host ->
            attemptedHosts.add(host)
            false
        }

        Mockito.mockStatic(UiThreadUtil::class.java, mockUiThread(captured)).use {
            module.reportWrapperRoute("Page1", "route-1", null)
            captured.single().run()
            captured.clear()

            module.invalidate()
            assertEquals(1, captured.size)
            captured.single().run()
        }

        assertEquals(listOf<Activity?>(activity), attemptedHosts)
        Mockito.verify(internal).reportWrapperRoute("Page1", "route-1", null, activity)
        Mockito.verifyNoMoreInteractions(internal)
    }

    @Test
    fun `invalidate drops queued wrapper route report and ignores unrelated currentActivity`() {
        val activity = Mockito.mock(Activity::class.java)
        val otherActivity = Mockito.mock(Activity::class.java)
        Mockito.lenient().`when`(reactContext.currentActivity).thenReturn(activity)
        val captured = mutableListOf<Runnable>()
        val clearedHosts = mutableListOf<Activity?>()
        module.clearWrapperRouteStateInvoker = { _, host ->
            clearedHosts.add(host)
            true
        }

        Mockito.mockStatic(UiThreadUtil::class.java, mockUiThread(captured)).use {
            module.reportWrapperRoute("Page1", "route-1", null)
            assertEquals(1, captured.size)

            Mockito.lenient().`when`(reactContext.currentActivity).thenReturn(otherActivity)
            module.invalidate()
            assertEquals(1, captured.size)

            captured.single().run()
            module.reportWrapperRoute("Page2", "route-2", null)
            assertEquals(1, captured.size)
        }

        assertEquals(emptyList<Activity?>(), clearedHosts)
        Mockito.verifyNoInteractions(internal)
    }
}
