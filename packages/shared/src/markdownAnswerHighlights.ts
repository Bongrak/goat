import {
  MAX_CONCLUSION_HIGHLIGHTS,
  resolveHighlightTone,
  type AnswerHighlightLevel,
  type AnswerHighlightTone,
} from "./markdownAnswerHighlightsPlugin.ts";

export {
  rehypeAnswerHighlightLead,
  remarkAnswerHighlights,
  type AnswerHighlightLevel,
  type AnswerHighlightTone,
} from "./markdownAnswerHighlightsPlugin.ts";

const COLON = 58;
const LOWER_H = 104;
const LOWER_L = 108;
const DIGIT_1 = 49;
const DIGIT_2 = 50;
const DIGIT_9 = 57;
const OPEN_BRACKET = 91;
const BACKSLASH = 92;
const CLOSE_BRACKET = 93;
const BACKTICK = 96;
const OPEN_BRACE = 123;
const CLOSE_BRACE = 125;
const PERIOD = 46;

function isHorizontalSpace(code: number): boolean {
  return code === 32 || code === 9;
}

function isAsciiLetter(code: number): boolean {
  return (code >= 65 && code <= 90) || (code >= 97 && code <= 122);
}

function isAsciiDigit(code: number): boolean {
  return code >= 48 && code <= 57;
}

function isAttrNameChar(code: number): boolean {
  return isAsciiLetter(code) || isAsciiDigit(code) || code === 95 || code === 45;
}

function lineEndOffset(source: string, from: number): number {
  const nl = source.indexOf("\n", from);
  return nl === -1 ? source.length : nl + 1;
}

function countIndent(source: string, lineStart: number): { readonly spaces: number; readonly next: number; readonly hasTab: boolean } {
  let i = lineStart;
  let spaces = 0;
  while (i < source.length) {
    const ch = source.charCodeAt(i);
    if (ch === 32) {
      spaces += 1;
      i += 1;
    } else if (ch === 9) {
      return { spaces: spaces + 4, next: i, hasTab: true };
    } else {
      break;
    }
  }
  return { spaces, next: i, hasTab: false };
}

function isBlankLineAt(source: string, lineStart: number): boolean {
  let i = lineStart;
  while (i < source.length) {
    const ch = source.charCodeAt(i);
    if (ch === 32 || ch === 9 || ch === 13) {
      i += 1;
      continue;
    }
    return ch === 10;
  }
  return true;
}

interface FenceInfo {
  readonly char: "`" | "~";
  readonly len: number;
}

function matchFenceOpen(source: string, lineStart: number): FenceInfo | null {
  const { spaces, next, hasTab } = countIndent(source, lineStart);
  if (hasTab || spaces > 3 || next >= source.length) return null;
  const ch = source.charAt(next);
  if (ch !== "`" && ch !== "~") return null;
  let i = next;
  while (i < source.length && source.charAt(i) === ch) i += 1;
  const len = i - next;
  if (len < 3) return null;
  const end = lineEndOffset(source, i);
  if (ch === "`") {
    for (let j = i; j < end; j += 1) {
      if (source.charAt(j) === "`") return null;
    }
  }
  return { char: ch, len };
}

function matchFenceClose(source: string, lineStart: number, fence: FenceInfo): boolean {
  const { spaces, next, hasTab } = countIndent(source, lineStart);
  if (hasTab || spaces > 3 || next >= source.length) return false;
  if (source.charAt(next) !== fence.char) return false;
  let i = next;
  while (i < source.length && source.charAt(i) === fence.char) i += 1;
  if (i - next < fence.len) return false;
  while (i < source.length) {
    const ch = source.charCodeAt(i);
    if (ch === 32 || ch === 9 || ch === 13) {
      i += 1;
      continue;
    }
    return ch === 10;
  }
  return true;
}

