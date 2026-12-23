import { markdownLineEnding } from "micromark-util-character";
import type { Code, Construct, Extension, State, Token, Tokenizer } from "micromark-util-types";
import type { Processor } from "unified";

export type AnswerHighlightLevel = 1 | 2 | 3;
export type AnswerHighlightTone = "key" | "ok" | "warn";

export const MAX_CONCLUSION_HIGHLIGHTS = 2;

const COLON = 58;
const LOWER_H = 104;
const LOWER_L = 108;
const DIGIT_1 = 49;
const DIGIT_3 = 51;
const OPEN_BRACKET = 91;
const BACKSLASH = 92;
const CLOSE_BRACKET = 93;
const BACKTICK = 96;
const OPEN_BRACE = 123;
const CLOSE_BRACE = 125;
const PERIOD = 46;

const HIGHLIGHT_TONE_ALIASES: Readonly<Record<string, AnswerHighlightTone>> = {
  key: "key",
  ok: "ok",
  good: "ok",
  success: "ok",
  warn: "warn",
  warning: "warn",
  caution: "warn",
  error: "warn",
  danger: "warn",
};

export function resolveHighlightTone(raw: string): AnswerHighlightTone {
  return HIGHLIGHT_TONE_ALIASES[raw.toLowerCase()] ?? "key";
}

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

interface MdastNodeLike {
  type?: string;
  children?: MdastNodeLike[];
  data?: {
    hName?: string;
    hProperties?: Record<string, unknown>;
  };
}

interface HastNodeLike {
  type?: string;
  value?: string;
  tagName?: string;
  properties?: Record<string, unknown>;
  children?: HastNodeLike[];
}

