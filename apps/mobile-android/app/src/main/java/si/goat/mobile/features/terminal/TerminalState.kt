package si.goat.mobile.features.terminal

import si.goat.mobile.core.TerminalSessionItem
import si.goat.mobile.core.TerminalSnapshot
import si.goat.mobile.core.TerminalStatus

sealed interface TerminalLoadState {
    data object Idle : TerminalLoadState
    data object Loading : TerminalLoadState
    data class Loaded(val snapshot: TerminalSnapshot) : TerminalLoadState
    data class Failed(val message: String) : TerminalLoadState
}

enum class TerminalQuickKey(
    val label: String,
    val sequence: String,
    val contentDescription: String,
) {
    CTRL_C("Ctrl+C", "\u0003", "Send Control C interrupt"),
    TAB("Tab", "\t", "Send Tab"),
    ESCAPE("Esc", "\u001B", "Send Escape"),
    ARROW_UP("↑", "\u001B[A", "Send Arrow Up"),
    ARROW_DOWN("↓", "\u001B[B", "Send Arrow Down"),
    ARROW_LEFT("←", "\u001B[D", "Send Arrow Left"),
    ARROW_RIGHT("→", "\u001B[C", "Send Arrow Right"),
}

/** Encodes ASCII control sequences for the sticky Ctrl modifier key. */
object TerminalControlSequence {
    fun encodeCtrl(ch: Char): String? = when (ch) {
        in 'a'..'z' -> (ch.code - 'a'.code + 1).toChar().toString()
        in 'A'..'Z' -> (ch.code - 'A'.code + 1).toChar().toString()
        '[' -> "\u001B"
        '\\' -> "\u001C"
        ']' -> "\u001D"
        '^' -> "\u001E"
        '_' -> "\u001F"
        else -> null
    }
}

enum class TerminalAnsiColor {
    STANDARD,
    MUTED,
    BLACK,
    RED,
    GREEN,
    YELLOW,
    BLUE,
    MAGENTA,
    CYAN,
    WHITE,
    BRIGHT_WHITE,
}

data class TerminalStyledSpan(
    val text: String,
    val color: TerminalAnsiColor = TerminalAnsiColor.STANDARD,
    val isBold: Boolean = false,
    val isDim: Boolean = false,
    val foregroundRgb: Int? = null,
    val backgroundRgb: Int? = null,
)

/**
 * Parses ANSI/VT100 escape sequences (CSI SGR including 16-color, 256-color `38;5;N`/`48;5;N`,
 * 24-bit truecolor `38;2;R;G;B`/`48;2;R;G;B`, ITU colon subparameters, SGR 22 bold/dim off,
 * CSI K line erase, OSC, DCS/PM/APC, charset designations, bare ESC) and `\r` carriage-return
 * line overwrites into styled monospace spans so raw control bytes never leak to the UI.
 */
object TerminalAnsiParser {
    private data class CellStyle(
        val color: TerminalAnsiColor = TerminalAnsiColor.STANDARD,
        val isBold: Boolean = false,
        val isDim: Boolean = false,
        val foregroundRgb: Int? = null,
        val backgroundRgb: Int? = null,
    )

    private data class StyledCell(
        val ch: Char,
        val style: CellStyle,
    )

    // Standard 16-color xterm table aligned with TerminalPalette dark-canvas readability.
    private val ANSI_16_RGB = intArrayOf(
        0x7A8291, // 0: black (lifted for dark canvas legibility)
        0xF87171, // 1: red
        0x34D399, // 2: green
        0xFBBF24, // 3: yellow
        0x60A5FA, // 4: blue
        0xA78BFA, // 5: magenta
        0x38BDF8, // 6: cyan
        0xECECEC, // 7: white
        0xA3A3A3, // 8: bright black (muted)
        0xFCA5A5, // 9: bright red
        0x6EE7B7, // 10: bright green
        0xFDE047, // 11: bright yellow
        0x93C5FD, // 12: bright blue
        0xC4B5FD, // 13: bright magenta
        0x7DD3FC, // 14: bright cyan
        0xFFFFFF, // 15: bright white
    )

