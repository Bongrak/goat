//! Removes answer highlight marks (`:hl1[...]`, `:hl2[...]{.warn}`) from text that leaves GOAT's own
//! chat view: channel replies, agent-sent channel messages and phone alert previews.
//!
//! Same rules as `packages/shared/src/markdownAnswerHighlights.ts` (`stripAnswerHighlightsForCopy`):
//! the marked text stays as written (links, bold), fenced, indented and inline code stay untouched,
//! and an unclosed mark ends at the next Markdown block. [strip_settled] is the variant for text that
//! is still being written.

use std::borrow::Cow;

/// `markdown` without highlight marks.
pub fn strip(markdown: &str) -> Cow<'_, str> {
    if !markdown.contains(":hl") {
        return Cow::Borrowed(markdown);
    }
    Cow::Owned(rewrite(markdown, false))
}

/// The start of [strip]'s answer that no later text can change, for a message still being written.
/// It only grows as `partial` grows, so a channel that appends can send each new part once. What
/// could still turn into a mark or into code (`:hl`, an open backtick, `{.wa`) is held back.
pub fn strip_settled(partial: &str) -> Cow<'_, str> {
    // Everything before the first mark is copied as written, open backticks included.
    let Some(first) = partial.find(":hl") else {
        let held = [":h", ":"].iter().find(|t| partial.ends_with(*t));
        return Cow::Borrowed(&partial[..partial.len() - held.map_or(0, |t| t.len())]);
    };
    let settled = rewrite(partial, true);
    if settled.len() < first {
        return Cow::Borrowed(&partial[..first]);
    }
    Cow::Owned(settled)
}

/// What a scan ahead found; `Open` only for text still being written.
enum Ahead<T> {
    Found(T),
    Missing,
    Open,
}

struct Fence {
    mark: u8,
    len: usize,
}

struct Span {
    body_end: usize,
    next: usize,
    closed: bool,
    /// The text ended before the span did.
    open: bool,
}

fn at(s: &[u8], i: usize) -> Option<u8> {
    s.get(i).copied()
}

/// Offset after the line starting at `from`, and whether its newline is there.
fn line_end(s: &[u8], from: usize) -> (usize, bool) {
    match s[from..].iter().position(|b| *b == b'\n') {
        Some(i) => (from + i + 1, true),
        None => (s.len(), false),
    }
}

fn run_end(s: &[u8], from: usize, mark: u8) -> usize {
    from + s[from..].iter().take_while(|b| **b == mark).count()
}

/// Leading spaces (a tab counts as four and ends the count) and the first offset after them.
fn indent(s: &[u8], from: usize) -> (usize, usize) {
    let next = run_end(s, from, b' ');
    let tab = if at(s, next) == Some(b'\t') { 4 } else { 0 };
    (next - from + tab, next)
}

/// The first non-space offset of a line indented too little to be code.
fn block_start(s: &[u8], from: usize) -> Option<usize> {
    let (spaces, next) = indent(s, from);
    (spaces <= 3 && next < s.len()).then_some(next)
}

fn blank_rest(s: &[u8], from: usize) -> bool {
    s[from..]
        .iter()
        .find(|b| !matches!(b, b' ' | b'\t' | b'\r'))
        .is_none_or(|b| *b == b'\n')
}

fn fence_open(s: &[u8], from: usize) -> Option<Fence> {
    let next = block_start(s, from)?;
    let mark = s[next];
    if !matches!(mark, b'`' | b'~') {
        return None;
    }
    let after = run_end(s, next, mark);
    let info = &s[after..line_end(s, after).0];
    (after - next >= 3 && !(mark == b'`' && info.contains(&b'`'))).then_some(Fence {
        mark,
        len: after - next,
    })
}

fn fence_close(s: &[u8], from: usize, fence: &Fence) -> bool {
    block_start(s, from).is_some_and(|next| {
        let after = run_end(s, next, fence.mark);
        after - next >= fence.len && blank_rest(s, after)
    })
}

fn gap(s: &[u8], i: usize) -> bool {
    at(s, i).is_none_or(|b| matches!(b, b' ' | b'\t' | b'\n' | b'\r'))
}

fn list_item(s: &[u8], from: usize) -> bool {
    let Some(next) = block_start(s, from) else {
        return false;
    };
    if matches!(s[next], b'-' | b'*' | b'+') {
        return gap(s, next + 1);
    }
    let digits = s[next..]
        .iter()
        .take(9)
        .take_while(|b| b.is_ascii_digit())
        .count();
    digits > 0 && matches!(at(s, next + digits), Some(b'.' | b')')) && gap(s, next + digits + 1)
}

