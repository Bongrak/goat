import { describe, expect, it } from "vite-plus/test";
import remarkParse from "remark-parse";
import remarkRehype from "remark-rehype";
import { unified } from "unified";

import {
  CHAT_MARKDOWN_REHYPE_PLUGINS,
  CHAT_MARKDOWN_REMARK_PLUGINS,
  CHAT_MARKDOWN_REMARK_PLUGINS_WITH_BREAKS,
} from "./markdownPipeline.ts";
import {
  normalizeAnswerHighlights,
  stripAnswerHighlightsForCopy,
} from "./markdownAnswerHighlights.ts";

interface HastNode {
  readonly type: string;
  readonly tagName?: string;
  readonly value?: string;
  readonly properties?: Readonly<Record<string, unknown>>;
  readonly children?: readonly HastNode[];
}

function renderHast(markdown: string, options?: { readonly streaming?: boolean; readonly breaks?: boolean }): HastNode {
  const prepared = normalizeAnswerHighlights(markdown, { streaming: options?.streaming });
  const processor = unified()
    .use(remarkParse)
    .use(options?.breaks ? CHAT_MARKDOWN_REMARK_PLUGINS_WITH_BREAKS : CHAT_MARKDOWN_REMARK_PLUGINS)
    .use(remarkRehype, { allowDangerousHtml: true })
    .use(CHAT_MARKDOWN_REHYPE_PLUGINS);
  return processor.runSync(processor.parse(prepared), prepared) as HastNode;
}

function collectNodes(node: HastNode, predicate: (n: HastNode) => boolean, out: HastNode[] = []): HastNode[] {
  if (predicate(node)) out.push(node);
  for (const child of node.children ?? []) collectNodes(child, predicate, out);
  return out;
}

function textOf(node: HastNode): string {
  if (node.type === "text") return node.value ?? "";
  return (node.children ?? []).map(textOf).join("");
}