function isListItemLine(source: string, lineStart: number): boolean {
  const { spaces, next, hasTab } = countIndent(source, lineStart);
  if (hasTab || spaces > 3 || next >= source.length) return false;
  const ch = source.charAt(next);
  if (ch === "-" || ch === "*" || ch === "+") {
    const after = source.charCodeAt(next + 1);
    return Number.isNaN(after) || after === 32 || after === 9 || after === 10 || after === 13;
  }
  if (isAsciiDigit(source.charCodeAt(next))) {
    let i = next;
    while (i < source.length && i - next < 9 && isAsciiDigit(source.charCodeAt(i))) i += 1;
    const delim = source.charAt(i);
    if (delim === "." || delim === ")") {
      const after = source.charCodeAt(i + 1);
      return Number.isNaN(after) || after === 32 || after === 9 || after === 10 || after === 13;
    }
  }
  return false;
}

function isAtxHeadingLine(source: string, lineStart: number): boolean {
  const { spaces, next, hasTab } = countIndent(source, lineStart);
  if (hasTab || spaces > 3 || next >= source.length) return false;
  let i = next;
  while (i < source.length && i - next < 6 && source.charAt(i) === "#") i += 1;
  if (i === next) return false;
  const after = source.charCodeAt(i);
  return Number.isNaN(after) || after === 32 || after === 9 || after === 10 || after === 13;
}

function isBlockquoteLine(source: string, lineStart: number): boolean {
  const { spaces, next, hasTab } = countIndent(source, lineStart);
  return !hasTab && spaces <= 3 && source.charAt(next) === ">";
}

function isThematicBreakLine(source: string, lineStart: number): boolean {
  const { spaces, next, hasTab } = countIndent(source, lineStart);
  if (hasTab || spaces > 3 || next >= source.length) return false;
  const marker = source.charAt(next);
  if (marker !== "-" && marker !== "*" && marker !== "_") return false;
  let count = 0;
  let i = next;
  while (i < source.length) {
    const ch = source.charAt(i);
    if (ch === marker) {
      count += 1;
      i += 1;
    } else if (ch === " " || ch === "\t" || ch === "\r") {
      i += 1;
    } else if (ch === "\n") {
      break;
    } else {
      return false;
    }
  }
  return count >= 3;
}

/** True when the line starting at `nextLineStart` (right after `\n`) begins a new Markdown block. */
function isBlockBoundaryAt(source: string, nextLineStart: number): boolean {
  if (nextLineStart >= source.length) return false;
  if (isBlankLineAt(source, nextLineStart)) return true;
  if (matchFenceOpen(source, nextLineStart) !== null) return true;
  if (isAtxHeadingLine(source, nextLineStart)) return true;
  if (isBlockquoteLine(source, nextLineStart)) return true;
  if (isListItemLine(source, nextLineStart)) return true;
  if (isThematicBreakLine(source, nextLineStart)) return true;
  return false;
}

/** Finds the closing backtick run of exact length `ticks` before a blank line or fence opener. */
function findClosingBackticks(source: string, from: number, ticks: number): number {
  let i = from;
  while (i < source.length) {
    const ch = source.charCodeAt(i);
    if (ch === 10) {
      if (isBlankLineAt(source, i + 1) || matchFenceOpen(source, i + 1) !== null) return -1;
      i += 1;
      continue;
    }
    if (ch === BACKTICK) {
      let runEnd = i;
      while (runEnd < source.length && source.charCodeAt(runEnd) === BACKTICK) runEnd += 1;
      if (runEnd - i === ticks) return i;
      i = runEnd;
      continue;
    }
    i += 1;
  }
  return -1;
}

/** Matches `:hl1[`..`:hl9[` at `index` (not preceded by `:`). Levels 4..9 clamp to 3. */
function matchHighlightOpener(source: string, index: number): 0 | AnswerHighlightLevel {
  if (index + 4 >= source.length) return 0;
  if (source.charCodeAt(index) !== COLON) return 0;
  if (index > 0 && source.charCodeAt(index - 1) === COLON) return 0;
  if (source.charCodeAt(index + 1) !== LOWER_H || source.charCodeAt(index + 2) !== LOWER_L) return 0;
  const levelCode = source.charCodeAt(index + 3);
  if (levelCode < DIGIT_1 || levelCode > DIGIT_9) return 0;
  if (source.charCodeAt(index + 4) !== OPEN_BRACKET) return 0;
  if (levelCode === DIGIT_1) return 1;
  if (levelCode === DIGIT_2) return 2;
  return 3;
}