    fun parse(raw: String): List<TerminalStyledSpan> {
        if (!raw.contains('\u001B') && !raw.contains('\r') && !raw.contains('\b')) {
            return listOf(TerminalStyledSpan(raw))
        }

        val completedLines = mutableListOf<List<StyledCell>>()
        var currentLine = mutableListOf<StyledCell>()
        var cursorCol = 0
        var style = CellStyle()
        var i = 0

        fun writeChar(ch: Char) {
            val cell = StyledCell(ch, style)
            if (cursorCol < currentLine.size) {
                currentLine[cursorCol] = cell
            } else {
                while (currentLine.size < cursorCol) {
                    currentLine.add(StyledCell(' ', CellStyle()))
                }
                currentLine.add(cell)
            }
            cursorCol += 1
        }

        while (i < raw.length) {
            val ch = raw[i]
            when {
                ch == '\u001B' -> {
                    i += 1
                    if (i >= raw.length) break
                    val next = raw[i].code
                    when {
                        next == 0x5B -> { // CSI: ESC [
                            i += 1
                            val params = StringBuilder()
                            while (i < raw.length && raw[i].code in 0x30..0x3F) {
                                params.append(raw[i])
                                i += 1
                            }
                            while (i < raw.length && raw[i].code in 0x20..0x2F) {
                                i += 1
                            }
                            if (i < raw.length && raw[i].code in 0x40..0x7E) {
                                when (raw[i]) {
                                    'm' -> style = applySgr(params.toString(), style)
                                    'K' -> {
                                        val mode = params.toString().toIntOrNull() ?: 0
                                        when (mode) {
                                            0 -> if (cursorCol < currentLine.size) {
                                                currentLine.subList(cursorCol, currentLine.size).clear()
                                            }
                                            1 -> {
                                                val limit = minOf(cursorCol + 1, currentLine.size)
                                                for (pos in 0 until limit) {
                                                    currentLine[pos] = StyledCell(' ', CellStyle())
                                                }
                                            }
                                            2 -> {
                                                currentLine.clear()
                                                cursorCol = 0
                                            }
                                        }
                                    }
                                }
                                i += 1
                            }
                        }
                        next == 0x5D -> { // OSC: ESC ] ... BEL or ESC \
                            i += 1
                            while (i < raw.length) {
                                if (raw[i].code == 0x07) {
                                    i += 1
                                    break
                                }
                                if (raw[i] == '\u001B' && i + 1 < raw.length && raw[i + 1] == '\\') {
                                    i += 2
                                    break
                                }
                                i += 1
                            }
                        }
                        next == 0x50 || next == 0x5E || next == 0x5F -> { // DCS / PM / APC ... ESC \
                            i += 1
                            while (i < raw.length) {
                                if (raw[i] == '\u001B' && i + 1 < raw.length && raw[i + 1] == '\\') {
                                    i += 2
                                    break
                                }
                                i += 1
                            }
                        }
                        next == 0x28 || next == 0x29 || next == 0x2A || next == 0x2B -> { // Charset ESC ( B
                            i += 2
                        }
                        next in 0x30..0x7E -> { // 2-byte escape
                            i += 1
                        }
                    }
                }
                ch == '\r' -> {
                    if (i + 1 < raw.length && raw[i + 1] == '\n') {
                        // CRLF: treat as normal newline without discarding prior cells.
                        i += 1
                    } else {
                        cursorCol = 0
                        i += 1
                    }
                }
                ch == '\n' -> {
                    completedLines.add(currentLine)
                    currentLine = mutableListOf()
                    cursorCol = 0
                    i += 1
                }
                ch == '\b' -> {
                    if (cursorCol > 0) cursorCol -= 1
                    i += 1
                }
                else -> {
                    writeChar(ch)
                    i += 1
                }
            }
        }
        completedLines.add(currentLine)

        val spans = mutableListOf<TerminalStyledSpan>()
        var runStyle: CellStyle? = null
        val runText = StringBuilder()

        fun flushRun() {
            val active = runStyle ?: return
            if (runText.isNotEmpty()) {
                spans.add(
                    TerminalStyledSpan(
                        text = runText.toString(),
                        color = active.color,
                        isBold = active.isBold,
                        isDim = active.isDim,
                        foregroundRgb = active.foregroundRgb,
                        backgroundRgb = active.backgroundRgb,
                    ),
                )
                runText.clear()
            }
        }

        fun appendCell(ch: Char, cellStyle: CellStyle) {
            if (runStyle != cellStyle) {
                flushRun()
                runStyle = cellStyle
            }
            runText.append(ch)
        }

        completedLines.forEachIndexed { lineIdx, cells ->
            if (lineIdx > 0) {
                appendCell('\n', CellStyle())
            }
            for (cell in cells) {
                appendCell(cell.ch, cell.style)
            }
        }
        flushRun()

        return if (spans.isEmpty()) listOf(TerminalStyledSpan("")) else spans
    }