describe("markdownAnswerHighlights", () => {
  it("paints :hl1[...] as <mark data-answer-highlight='1'>", () => {
    const tree = renderHast(
      ":hl1[느려진 원인은 테스트가 아니라 깨진 의존성 캐시야.] PR #482 이후 캐시 경로가 어긋났어.",
    );
    const marks = collectNodes(tree, (n) => n.tagName === "mark");
    expect(marks).toHaveLength(1);
    expect(marks[0]?.properties?.dataAnswerHighlight).toBe("1");
    expect(textOf(marks[0]!)).toBe("느려진 원인은 테스트가 아니라 깨진 의존성 캐시야.");

  });

  it("marks a conclusion that opens a top-level paragraph as its lead, and no other", () => {
    const leads = (markdown: string, breaks = false) =>
      collectNodes(renderHast(markdown, { breaks }), (n) => n.tagName === "mark").map(
        (mark) => mark.properties?.dataAnswerHighlightLead,
      );
    expect(leads(":hl1[캐시가 원인이야.]")).toEqual(["whole"]);
    expect(leads("배경 설명이야.\n\n:hl1[**캐시**가 원인이야.] 두 줄만 바꾸면 돼.")).toEqual(["start"]);
    expect(leads(":hl1[캐시가 원인이야]\n두 줄만 바꾸면 돼.", true)).toEqual(["line"]);
    expect(leads(":hl1[캐시가 원인이야.]\n두 줄만 바꾸면 돼.")).toEqual(["start"]);

    for (const inline of [
      "먼저 말하면 :hl1[캐시가 원인이야.] 두 줄만 바꾸면 돼.",
      ":hl1[pnpm] 쪽이 더 빨라.",
      ":hl1[pnpm]이 더 빨라.",
      ":hl1[캐시가 원인이야]. 두 줄만 바꾸면 돼.",
      "- :hl1[캐시가 원인이야.]",
      "- :hl1[캐시가 원인이야.]\n\n  다음 문단.",
      "> :hl1[캐시가 원인이야.]",
      "# :hl1[캐시가 원인이야.]",
      "| a |\n| - |\n| :hl1[캐시가 원인이야.] |",
      ":hl2[핵심이야.] 뒤 글.",
    ]) {
      expect(leads(inline), inline).toEqual([undefined]);
    }
    // An answer cannot claim it in its own HTML.
    expect(leads('<p>앞 <mark data-answer-highlight="1" data-answer-highlight-lead="whole">글</mark></p>')).toEqual([undefined]);
  });

  it("caps painted :hl1 spans at two per message and demotes the 3rd+ to level 2 key", () => {
    const md = [
      ":hl1[첫 번째 결론이야.]",
      "",
      ":hl1[두 번째 결론이야.]",
      "",
      ":hl1[세 번째는 핵심으로 낮춰.]",
      "",
      ":hl1[네 번째도 핵심으로 낮춰.]{.warn}",
    ].join("\n");
    const tree = renderHast(md);
    const marks = collectNodes(tree, (n) => n.tagName === "mark");
    expect(marks).toHaveLength(4);
    expect(marks.map((m) => m.properties?.dataAnswerHighlight)).toEqual(["1", "1", "2", "2"]);
    expect(marks[2]?.properties?.dataAnswerHighlightTone).toBe("key");
    expect(marks[3]?.properties?.dataAnswerHighlightTone).toBe("key");
    expect(marks.map(textOf)).toEqual([
      "첫 번째 결론이야.",
      "두 번째 결론이야.",
      "세 번째는 핵심으로 낮춰.",
      "네 번째도 핵심으로 낮춰.",
    ]);
    expect(textOf(tree)).not.toContain(":hl1");
    expect(textOf(tree)).not.toContain("{.warn}");

  });

  it("closes an unclosed :hl1[ at paragraph end in a finished message without leaking raw syntax", () => {
    const md = ":hl1[닫히지 않은 결론 문장\n\n다음 문단은 보통 글이야.";
    const tree = renderHast(md);
    const marks = collectNodes(tree, (n) => n.tagName === "mark");
    expect(marks).toHaveLength(1);
    expect(textOf(marks[0]!)).toBe("닫히지 않은 결론 문장");
    expect(textOf(tree)).toContain("다음 문단은 보통 글이야.");
    expect(textOf(tree)).not.toContain(":hl1");
  });

  it("keeps :hl1[ literal inside fenced code blocks, indented code blocks, and inline code", () => {
    const md = [
      "인라인 코드 `:hl1[안 칠함]` 그리고 ``:hl1[이것도]``.",
      "",
      "```md",
      ":hl1[코드 블록 안]",
      "```",
      "",
      "    :hl1[들여쓰기 코드]",
    ].join("\n");
    const tree = renderHast(md);
    expect(collectNodes(tree, (n) => n.tagName === "mark")).toHaveLength(0);
    expect(textOf(tree)).toContain(":hl1[안 칠함]");
    expect(textOf(tree)).toContain(":hl1[이것도]");
    expect(textOf(tree)).toContain(":hl1[코드 블록 안]");
    expect(textOf(tree)).toContain(":hl1[들여쓰기 코드]");
  });

  it("supports links, bold, inline code, balanced brackets, and attached Korean particles inside :hl1[...]", () => {
    const md =
      ":hl1[**핵심**은 `배열[0]`과 [가이드](https://example.com/doc)의 배열 [0]을 고치는 것]이야.";
    const tree = renderHast(md);
    const marks = collectNodes(tree, (n) => n.tagName === "mark");
    expect(marks).toHaveLength(1);
    const mark = marks[0]!;
    expect(collectNodes(mark, (n) => n.tagName === "strong").map(textOf)).toEqual(["핵심"]);
    expect(collectNodes(mark, (n) => n.tagName === "code").map(textOf)).toEqual(["배열[0]"]);
    const links = collectNodes(mark, (n) => n.tagName === "a");
    expect(links).toHaveLength(1);
    expect(links[0]?.properties?.href).toBe("https://example.com/doc");
    expect(textOf(mark)).toBe("핵심은 배열[0]과 가이드의 배열 [0]을 고치는 것");
    expect(textOf(tree)).toBe("핵심은 배열[0]과 가이드의 배열 [0]을 고치는 것이야.");
  });

  it("supports unbalanced brackets inside inline code spans within :hl1[...]", () => {
    const md = ":hl1[파서에서 `a[`와 `b]`를 건너뛰면 돼.]";
    const tree = renderHast(md);
    const marks = collectNodes(tree, (n) => n.tagName === "mark");
    expect(marks).toHaveLength(1);
    expect(textOf(marks[0]!)).toBe("파서에서 a[와 b]를 건너뛰면 돼.");
  });

  it("paints :hl2, :hl3, and :hl4(->3) with key/ok/warn tones, aliases, and lenient spacing", () => {
    const md = [
      "- :hl2[늘어난 시간은 거의 다 설치 단계야] (40초 → 11분).",
      "- :hl2[첫 실행은 캐시가 비어 느려.]{.warn}",
      "- :hl3[테스트 시간은 그대로야] {.success} (±10초 안).",
      "- :hl3[야간 워크플로도 똑같이 고쳐야 해] {.warning}",
      "- :hl2[주의 별칭 확인]{.caution}과 :hl4[4단계는 3단계로 내려]{.good}.",
      "- :hl1[결론은 톤 속성을 무시해]{.warn}",
    ].join("\n");
    const tree = renderHast(md);
    const marks = collectNodes(tree, (n) => n.tagName === "mark");
    expect(marks).toHaveLength(7);
    expect(
      marks.map((m) => ({
        level: m.properties?.dataAnswerHighlight,
        tone: m.properties?.dataAnswerHighlightTone ?? null,
        text: textOf(m),
      })),
    ).toEqual([
      { level: "2", tone: "key", text: "늘어난 시간은 거의 다 설치 단계야" },
      { level: "2", tone: "warn", text: "첫 실행은 캐시가 비어 느려." },
      { level: "3", tone: "ok", text: "테스트 시간은 그대로야" },
      { level: "3", tone: "warn", text: "야간 워크플로도 똑같이 고쳐야 해" },
      { level: "2", tone: "warn", text: "주의 별칭 확인" },
      { level: "3", tone: "ok", text: "4단계는 3단계로 내려" },
      { level: "1", tone: null, text: "결론은 톤 속성을 무시해" },
    ]);


    const rendered = textOf(tree);
    expect(rendered).not.toMatch(/:hl[1-4]|\{\.(?:warn|warning|caution|ok|success|good)\}/);
  });

  it("lets outer highlight win on nested :hl spans and closes unclosed :hl2/:hl3 spans cleanly", () => {
    const md = [
      ":hl1[바깥 결론에 :hl2[안쪽 핵심]{.warn}이 들어 있어.]",
      "",
      ":hl2[바깥 핵심에 :hl1[안쪽 결론]이 들어 있어.]{.ok}",
      "",
      ":hl2[닫히지 않은 핵심 문장",
      "",
      ":hl3[닫히지 않은 보조 문장",
    ].join("\n");
    const tree = renderHast(md);
    const marks = collectNodes(tree, (n) => n.tagName === "mark");
    expect(
      marks.map((m) => ({
        level: m.properties?.dataAnswerHighlight,
        tone: m.properties?.dataAnswerHighlightTone ?? null,
        text: textOf(m),
      })),
    ).toEqual([
      { level: "1", tone: null, text: "바깥 결론에 안쪽 핵심이 들어 있어." },
      { level: "2", tone: "ok", text: "바깥 핵심에 안쪽 결론이 들어 있어." },
      { level: "2", tone: "key", text: "닫히지 않은 핵심 문장" },
      { level: "3", tone: "key", text: "닫히지 않은 보조 문장" },
    ]);
    expect(textOf(tree)).not.toMatch(/:hl[1-3]|\[|\{\./);
  });

  it("never shows raw highlight markers at any character prefix while streaming Korean prose", () => {
    const full = [
      ":hl1[느려진 원인은 `pnpm` 캐시 경로가 틀린 거야.] PR #482 이후 `~/.npm`을 저장하고 있어.",
      "",
      "- :hl2[설치 단계가 11분으로 늘었어.]{.warn}",
      "- :hl1[배열 [0]과 `setup-node` 설정을 바꾸면 돼.]이야.",
      "",
      "바꿀 줄:",
      "",
      "```yaml",
      "cache: pnpm # :hl1[코드 안]",
      "```",
      "",
      ":hl1[셋째 결론은 안 칠함.] 끝:",
    ].join("\n");

    const codeBlockStart = full.indexOf("```yaml");
    const codeBlockEnd = full.indexOf("```", codeBlockStart + 3) + 3;

    for (let len = 1; len <= full.length; len += 1) {
      const prefix = full.slice(0, len);
      const tree = renderHast(prefix, { streaming: true, breaks: true });
      // Extract non-code text (prose outside <code>/<pre>).
      const proseText = (function collectProse(node: HastNode): string {
        if (node.tagName === "code" || node.tagName === "pre") return "";
        if (node.type === "text") return node.value ?? "";
        return (node.children ?? []).map(collectProse).join("");
      })(tree);

      expect(proseText, `raw marker leaked at len=${len}: ${JSON.stringify(prefix.slice(-20))}`).not.toMatch(
        /:hl[1-9]?\[|:hl[1-9]?(?:$|\s)|:h$|\{\.?[a-z]*$/i,
      );
      if (!prefix.endsWith("\n") && (len < codeBlockStart || len > codeBlockEnd)) {
        expect(proseText, `trailing : leaked while streaming at len=${len}`).not.toMatch(/(?<!:):$/);
      }
      expect(
        collectNodes(tree, (n) => n.tagName === "mark" && n.properties?.dataAnswerHighlight === "1").length,
      ).toBeLessThanOrEqual(2);
    }

    // Completed message keeps its trailing ordinary colon and code-block literal :hl1.
    const finalTree = renderHast(full, { streaming: false, breaks: true });
    expect(textOf(finalTree)).toContain("바꿀 줄:");
    expect(textOf(finalTree)).toContain("끝:");
    expect(textOf(finalTree)).toContain(":hl1[코드 안]");
    expect(
      collectNodes(finalTree, (n) => n.tagName === "mark" && n.properties?.dataAnswerHighlight === "1"),
    ).toHaveLength(2);
    expect(
      collectNodes(finalTree, (n) => n.tagName === "mark" && n.properties?.dataAnswerHighlight === "2"),
    ).toHaveLength(2);
  });

  it("holds back half-typed tone attributes ({.wa, space {.ca) while streaming", () => {
    const full = ":hl2[첫 실행은 느려.]{.warn} 그리고 :hl3[야간도 고쳐야 해] {.caution} 끝.";
    for (let len = 1; len <= full.length; len += 1) {
      const prefix = full.slice(0, len);
      const tree = renderHast(prefix, { streaming: true });
      const text = textOf(tree);
      expect(text, `attribute leaked at len=${len}: ${JSON.stringify(prefix)}`).not.toMatch(
        /:hl|\{|\}/,
      );
    }
    const finalTree = renderHast(full, { streaming: false });
    const marks = collectNodes(finalTree, (n) => n.tagName === "mark");
    expect(marks).toHaveLength(2);
    expect(marks[0]?.properties?.dataAnswerHighlightTone).toBe("warn");
    expect(marks[1]?.properties?.dataAnswerHighlightTone).toBe("warn");
  });

  it("strips raw HTML spoofing with invalid data-answer-highlight values", () => {
    const tree = renderHast(
      '<mark data-answer-highlight="4" data-answer-highlight-tone="evil">fake</mark>',
    );
    const marks = collectNodes(tree, (n) => n.tagName === "mark");
    for (const mark of marks) {
      expect(mark.properties?.dataAnswerHighlight).toBeUndefined();
      expect(mark.properties?.dataAnswerHighlightTone).toBeUndefined();
    }
  });

  it("strips highlight directives cleanly for copy while keeping code blocks and inner markdown", () => {
    const md = [
      ":hl1[`~/.npm` 대신 `setup-node`에 맡기면 돼.] 설명이야.",
      ":hl2[설치 단계가 원인]{.warn}이고 :hl3[테스트는 그대로] {.ok}.",
      ":hl1[배열 [0]을 고친다]이야.",
      "인라인 `:hl1[그대로]`",
      "```md",
      ":hl1[코드 블록 그대로]",
      "```",
    ].join("\n");

    expect(stripAnswerHighlightsForCopy(md)).toBe(
      [
        "`~/.npm` 대신 `setup-node`에 맡기면 돼. 설명이야.",
        "설치 단계가 원인이고 테스트는 그대로.",
        "배열 [0]을 고친다이야.",
        "인라인 `:hl1[그대로]`",
        "```md",
        ":hl1[코드 블록 그대로]",
        "```",
      ].join("\n"),
    );
  });
});