/** Parses an optional trailing `{.ok}` / ` {.warning}` attribute, or holds back an unfinished `{...` while streaming. */
function parseOptionalHighlightAttribute(
  source: string,
  from: number,
  streaming: boolean,
): { readonly nextIndex: number; readonly tone: AnswerHighlightTone } {
  let i = from;
  if (i < source.length && source.charCodeAt(i) === 32) i += 1;
  if (i >= source.length || source.charCodeAt(i) !== OPEN_BRACE) {
    return { nextIndex: from, tone: "key" };
  }
  let j = i + 1;
  while (j < source.length && isHorizontalSpace(source.charCodeAt(j))) j += 1;
  if (j < source.length && source.charCodeAt(j) === PERIOD) j += 1;
  const nameStart = j;
  if (j < source.length && isAsciiLetter(source.charCodeAt(j))) {
    j += 1;
    while (j < source.length && isAttrNameChar(source.charCodeAt(j))) j += 1;
  }
  const nameEnd = j;
  while (j < source.length && isHorizontalSpace(source.charCodeAt(j))) j += 1;
  if (nameEnd > nameStart && j < source.length && source.charCodeAt(j) === CLOSE_BRACE) {
    return {
      nextIndex: j + 1,
      tone: resolveHighlightTone(source.slice(nameStart, nameEnd)),
    };
  }
  if (streaming) {
    let k = i + 1;
    while (k < source.length) {
      const ch = source.charCodeAt(k);
      if (ch === 10 || ch === 13 || ch === CLOSE_BRACE) break;
      k += 1;
    }
    if (k === source.length) return { nextIndex: source.length, tone: "key" };
  }
  return { nextIndex: from, tone: "key" };
}

/** Trims a partial `:`, `:h`, `:hl`, or `:hl1..9` opener at the end of a streaming plain-text buffer. */
function trimTrailingPartialOpener(text: string): string {
  const len = text.length;
  if (len === 0) return text;
  const maxCheck = Math.min(4, len);
  for (let suffixLen = maxCheck; suffixLen >= 1; suffixLen -= 1) {
    const start = len - suffixLen;
    if (text.charCodeAt(start) !== COLON) continue;
    if (start > 0 && text.charCodeAt(start - 1) === COLON) continue;
    const tail = text.slice(start);
    if (tail === ":" || tail === ":h" || tail === ":hl") {
      return text.slice(0, start);
    }
    if (tail.length === 4 && tail.startsWith(":hl")) {
      const d = tail.charCodeAt(3);
      if (d >= DIGIT_1 && d <= DIGIT_9) return text.slice(0, start);
    }
  }
  return text;
}

/**
 * Escapes any unbalanced `[` (outside closed inline code and escapes) and an odd trailing `\`
 * so a synthetically closed `:hl1[...]` always closes cleanly in the micromark tokenizer.
 */
function escapeForSyntheticClose(inner: string): string {
  const openPositions: number[] = [];
  let i = 0;
  while (i < inner.length) {
    const ch = inner.charCodeAt(i);
    if (ch === BACKSLASH) {
      i += i + 1 < inner.length && inner.charCodeAt(i + 1) !== 10 ? 2 : 1;
      continue;
    }
    if (ch === BACKTICK) {
      let runEnd = i;
      while (runEnd < inner.length && inner.charCodeAt(runEnd) === BACKTICK) runEnd += 1;
      const ticks = runEnd - i;
      const close = findClosingBackticks(inner, runEnd, ticks);
      if (close !== -1) {
        i = close + ticks;
        continue;
      }
      i = runEnd;
      continue;
    }
    if (ch === OPEN_BRACKET) {
      openPositions.push(i);
    } else if (ch === CLOSE_BRACKET) {
      if (openPositions.length > 0) openPositions.pop();
    }
    i += 1;
  }

  let result = inner;
  if (openPositions.length > 0) {
    const chunks: string[] = [];
    let cursor = 0;
    for (const pos of openPositions) {
      chunks.push(inner.slice(cursor, pos), "\\[");
      cursor = pos + 1;
    }
    chunks.push(inner.slice(cursor));
    result = chunks.join("");
  }

  let trailingSlashes = 0;
  for (let k = result.length - 1; k >= 0 && result.charCodeAt(k) === BACKSLASH; k -= 1) {
    trailingSlashes += 1;
  }
  if (trailingSlashes % 2 === 1) {
    result += "\\";
  }
  return result;
}