    fun stripAnsi(raw: String): String = parse(raw).joinToString("") { it.text }

    private fun applySgr(paramString: String, initial: CellStyle): CellStyle {
        if (paramString.isEmpty()) return CellStyle()
        val tokens = paramString.split(';')
        var state = initial
        var idx = 0

        while (idx < tokens.size) {
            val token = tokens[idx]
            // Handle ITU T.416 colon-separated subparameters (e.g., 38:5:196 or 38:2::255:128:0).
            if (token.contains(':')) {
                val sub = token.split(':')
                val head = sub.firstOrNull()?.toIntOrNull()
                if (head == 38 || head == 48) {
                    val rgb = parseExtendedColorSubparams(sub)
                    if (rgb != null) {
                        state = if (head == 38) {
                            state.copy(color = TerminalAnsiColor.STANDARD, foregroundRgb = rgb)
                        } else {
                            state.copy(backgroundRgb = rgb)
                        }
                    }
                }
                idx += 1
                continue
            }

            val code = if (token.isEmpty()) 0 else token.toIntOrNull()
            if (code == null) {
                idx += 1
                continue
            }

            when (code) {
                0 -> {
                    state = CellStyle()
                    idx += 1
                }
                1 -> {
                    state = state.copy(isBold = true)
                    idx += 1
                }
                2 -> {
                    state = state.copy(isDim = true)
                    idx += 1
                }
                22 -> {
                    state = state.copy(isBold = false, isDim = false)
                    idx += 1
                }
                30 -> {
                    state = state.copy(color = TerminalAnsiColor.BLACK, foregroundRgb = null)
                    idx += 1
                }
                31, 91 -> {
                    state = state.copy(color = TerminalAnsiColor.RED, foregroundRgb = null)
                    idx += 1
                }
                32, 92 -> {
                    state = state.copy(color = TerminalAnsiColor.GREEN, foregroundRgb = null)
                    idx += 1
                }
                33, 93 -> {
                    state = state.copy(color = TerminalAnsiColor.YELLOW, foregroundRgb = null)
                    idx += 1
                }
                34, 94 -> {
                    state = state.copy(color = TerminalAnsiColor.BLUE, foregroundRgb = null)
                    idx += 1
                }
                35, 95 -> {
                    state = state.copy(color = TerminalAnsiColor.MAGENTA, foregroundRgb = null)
                    idx += 1
                }
                36, 96 -> {
                    state = state.copy(color = TerminalAnsiColor.CYAN, foregroundRgb = null)
                    idx += 1
                }
                37 -> {
                    state = state.copy(color = TerminalAnsiColor.WHITE, foregroundRgb = null)
                    idx += 1
                }
                90 -> {
                    state = state.copy(color = TerminalAnsiColor.MUTED, foregroundRgb = null)
                    idx += 1
                }
                97 -> {
                    state = state.copy(color = TerminalAnsiColor.BRIGHT_WHITE, foregroundRgb = null)
                    idx += 1
                }
                39 -> {
                    state = state.copy(color = TerminalAnsiColor.STANDARD, foregroundRgb = null)
                    idx += 1
                }
                in 40..47 -> {
                    state = state.copy(backgroundRgb = ANSI_16_RGB[code - 40])
                    idx += 1
                }
                in 100..107 -> {
                    state = state.copy(backgroundRgb = ANSI_16_RGB[code - 100 + 8])
                    idx += 1
                }
                49 -> {
                    state = state.copy(backgroundRgb = null)
                    idx += 1
                }
                38, 48 -> {
                    val isForeground = code == 38
                    val mode = tokens.getOrNull(idx + 1)?.toIntOrNull()
                    when (mode) {
                        5 -> {
                            val colorIndex = tokens.getOrNull(idx + 2)?.toIntOrNull()
                            if (colorIndex != null) {
                                val rgb = xterm256ToRgb(colorIndex)
                                state = if (isForeground) {
                                    state.copy(color = TerminalAnsiColor.STANDARD, foregroundRgb = rgb)
                                } else {
                                    state.copy(backgroundRgb = rgb)
                                }
                                idx += 3
                            } else {
                                // Truncated 38;5 without index: consume remaining safely.
                                idx = tokens.size
                            }
                        }
                        2 -> {
                            val r = tokens.getOrNull(idx + 2)?.toIntOrNull()
                            val g = tokens.getOrNull(idx + 3)?.toIntOrNull()
                            val b = tokens.getOrNull(idx + 4)?.toIntOrNull()
                            if (r != null && g != null && b != null) {
                                val rgb = packRgb(r, g, b)
                                state = if (isForeground) {
                                    state.copy(color = TerminalAnsiColor.STANDARD, foregroundRgb = rgb)
                                } else {
                                    state.copy(backgroundRgb = rgb)
                                }
                                idx += 5
                            } else {
                                // Truncated 38;2;... without complete RGB: consume remaining safely.
                                idx = tokens.size
                            }
                        }
                        else -> {
                            // Unrecognized extended color mode: skip mode token too if present.
                            idx += if (mode != null) 2 else 1
                        }
                    }
                }
                else -> idx += 1
            }
        }
        return state
    }