/** Micromark text construct for `:hl1..3[...]{.tone}` that skips closed inline code spans when balancing brackets. */
function hlDirectiveSyntax(): Extension {
  const tokenize: Tokenizer = function (effects, ok, nok) {
    let balance = 0;
    let previousChunk: Token | undefined;
    let unclosedTickLengths: Set<number> | undefined;

    const inlineCodeSpan: Construct = {
      partial: true,
      tokenize(codeEffects, codeOk, codeNok) {
        let openTicks = 0;
        let closeTicks = 0;
        return countOpen;

        function countOpen(code: Code): State | undefined {
          if (code === BACKTICK) {
            codeEffects.consume(code);
            openTicks += 1;
            return countOpen;
          }
          if (openTicks === 0 || unclosedTickLengths?.has(openTicks)) return codeNok(code);
          return scanContent(code);
        }

        function scanContent(code: Code): State | undefined {
          if (code === null || markdownLineEnding(code)) {
            unclosedTickLengths ??= new Set();
            unclosedTickLengths.add(openTicks);
            return codeNok(code);
          }
          if (code === BACKTICK) {
            closeTicks = 0;
            return countClose(code);
          }
          codeEffects.consume(code);
          return scanContent;
        }

        function countClose(code: Code): State | undefined {
          if (code === BACKTICK) {
            codeEffects.consume(code);
            closeTicks += 1;
            return countClose;
          }
          if (closeTicks === openTicks) return codeOk(code);
          return scanContent(code);
        }
      },
    };

    const literalBackticks: Construct = {
      partial: true,
      tokenize(codeEffects, codeOk) {
        return consume;
        function consume(code: Code): State | undefined {
          if (code === BACKTICK) {
            codeEffects.consume(code);
            return consume;
          }
          return codeOk(code);
        }
      },
    };

    const trailingToneAttribute: Construct = {
      partial: true,
      tokenize(attrEffects, attrOk, attrNok) {
        let hasName = false;
        return attrStart;

        function attrStart(code: Code): State | undefined {
          if (code === 32) {
            attrEffects.enter("answerHighlightMarker" as never);
            attrEffects.consume(code);
            return attrOpenBrace;
          }
          if (code === OPEN_BRACE) {
            attrEffects.enter("answerHighlightMarker" as never);
            attrEffects.consume(code);
            return attrAfterOpen;
          }
          return attrNok(code);
        }

        function attrOpenBrace(code: Code): State | undefined {
          if (code !== OPEN_BRACE) return attrNok(code);
          attrEffects.consume(code);
          return attrAfterOpen;
        }

        function attrAfterOpen(code: Code): State | undefined {
          if (code !== null && isHorizontalSpace(code)) {
            attrEffects.consume(code);
            return attrAfterOpen;
          }
          if (code === PERIOD) {
            attrEffects.consume(code);
            return attrNameStart;
          }
          return attrNameStart(code);
        }

        function attrNameStart(code: Code): State | undefined {
          if (code === null || !isAsciiLetter(code)) return attrNok(code);
          attrEffects.exit("answerHighlightMarker" as never);
          attrEffects.enter("answerHighlightTone" as never);
          attrEffects.consume(code);
          hasName = true;
          return attrName;
        }

        function attrName(code: Code): State | undefined {
          if (code !== null && isAttrNameChar(code)) {
            attrEffects.consume(code);
            return attrName;
          }
          if (!hasName) return attrNok(code);
          attrEffects.exit("answerHighlightTone" as never);
          attrEffects.enter("answerHighlightMarker" as never);
          return attrBeforeClose(code);
        }

        function attrBeforeClose(code: Code): State | undefined {
          if (code !== null && isHorizontalSpace(code)) {
            attrEffects.consume(code);
            return attrBeforeClose;
          }
          if (code !== CLOSE_BRACE) return attrNok(code);
          attrEffects.consume(code);
          attrEffects.exit("answerHighlightMarker" as never);
          return attrOk;
        }
      },
    };

    return start;

    function start(code: Code): State | undefined {
      if (code !== COLON) return nok(code);
      effects.enter("answerHighlight" as never);
      effects.enter("answerHighlightMarker" as never);
      effects.consume(code);
      return matchH;
    }

    function matchH(code: Code): State | undefined {
      if (code !== LOWER_H) return nok(code);
      effects.consume(code);
      return matchL;
    }

    function matchL(code: Code): State | undefined {
      if (code !== LOWER_L) return nok(code);
      effects.consume(code);
      effects.exit("answerHighlightMarker" as never);
      return matchLevel;
    }

    function matchLevel(code: Code): State | undefined {
      if (code === null || code < DIGIT_1 || code > DIGIT_3) return nok(code);
      effects.enter("answerHighlightLevel" as never);
      effects.consume(code);
      effects.exit("answerHighlightLevel" as never);
      effects.enter("answerHighlightMarker" as never);
      return matchOpen;
    }

    function matchOpen(code: Code): State | undefined {
      if (code !== OPEN_BRACKET) return nok(code);
      effects.consume(code);
      effects.exit("answerHighlightMarker" as never);
      return afterOpen;
    }

    function afterOpen(code: Code): State | undefined {
      if (code === null || code === CLOSE_BRACKET) return nok(code);
      return lineStart(code);
    }

    function lineStart(code: Code): State | undefined {
      if (code === CLOSE_BRACKET && balance === 0) return atClose(code);
      if (code === null) return nok(code);
      const token = effects.enter("chunkText", {
        _contentTypeTextTrailing: true,
        contentType: "text",
        previous: previousChunk,
      });
      if (previousChunk) previousChunk.next = token;
      previousChunk = token;
      return data(code);
    }

    function data(code: Code): State | undefined {
      if (code === null) return nok(code);
      if (code === OPEN_BRACKET) {
        if (++balance > 32) return nok(code);
        effects.consume(code);
        return data;
      }
      if (code === CLOSE_BRACKET && balance === 0) {
        effects.exit("chunkText");
        return atClose(code);
      }
      if (code === CLOSE_BRACKET) {
        balance -= 1;
        effects.consume(code);
        return data;
      }
      if (code === BACKTICK) {
        return effects.attempt(
          inlineCodeSpan,
          data,
          effects.attempt(literalBackticks, data, nok),
        )(code);
      }
      if (markdownLineEnding(code)) {
        effects.consume(code);
        effects.exit("chunkText");
        return lineStart;
      }
      effects.consume(code);
      return code === BACKSLASH ? dataEscape : data;
    }

    function dataEscape(code: Code): State | undefined {
      if (code === OPEN_BRACKET || code === BACKSLASH || code === CLOSE_BRACKET || code === BACKTICK) {
        effects.consume(code);
        return data;
      }
      return data(code);
    }

    function atClose(code: Code): State | undefined {
      effects.enter("answerHighlightMarker" as never);
      effects.consume(code);
      effects.exit("answerHighlightMarker" as never);
      return afterClose;
    }

    function afterClose(code: Code): State | undefined {
      if (code === OPEN_BRACE || code === 32) {
        return effects.attempt(trailingToneAttribute, finish, finish)(code);
      }
      return finish(code);
    }

    function finish(code: Code): State | undefined {
      effects.exit("answerHighlight" as never);
      return ok(code);
    }
  };

  const construct: Construct = {
    name: "answerHighlight",
    previous(code) {
      return code !== COLON;
    },
    tokenize,
  };

  return {
    text: {
      [COLON]: construct,
    },
  };
}

