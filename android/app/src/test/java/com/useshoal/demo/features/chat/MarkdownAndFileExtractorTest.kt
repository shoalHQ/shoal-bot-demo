package com.useshoal.demo.features.chat

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class MarkdownAndFileExtractorTest {
    @Test
    fun `markdown parser handles heading table code block list and paragraph`() {
        val md = """
            # Report
            Summary line here.

            | Name | Role |
            | --- | --- |
            | Alice | Founder |
            | Bob | Engineer |

            - First item
            - Second item

            ```kotlin
            println("hi")
            ```
        """.trimIndent()

        val blocks = MarkdownParser.parse(md)
        assertTrue(blocks[0] is MarkdownBlock.Heading)
        assertTrue(blocks[1] is MarkdownBlock.Paragraph)
        val table = blocks[2] as MarkdownBlock.Table
        assertEquals(listOf("Name", "Role"), table.headers)
        assertEquals(2, table.rows.size)
        assertTrue(blocks[3] is MarkdownBlock.BulletList)
        val code = blocks[4] as MarkdownBlock.CodeBlock
        assertEquals("kotlin", code.language)
        assertEquals("""println("hi")""", code.code)
    }

    @Test
    fun `file extractor finds data paths and rejects traversal`() {
        val text = "Saved report to `/data/reports/summary.pdf` and screenshot `/data/shot.png`. Ignored `/data/../secret.txt`."
        val files = MessageFileExtractor.extract(text)
        assertEquals(2, files.size)
        assertTrue(files[0].isPdf)
        assertTrue(files[1].isImage)
        assertFalse(files.any { it.path.contains("..") })
    }

    @Test
    fun `browser control detector triggers on login prompt when browser running`() {
        val msg = ChatMessage(role = MessageRole.ASSISTANT, text = "Please sign in to LinkedIn in the browser to continue.")
        assertTrue(BrowserControlPromptDetector.needsHumanBrowserControl(msg, isLatestAssistant = true, isBrowserRunning = true))
        val normal = ChatMessage(role = MessageRole.ASSISTANT, text = "Done! I saved 149 contacts.")
        assertFalse(BrowserControlPromptDetector.needsHumanBrowserControl(normal, isLatestAssistant = true, isBrowserRunning = true))
    }
}
