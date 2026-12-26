package com.useshoal.demo.features.chat

import com.useshoal.demo.core.network.BrowserControlMode
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.nio.ByteBuffer
import java.nio.ByteOrder

class NativeBrowserProtocolTest {
    @Test
    fun `binary frame parser decodes BE header length JSON and JPEG payload`() {
        val header = """{"id":42,"metadata":{"deviceWidth":390,"deviceHeight":740,"pageScaleFactor":2}}""".toByteArray(Charsets.UTF_8)
        val jpeg = byteArrayOf(0xFF.toByte(), 0xD8.toByte(), 0x01, 0x02, 0xFF.toByte(), 0xD9.toByte())
        val buf = ByteBuffer.allocate(4 + header.size + jpeg.size).order(ByteOrder.BIG_ENDIAN)
        buf.putInt(header.size)
        buf.put(header)
        buf.put(jpeg)

        val parsed = NativeBrowserBinaryFrame.parse(buf.array())
        assertNotNull(parsed)
        assertEquals(NativeBrowserFrameID.IntId(42), parsed!!.header.id)
        assertEquals(390.0, parsed.header.metadata.deviceWidth, 0.001)
        assertArrayEquals(jpeg, parsed.jpegBytes)

        assertNull(NativeBrowserBinaryFrame.parse(byteArrayOf(0, 0, 0, 10)))
    }

    @Test
    fun `server event parser decodes hello control tabs and error`() {
        val hello = NativeBrowserServerEvent.parse(
            """{"type":"hello","who":"karthik","mode":"control","viewport":{"width":390,"height":740,"mobile":true}}"""
        ) as NativeBrowserServerEvent.Hello
        assertEquals(BrowserControlMode.CONTROL, hello.mode)

        val tabsEvt = NativeBrowserServerEvent.parse(
            """{"type":"tabs","active":"t2","tabs":[{"target_id":"t1","title":"One","url":"https://one.com"},{"target_id":"t2","title":"Two","url":"https://www.two.com"}]}"""
        ) as NativeBrowserServerEvent.Tabs
        assertEquals(2, tabsEvt.tabs.size)
        assertEquals(false, tabsEvt.tabs[0].isActive)
        assertEquals(true, tabsEvt.tabs[1].isActive)
        assertEquals("two.com", tabsEvt.tabs[1].displayHost)
    }

    @Test
    fun `socket URL builder handles explicit token and fragment fallback`() {
        val built = NativeBrowserSocketURLBuilder.build(
            socketUrl = "wss://dev.useshoal.com/live/view",
            pageUrl = null,
            token = "tok_123",
            target = "tab_2"
        )
        assertNotNull(built)
        assertTrue(built!!.contains("token=tok_123"))
        assertTrue(built.contains("target=tab_2"))

        val derived = NativeBrowserSocketURLBuilder.build(
            socketUrl = null,
            pageUrl = "https://dev.useshoal.com/live/embed#t=frag_tok",
            token = null
        )
        assertNotNull(derived)
        assertTrue(derived!!.startsWith("wss://dev.useshoal.com/live/view?"))
        assertTrue(derived.contains("token=frag_tok"))
    }

    @Test
    fun `coordinate mapper fits aspect ratio and clamps bounds`() {
        val center = NativeBrowserCoordinateMapper.mapToViewport(195f, 370f, 390f, 740f, 390.0, 740.0)
        assertNotNull(center)
        assertEquals(195.0, center!!.first, 0.5)
        assertEquals(370.0, center.second, 0.5)

        val clamped = NativeBrowserCoordinateMapper.mapToViewport(-50f, 9999f, 390f, 740f, 390.0, 740.0)
        assertEquals(0.0, clamped!!.first, 0.001)
        assertEquals(740.0, clamped.second, 0.001)
    }
}