fn heading(s: &[u8], from: usize) -> bool {
    block_start(s, from).is_some_and(|next| {
        let hashes = s[next..].iter().take(6).take_while(|b| **b == b'#').count();
        hashes > 0 && gap(s, next + hashes)
    })
}

fn rule(s: &[u8], from: usize) -> bool {
    let Some(next) = block_start(s, from) else {
        return false;
    };
    let mark = s[next];
    if !matches!(mark, b'-' | b'*' | b'_') {
        return false;
    }
    let line = &s[next..line_end(s, next).0];
    line.iter().filter(|b| **b == mark).count() >= 3
        && line
            .iter()
            .all(|b| *b == mark || matches!(b, b' ' | b'\t' | b'\r' | b'\n'))
}

/// Whether the line at `from` (right after a newline) starts a new Markdown block.
fn block_boundary(s: &[u8], from: usize) -> bool {
    from < s.len()
        && (blank_rest(s, from)
            || fence_open(s, from).is_some()
            || heading(s, from)
            || block_start(s, from).is_some_and(|i| s[i] == b'>')
            || list_item(s, from)
            || rule(s, from))
}

/// The closing run of exactly `ticks` backticks before a blank line or a fence.
fn closing_ticks(s: &[u8], from: usize, ticks: usize, live: bool) -> Ahead<usize> {
    let mut i = from;
    while i < s.len() {
        match s[i] {
            b'\n' => {
                let next = i + 1;
                if blank_rest(s, next) || fence_open(s, next).is_some() {
                    return if live && !line_end(s, next).1 {
                        Ahead::Open
                    } else {
                        Ahead::Missing
                    };
                }
                i = next;
            }
            b'`' => {
                let end = run_end(s, i, b'`');
                if end - i == ticks {
                    // The run may still grow.
                    return if live && end == s.len() {
                        Ahead::Open
                    } else {
                        Ahead::Found(i)
                    };
                }
                i = end;
            }
            _ => i += 1,
        }
    }
    if live { Ahead::Open } else { Ahead::Missing }
}

/// Offset after the escape at `i` (a backslash and the character it escapes).
fn escape_end(src: &str, i: usize) -> usize {
    match src[i + 1..].chars().next() {
        Some(c) if c != '\n' => i + 1 + c.len_utf8(),
        _ => i + 1,
    }
}

/// `:hl1[` to `:hl9[` at `i`, not after another colon.
fn opener(s: &[u8], i: usize) -> bool {
    s[i..].starts_with(b":hl")
        && matches!(at(s, i + 3), Some(b'1'..=b'9'))
        && at(s, i + 4) == Some(b'[')
        && (i == 0 || s[i - 1] != b':')
}

/// The text ends inside what may become an opener at `i`.
fn opener_cut(s: &[u8], i: usize) -> bool {
    let tail = &s[i..];
    tail.len() < 5
        && (i == 0 || s[i - 1] != b':')
        && tail.iter().zip(b":hl").all(|(have, want)| have == want)
        && tail.get(3).is_none_or(|b| matches!(b, b'1'..=b'9'))
}

fn span(src: &str, body: usize, live: bool) -> Span {
    let s = src.as_bytes();
    let trimmed = |end: usize| {
        if end > body && s[end - 1] == b'\r' {
            end - 1
        } else {
            end
        }
    };
    let open = |end: usize, open: bool| Span {
        body_end: trimmed(end),
        next: trimmed(end),
        closed: false,
        open,
    };
    let mut depth = 1usize;
    let mut i = body;
    while i < s.len() {
        match s[i] {
            b'\n' if block_boundary(s, i + 1) => {
                if live && !line_end(s, i + 1).1 {
                    return open(s.len(), true);
                }
                return open(i, false);
            }
            b'\\' => i = escape_end(src, i),
            b'`' => {
                let end = run_end(s, i, b'`');
                i = match closing_ticks(s, end, end - i, live) {
                    Ahead::Found(close) => close + (end - i),
                    Ahead::Missing => end,
                    // Whether a bracket after this run closes the mark is not known yet.
                    Ahead::Open => return open(i, true),
                };
            }
            b'[' => {
                depth += 1;
                i += 1;
            }
            b']' => {
                depth -= 1;
                if depth == 0 {
                    return Span {
                        body_end: i,
                        next: i + 1,
                        closed: true,
                        open: false,
                    };
                }
                i += 1;
            }
            _ => i += 1,
        }
    }
    open(s.len(), live)
}