const HL_SYNTAX = hlDirectiveSyntax();

interface FromMarkdownContextLike {
  readonly stack: MdastNodeLike[];
  enter(node: MdastNodeLike, token: Token): void;
  exit(token: Token): void;
  sliceSerialize(token: Token): string;
}

const HL_FROM_MARKDOWN = {
  enter: {
    answerHighlight(this: FromMarkdownContextLike, token: Token) {
      this.enter(
        {
          type: "answerHighlight",
          data: {
            hName: "mark",
            hProperties: { dataAnswerHighlight: "1" },
          },
          children: [],
        },
        token,
      );
    },
  },
  exit: {
    answerHighlightLevel(this: FromMarkdownContextLike, token: Token) {
      const node = this.stack[this.stack.length - 1];
      const level = this.sliceSerialize(token);
      if (node?.data?.hProperties && (level === "1" || level === "2" || level === "3")) {
        node.data.hProperties.dataAnswerHighlight = level;
        if (level !== "1") {
          node.data.hProperties.dataAnswerHighlightTone = "key";
        }
      }
    },
    answerHighlightTone(this: FromMarkdownContextLike, token: Token) {
      const node = this.stack[this.stack.length - 1];
      if (node?.data?.hProperties && node.data.hProperties.dataAnswerHighlight !== "1") {
        node.data.hProperties.dataAnswerHighlightTone = resolveHighlightTone(
          this.sliceSerialize(token),
        );
      }
    },
    answerHighlight(this: FromMarkdownContextLike, token: Token) {
      this.exit(token);
    },
  },
};

function enforceHighlightCap(tree: MdastNodeLike): void {
  let count = 0;
  const visit = (node: MdastNodeLike, insideHighlight: boolean): void => {
    if (!node.children) return;
    const nextChildren: MdastNodeLike[] = [];
    for (const child of node.children) {
      if (child.type === "answerHighlight") {
        if (insideHighlight) {
          visit(child, true);
          nextChildren.push(...(child.children ?? []));
        } else {
          const props = child.data?.hProperties;
          if (props?.dataAnswerHighlight === "1") {
            if (count >= MAX_CONCLUSION_HIGHLIGHTS) {
              props.dataAnswerHighlight = "2";
              props.dataAnswerHighlightTone = "key";
            } else {
              count += 1;
            }
          }
          visit(child, true);
          nextChildren.push(child);
        }
      } else {
        visit(child, insideHighlight);
        nextChildren.push(child);
      }
    }
    node.children = nextChildren;
  };
  visit(tree, false);
}

/** Remark plugin turning `:hl1..3[...]{.tone}` into `<mark data-answer-highlight="1|2|3">`, capping level 1 at 2. */
export function remarkAnswerHighlights(this: Processor) {
  const data = this.data();
  const micromarkExtensions = data.micromarkExtensions ?? (data.micromarkExtensions = []);
  const fromMarkdownExtensions = data.fromMarkdownExtensions ?? (data.fromMarkdownExtensions = []);
  micromarkExtensions.push(HL_SYNTAX);
  fromMarkdownExtensions.push(HL_FROM_MARKDOWN as never);

  return (tree: unknown) => {
    enforceHighlightCap(tree as MdastNodeLike);
  };
}

function hastText(node: HastNodeLike): string {
  return node.value ?? (node.children ?? []).map(hastText).join("");
}

/**
 * Rehype plugin marking a conclusion that opens a top-level paragraph with `data-answer-highlight-lead`, so a theme can
 * draw it as one block: "whole" is the paragraph, "line" ends at a line break, "start" is a sentence with more text
 * after it. CSS cannot see text before a mark, and a phrase the sentence runs on from (`:hl1[pnpm] is faster`) must stay
 * inline. Runs after sanitizing, so an answer cannot set it itself.
 */
export function rehypeAnswerHighlightLead() {
  return (tree: HastNodeLike) => {
    for (const paragraph of tree.children ?? []) {
      if (paragraph.tagName !== "p") continue;
      const [mark, next] = paragraph.children ?? [];
      if (mark?.tagName !== "mark" || mark.properties?.dataAnswerHighlight !== "1") continue;
      const lead =
        next === undefined
          ? "whole"
          : next.tagName === "br"
            ? "line"
            : /^\s/.test(hastText(next)) && /[.!?\u2026\u3002\uff01\uff1f]["')\]\u201d\u2019\u300d]*$/.test(hastText(mark).trimEnd())
              ? "start"
              : undefined;
      if (lead) mark.properties.dataAnswerHighlightLead = lead;
    }
  };
}