    private fun parseExtendedColorSubparams(sub: List<String>): Int? {
        val mode = sub.getOrNull(1)?.toIntOrNull() ?: return null
        return when (mode) {
            5 -> sub.getOrNull(2)?.toIntOrNull()?.let(::xterm256ToRgb)
            2 -> {
                // ITU T.416 allows either 38:2:R:G:B (5 parts) or 38:2:CS:R:G:B (6+ parts).
                val offset = if (sub.size >= 6) 3 else 2
                val r = sub.getOrNull(offset)?.toIntOrNull() ?: return null
                val g = sub.getOrNull(offset + 1)?.toIntOrNull() ?: return null
                val b = sub.getOrNull(offset + 2)?.toIntOrNull() ?: return null
                packRgb(r, g, b)
            }
            else -> null
        }
    }

    fun xterm256ToRgb(index: Int): Int {
        val clamped = index.coerceIn(0, 255)
        if (clamped < 16) return ANSI_16_RGB[clamped]
        if (clamped < 232) {
            val c = clamped - 16
            val rLevel = c / 36
            val gLevel = (c % 36) / 6
            val bLevel = c % 6
            val r = if (rLevel == 0) 0 else 55 + rLevel * 40
            val g = if (gLevel == 0) 0 else 55 + gLevel * 40
            val b = if (bLevel == 0) 0 else 55 + bLevel * 40
            return packRgb(r, g, b)
        }
        val gray = 8 + (clamped - 232) * 10
        return packRgb(gray, gray, gray)
    }

    private fun packRgb(r: Int, g: Int, b: Int): Int =
        (r.coerceIn(0, 255) shl 16) or (g.coerceIn(0, 255) shl 8) or b.coerceIn(0, 255)
}

data class TerminalUiState(
    val commandInput: String = "",
    val pendingKillSessionId: String? = null,
    val loadState: TerminalLoadState = TerminalLoadState.Idle,
    val isSendingInput: Boolean = false,
    val isReconnecting: Boolean = false,
    val ctrlModifierActive: Boolean = false,
    val softWrapEnabled: Boolean = true,
    val scrollToBottomNonce: Long = 0L,
    val bannerMessage: String? = null,
    val bannerIsError: Boolean = false,
) {
    val snapshot: TerminalSnapshot?
        get() = (loadState as? TerminalLoadState.Loaded)?.snapshot

    val sessions: List<TerminalSessionItem>
        get() = snapshot?.sessions ?: emptyList()

    val activeSession: TerminalSessionItem?
        get() {
            val snap = snapshot ?: return null
            val activeId = snap.activeSessionId
            return snap.sessions.firstOrNull { it.sessionId == activeId } ?: snap.sessions.firstOrNull()
        }

    val showsDisconnectedBanner: Boolean
        get() = when (activeSession?.status) {
            TerminalStatus.RECONNECTING,
            TerminalStatus.ERROR,
            TerminalStatus.EXITED,
            TerminalStatus.CLOSED,
            -> true
            else -> false
        }
}