/// The end of an optional `{.ok}` / ` {.warning}` right after a closed mark.
fn attribute(s: &[u8], from: usize, live: bool) -> Ahead<usize> {
    let mut i = from;
    if at(s, i) == Some(b' ') {
        i += 1;
    }
    match at(s, i) {
        None if live => return Ahead::Open,
        Some(b'{') => {}
        _ => return Ahead::Missing,
    }
    let brace = i + 1;
    let spaces = |i: usize| {
        i + s[i..]
            .iter()
            .take_while(|b| matches!(b, b' ' | b'\t'))
            .count()
    };
    i = spaces(brace);
    if at(s, i) == Some(b'.') {
        i += 1;
    }
    let name = at(s, i).is_some_and(|b| b.is_ascii_alphabetic());
    i += s[i..]
        .iter()
        .take_while(|b| name && (b.is_ascii_alphanumeric() || matches!(b, b'_' | b'-')))
        .count();
    i = spaces(i);
    if name && at(s, i) == Some(b'}') {
        return Ahead::Found(i + 1);
    }
    if live && !s[brace..].iter().any(|b| matches!(b, b'\n' | b'\r' | b'}')) {
        return Ahead::Open;
    }
    Ahead::Missing
}

/// `src` without marks. With `live`, stops at the first place later text could change.
fn rewrite(src: &str, live: bool) -> String {
    let s = src.as_bytes();
    let mut out = String::with_capacity(src.len());
    let mut i = 0;
    let mut line_start = true;
    let mut after_blank = true;
    let mut in_code = false;
    let mut in_list = false;
    let mut fence: Option<Fence> = None;
    while i < s.len() {
        if line_start {
            let (end, whole) = line_end(s, i);
            if let Some(open) = &fence {
                if fence_close(s, i, open) {
                    fence = None;
                }
                out.push_str(&src[i..end]);
                i = end;
                continue;
            }
            if let Some(open) = fence_open(s, i) {
                if live && !whole && open.mark == b'`' {
                    // A later backtick on this line makes it inline code instead.
                    return out;
                }
                out.push_str(&src[i..end]);
                fence = Some(open);
                in_code = false;
                after_blank = false;
                i = end;
                continue;
            }
            if blank_rest(s, i) {
                out.push_str(&src[i..end]);
                after_blank = true;
                i = end;
                continue;
            }
            let (spaces, _) = indent(s, i);
            if (in_code || (after_blank && !in_list)) && spaces >= 4 {
                out.push_str(&src[i..end]);
                in_code = true;
                after_blank = false;
                i = end;
                continue;
            }
            in_code = false;
            if list_item(s, i) {
                in_list = true;
            } else if after_blank && spaces == 0 {
                in_list = false;
            }
            after_blank = false;
            line_start = false;
        }
        match s[i] {
            b'\n' => {
                out.push('\n');
                i += 1;
                line_start = true;
            }
            b'\\' => {
                if live && i + 1 == s.len() {
                    return out;
                }
                let end = escape_end(src, i);
                out.push_str(&src[i..end]);
                i = end;
            }
            b'`' => {
                let run = run_end(s, i, b'`');
                let end = match closing_ticks(s, run, run - i, live) {
                    Ahead::Found(close) => close + (run - i),
                    Ahead::Missing => run,
                    Ahead::Open => return out,
                };
                out.push_str(&src[i..end]);
                i = end;
            }
            b':' if live && opener_cut(s, i) => return out,
            b':' if opener(s, i) => {
                let body = i + 5;
                let mark = span(src, body, live);
                out.push_str(&rewrite(&src[body..mark.body_end], mark.open));
                if mark.open {
                    return out;
                }
                i = mark.next;
                if mark.closed {
                    match attribute(s, i, live) {
                        Ahead::Found(end) => i = end,
                        Ahead::Missing => {}
                        Ahead::Open => return out,
                    }
                }
            }
            _ => {
                let plain = s[i..]
                    .iter()
                    .position(|b| matches!(b, b'\n' | b'\\' | b'`' | b':'))
                    .map_or(s.len(), |n| i + n.max(1));
                out.push_str(&src[i..plain]);
                i = plain;
            }
        }
    }
    out
}

#[cfg(test)]
#[path = "answer_highlights_tests.rs"]
mod tests;