function scanHighlightSpan(
  source: string,
  bodyStart: number,
): { readonly bodyEnd: number; readonly nextIndex: number; readonly closed: boolean } {
  let depth = 1;
  let k = bodyStart;
  while (k < source.length && depth > 0) {
    const ch = source.charCodeAt(k);
    if (ch === 10) {
      if (isBlockBoundaryAt(source, k + 1)) {
        const bodyEnd = k > bodyStart && source.charCodeAt(k - 1) === 13 ? k - 1 : k;
        return { bodyEnd, nextIndex: bodyEnd, closed: false };
      }
      k += 1;
      continue;
    }
    if (ch === BACKSLASH) {
      k += k + 1 < source.length && source.charCodeAt(k + 1) !== 10 ? 2 : 1;
      continue;
    }
    if (ch === BACKTICK) {
      let runEnd = k;
      while (runEnd < source.length && source.charCodeAt(runEnd) === BACKTICK) runEnd += 1;
      const ticks = runEnd - k;
      const close = findClosingBackticks(source, runEnd, ticks);
      if (close !== -1) {
        k = close + ticks;
        continue;
      }
      k = runEnd;
      continue;
    }
    if (ch === OPEN_BRACKET) {
      depth += 1;
      k += 1;
      continue;
    }
    if (ch === CLOSE_BRACKET) {
      depth -= 1;
      if (depth === 0) {
        return { bodyEnd: k, nextIndex: k + 1, closed: true };
      }
      k += 1;
      continue;
    }
    k += 1;
  }
  const bodyEnd = k > bodyStart && source.charCodeAt(k - 1) === 13 ? k - 1 : k;
  return { bodyEnd, nextIndex: k, closed: false };
}

function rewriteHighlights(
  source: string,
  mode: "normalize" | "strip",
  streaming: boolean,
): string {
  const parts: string[] = [];
  const plainParts: string[] = [];
  const flushPlain = () => {
    if (plainParts.length > 0) {
      parts.push(plainParts.join(""));
      plainParts.length = 0;
    }
  };

  let i = 0;
  let atLineStart = true;
  let afterBlankLine = true;
  let inIndentedCode = false;
  let inList = false;
  let fence: FenceInfo | null = null;
  let hl1Count = 0;

  while (i < source.length) {
    if (atLineStart) {
      if (fence !== null) {
        const end = lineEndOffset(source, i);
        const closes = matchFenceClose(source, i, fence);
        flushPlain();
        parts.push(source.slice(i, end));
        if (closes) fence = null;
        i = end;
        continue;
      }

      const openedFence = matchFenceOpen(source, i);
      if (openedFence !== null) {
        const end = lineEndOffset(source, i);
        flushPlain();
        parts.push(source.slice(i, end));
        fence = openedFence;
        inIndentedCode = false;
        afterBlankLine = false;
        i = end;
        continue;
      }

      if (isBlankLineAt(source, i)) {
        const end = lineEndOffset(source, i);
        plainParts.push(source.slice(i, end));
        afterBlankLine = true;
        i = end;
        continue;
      }

      const { spaces, hasTab } = countIndent(source, i);
      if ((inIndentedCode || (afterBlankLine && !inList)) && (spaces >= 4 || hasTab)) {
        const end = lineEndOffset(source, i);
        flushPlain();
        parts.push(source.slice(i, end));
        inIndentedCode = true;
        afterBlankLine = false;
        i = end;
        continue;
      }

      inIndentedCode = false;
      if (isListItemLine(source, i)) {
        inList = true;
      } else if (afterBlankLine && spaces === 0) {
        inList = false;
      }
      afterBlankLine = false;
      atLineStart = false;
    }

    const ch = source.charCodeAt(i);
    if (ch === 10) {
      plainParts.push("\n");
      i += 1;
      atLineStart = true;
      continue;
    }

    if (ch === BACKSLASH) {
      flushPlain();
      const next = i + 1 < source.length && source.charCodeAt(i + 1) !== 10 ? i + 2 : i + 1;
      parts.push(source.slice(i, next));
      i = next;
      continue;
    }

    if (ch === BACKTICK) {
      let runEnd = i;
      while (runEnd < source.length && source.charCodeAt(runEnd) === BACKTICK) runEnd += 1;
      const ticks = runEnd - i;
      const close = findClosingBackticks(source, runEnd, ticks);
      if (close !== -1) {
        flushPlain();
        parts.push(source.slice(i, close + ticks));
        i = close + ticks;
        continue;
      }
      if (streaming) {
        // Inside an unclosed inline code span at streaming tail: copy verbatim up to block boundary or EOF.
        let end = runEnd;
        while (end < source.length) {
          if (source.charCodeAt(end) === 10 && isBlockBoundaryAt(source, end + 1)) break;
          end += 1;
        }
        flushPlain();
        parts.push(source.slice(i, end));
        i = end;
        continue;
      }
      flushPlain();
      parts.push(source.slice(i, runEnd));
      i = runEnd;
      continue;
    }

    const level = matchHighlightOpener(source, i);
    if (level !== 0) {
      const span = scanHighlightSpan(source, i + 5);
      const attr = span.closed
        ? parseOptionalHighlightAttribute(source, span.nextIndex, streaming)
        : { nextIndex: span.nextIndex, tone: "key" as AnswerHighlightTone };
      const nextIndex = attr.nextIndex;
      const rawInner = source.slice(i + 5, span.bodyEnd);
      const holdBackInnerTail = streaming && !span.closed && nextIndex === source.length;
      const cleanInner = rewriteHighlights(rawInner, "strip", holdBackInnerTail);

      flushPlain();
      if (mode === "normalize") {
        if (cleanInner.length > 0) {
          let effectiveLevel: AnswerHighlightLevel = level;
          let effectiveTone: AnswerHighlightTone = attr.tone;
          if (level === 1) {
            if (hl1Count < MAX_CONCLUSION_HIGHLIGHTS) {
              hl1Count += 1;
              effectiveLevel = 1;
              effectiveTone = "key";
            } else {
              effectiveLevel = 2;
              effectiveTone = "key";
            }
          }
          const body = span.closed ? cleanInner : escapeForSyntheticClose(cleanInner);
          const toneSuffix =
            effectiveLevel > 1 && effectiveTone !== "key" ? `{.${effectiveTone}}` : "";
          parts.push(`:hl${effectiveLevel}[${body}]${toneSuffix}`);
        }
      } else {
        parts.push(cleanInner);
      }
      i = nextIndex;
      continue;
    }

    plainParts.push(source.charAt(i));
    i += 1;
  }

  if (streaming && fence === null && !inIndentedCode && plainParts.length > 0) {
    const trimmed = trimTrailingPartialOpener(plainParts.join(""));
    plainParts.length = 0;
    if (trimmed.length > 0) parts.push(trimmed);
  } else {
    flushPlain();
  }
  return parts.join("");
}

/**
 * Normalizes `:hl1[...]` / `:hl2[...]` / `:hl3[...]` (and `:hl4+` -> level 3) spans before block splitting:
 * - Keeps at most 2 `:hl1[...]` spans per message (3rd+ demote to level 2 key)
 * - Normalizes level 2/3 tone attributes (`{.ok}`, `{.warn}`, aliases like `{.warning}`/`{.caution}`/`{.success}`)
 * - Closes unclosed `:hl1..3[` at block boundary or streaming EOF so raw markers never flash
 * - Holds back trailing partial openers (`:`, `:h`, `:hl`, `:hl1..9`) and partial attributes (`{.wa`) while `streaming`
 * - Preserves fenced code blocks, indented code blocks, and inline code spans verbatim
 */
export function normalizeAnswerHighlights(
  markdown: string,
  options?: { readonly streaming?: boolean | undefined },
): string {
  const streaming = options?.streaming === true;
  if (!streaming && !markdown.includes(":hl")) return markdown;
  if (streaming && !markdown.includes(":")) return markdown;
  return rewriteHighlights(markdown, "normalize", streaming);
}

/** Removes `:hl1..9[...]` directive wrappers (and optional `{...}` attributes) for clipboard copy and plain-text consumers. */
export function stripAnswerHighlightsForCopy(markdown: string): string {
  if (!markdown.includes(":hl")) return markdown;
  return rewriteHighlights(markdown, "strip", false);
}
