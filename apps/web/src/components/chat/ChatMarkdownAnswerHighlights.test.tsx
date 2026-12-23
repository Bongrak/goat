// @vitest-environment jsdom
import { act, createElement } from "react";
import { createRoot } from "react-dom/client";
import { afterEach, describe, expect, it, vi } from "vitest";
import { EnvironmentId } from "@goat2/contracts";
import ChatMarkdown from "../ChatMarkdown";
import { V1BotMarkdown } from "../../BotMarkdown";
import { __resetClientSettingsForTests, updateClientSettings } from "../../hooks/useSettings";
import { resolveAssistantMessageCopyState } from "./assistantMessageCopyState";
import { chatMarkdownClipboardPayload } from "../../markdown-clipboard";
import { markdownPlainText } from "./timelineMinimapItems";
import { markdownToSpokenText } from "../../speech/markdownToSpeech";
import { withReplyQuote } from "../../bot-home/botChatText";
import { captureAssistantMessageOpening } from "../../lib/assistantTextSelection";
import { ProposedPlanCard } from "./ProposedPlanCard";
import { V1I18n } from "../../i18n";

(globalThis as Record<string, unknown>).IS_REACT_ACT_ENVIRONMENT = true;

const ENV_ID = EnvironmentId.make("goat2-local");
const cleanups: Array<() => void> = [];

afterEach(() => {
  for (const fn of cleanups.splice(0).reverse()) fn();
  localStorage.clear();
  __resetClientSettingsForTests();
  document.body.innerHTML = "";
});

async function mount(element: ReturnType<typeof createElement>) {
  const container = document.createElement("div");
  document.body.appendChild(container);
  const root = createRoot(container);
  await act(async () => root.render(element));
  cleanups.push(() => {
    act(() => root.unmount());
    container.remove();
  });
  return {
    container,
    async rerender(next: ReturnType<typeof createElement>) {
      await act(async () => root.render(next));
    },
  };
}

function proseTextOutsideCode(root: ParentNode): string {
  let out = "";
  const walk = (node: Node) => {
    if (node.nodeType === Node.TEXT_NODE) {
      out += node.textContent ?? "";
      return;
    }
    if (node.nodeType !== Node.ELEMENT_NODE) return;
    const el = node as Element;
    if (el.tagName === "CODE" || el.tagName === "PRE") return;
    for (const child of el.childNodes) walk(child);
  };
  walk(root);
  return out;
}

describe("ChatMarkdown conclusion highlights (:hl1)", () => {
  it("streams a Korean reply character by character with zero raw markers and preserves settled DOM nodes", async () => {
    const full = [
      ":hl1[느려진 원인은 테스트가 아니라 깨진 의존성 캐시야.] PR #482 이후 캐시가 비어 있어.",
      "",
      "- :hl2[설치 단계가 11분으로 늘었어.]{.warn}",
      "- :hl1[`~/.npm` 대신 `setup-node`에 pnpm 캐시를 맡기면 돼.] 두 줄만 바꾸면 돼:",
      "",
      "```yaml",
      "cache: pnpm # :hl1[코드 안 그대로]",
      "```",
      "",
      ":hl1[셋째 결론은 칠하지 않고 글자만 보여.] 마무리:",
    ].join("\n");

    const { container, rerender } = await mount(
      createElement(ChatMarkdown, {
        text: "",
        cwd: undefined,
        environmentId: ENV_ID,
        isStreaming: true,
        streamingId: "hl-stream-1",
        lineBreaks: true,
      }),
    );

    let firstParagraphAfterBlock1: HTMLParagraphElement | null = null;
    const block1End = full.indexOf("\n\n- ");

    for (let len = 1; len <= full.length; len += 1) {
      const prefix = full.slice(0, len);
      await rerender(
        createElement(ChatMarkdown, {
          text: prefix,
          cwd: undefined,
          environmentId: ENV_ID,
          isStreaming: true,
          streamingId: "hl-stream-1",
          lineBreaks: true,
        }),
      );

      const prose = proseTextOutsideCode(container);
      expect(prose, `leaked marker at len=${len}`).not.toMatch(/:hl[123]?\[|:hl[123]?(?:$|\s)|:h$/);
      expect(container.querySelectorAll("mark[data-answer-highlight='1']").length).toBeLessThanOrEqual(2);

      if (len === block1End + 3) {
        firstParagraphAfterBlock1 = container.querySelector("p");
        expect(firstParagraphAfterBlock1).not.toBeNull();
      }
    }

    // Settle streaming -> final state without remounting settled paragraph 1.
    await rerender(
      createElement(ChatMarkdown, {
        text: full,
        cwd: undefined,
        environmentId: ENV_ID,
        isStreaming: false,
        streamingId: "hl-stream-1",
        lineBreaks: true,
      }),
    );

    const marks = container.querySelectorAll("mark[data-answer-highlight='1']");
    expect(marks).toHaveLength(2);
    expect(marks[0]?.textContent).toBe("느려진 원인은 테스트가 아니라 깨진 의존성 캐시야.");
    expect(marks[1]?.textContent).toBe("~/.npm 대신 setup-node에 pnpm 캐시를 맡기면 돼.");
    expect(container.querySelectorAll("mark[data-answer-highlight='2']")).toHaveLength(2);
    expect(container.querySelector("p")).toBe(firstParagraphAfterBlock1);
    expect(container.textContent).toContain("두 줄만 바꾸면 돼:");
    expect(container.textContent).toContain("마무리:");
    expect(container.textContent).toContain("셋째 결론은 칠하지 않고 글자만 보여.");
    expect(container.textContent).toContain(":hl1[코드 안 그대로]");
  });

  it("updates data-hl live on already-mounted ChatMarkdown and V1BotMarkdown when intensity changes", async () => {
    const sample =
      ":hl1[결론 문장.] :hl2[핵심 문장.]{.warn} :hl3[보조 문장.] {.success}";

    const chat = await mount(
      createElement(ChatMarkdown, {
        text: sample,
        cwd: undefined,
        environmentId: ENV_ID,
      }),
    );
    const bot = await mount(
      createElement(V1BotMarkdown, {
        text: sample,
        streaming: false,
        streamingId: "bot-live-intensity",
      }),
    );

    const chatRoot = () => chat.container.querySelector<HTMLElement>(".chat-markdown")!;
    const botRoot = () => bot.container.querySelector<HTMLElement>(".chat-markdown")!;

    expect(chatRoot().getAttribute("data-hl")).toBe("off");
    expect(botRoot().getAttribute("data-hl")).toBe("off");

    for (const next of ["low", "med", "high", "off"] as const) {
      await act(async () => {
        await updateClientSettings({ answerHighlightIntensity: next });
      });
      expect(chatRoot().getAttribute("data-hl")).toBe(next);
      expect(botRoot().getAttribute("data-hl")).toBe(next);
    }

    // Explicit prop override stays independent of global client setting (for previews/comparison boards).
    const preview = await mount(
      createElement(ChatMarkdown, {
        text: sample,
        cwd: undefined,
        environmentId: ENV_ID,
        answerHighlightIntensity: "high",
      }),
    );
    expect(preview.container.querySelector(".chat-markdown")?.getAttribute("data-hl")).toBe("high");
    expect(preview.container.querySelector("mark[data-answer-highlight='2']")?.getAttribute("data-answer-highlight-tone")).toBe("warn");
    expect(preview.container.querySelector("mark[data-answer-highlight='3']")?.getAttribute("data-answer-highlight-tone")).toBe("ok");
  });

  it("switches theme and colors live on past answers without remounting them", async () => {
    const { container } = await mount(
      createElement(ChatMarkdown, {
        text: ":hl1[결론 문장.] :hl2[핵심 문장.]{.ok}",
        cwd: undefined,
        environmentId: ENV_ID,
      }),
    );
    const root = container.querySelector<HTMLElement>(".chat-markdown")!;
    const mark = container.querySelector("mark")!;
    const look = () => [
      root.dataset.hlTheme,
      root.dataset.hlConclusion,
      root.dataset.hlUnderline,
      root.dataset.hlWarning,
    ];
    expect(look()).toEqual(["highlighter", "lime", "lime", "orange"]);
    await act(async () => {
      await updateClientSettings({ answerHighlightTheme: "plate" });
    });
    expect(look()).toEqual(["plate", "mono", "mono", "orange"]);
    await act(async () => {
      await updateClientSettings({ answerHighlightThemeColors: { plate: { conclusion: "mint" } } });
    });
    expect(look()).toEqual(["plate", "mint", "mono", "orange"]);
    expect(container.querySelector("mark")).toBe(mark);
    expect(container.textContent?.trim()).toBe("결론 문장. 핵심 문장.");
  });

  it("does not collide cached split blocks when the same :hl1 text is 3rd in one message and 1st in another", async () => {
    const sharedTail = ":hl1[같은 문장 결론.]";
    const threeHighlights = `:hl1[하나.]\n\n:hl1[둘.]\n\n${sharedTail}`;

    const first = await mount(
      createElement(ChatMarkdown, {
        text: threeHighlights,
        cwd: undefined,
        environmentId: ENV_ID,
        isStreaming: true,
        streamingId: "cache-msg-1",
      }),
    );
    await first.rerender(
      createElement(ChatMarkdown, {
        text: threeHighlights,
        cwd: undefined,
        environmentId: ENV_ID,
        isStreaming: false,
        streamingId: "cache-msg-1",
      }),
    );
    expect(first.container.querySelectorAll("mark[data-answer-highlight='1']")).toHaveLength(2);

    const second = await mount(
      createElement(ChatMarkdown, {
        text: sharedTail,
        cwd: undefined,
        environmentId: ENV_ID,
        isStreaming: false,
        streamingId: "cache-msg-2",
      }),
    );
    const secondMarks = second.container.querySelectorAll("mark[data-answer-highlight='1']");
    expect(secondMarks).toHaveLength(1);
    expect(secondMarks[0]?.textContent).toBe("같은 문장 결론.");
  });

  it("renders :hl1 through V1BotMarkdown using the same ChatMarkdown path", async () => {
    const { container } = await mount(
      createElement(V1BotMarkdown, {
        text: ":hl1[봇 채팅 결론도 같이 칠해져.]",
        streaming: false,
        streamingId: "bot-hl-1",
      }),
    );
    const mark = container.querySelector("mark[data-answer-highlight='1']");
    expect(mark?.textContent).toBe("봇 채팅 결론도 같이 칠해져.");
  });

  it("strips highlight markers in assistant copy state, drag-selection copy, minimap, speech, and bot reply quote", async () => {
    const raw =
      ":hl1[결론은 `cache: pnpm`이야.] :hl2[핵심]{.warning} :hl3[보조] {.success}\n\n```md\n:hl1[코드 안]\n```";

    const copyState = resolveAssistantMessageCopyState({
      text: raw,
      showCopyButton: true,
      streaming: false,
    });
    expect(copyState.visible).toBe(true);
    expect(copyState.text).toBe("결론은 `cache: pnpm`이야. 핵심 보조\n\n```md\n:hl1[코드 안]\n```");

    expect(markdownPlainText(raw)).toBe("결론은 cache: pnpm이야. 핵심 보조 :hl1[코드 안]");
    expect(markdownToSpokenText(raw)).toContain("결론은 cache: pnpm이야. 핵심 보조");
    expect(markdownToSpokenText(raw)).not.toMatch(/:hl[123]|\{\./);
    expect(withReplyQuote(raw, "확인")).not.toContain(":hl1[결론은");
    expect(withReplyQuote(raw, "확인")).not.toContain("{.warning}");
    expect(withReplyQuote(raw, "확인")).toContain("> 결론은 `cache: pnpm`이야. 핵심 보조");

    // Drag selection copy over rendered ChatMarkdown (including level 1, level 2 warn, level 3 ok)
    const { container } = await mount(
      createElement(ChatMarkdown, {
        text: ":hl1[결론은 `pnpm`이야.] :hl2[주의]{.caution} :hl3[보조]{.ok}.",
        cwd: undefined,
        environmentId: ENV_ID,
        answerHighlightIntensity: "high",
      }),
    );
    const p = container.querySelector("p")!;
    const range = document.createRange();
    range.selectNodeContents(p);
    const selection = window.getSelection()!;
    selection.removeAllRanges();
    selection.addRange(range);
    const payload = chatMarkdownClipboardPayload(selection);
    selection.removeAllRanges();
    expect(payload?.text).toBe("결론은 `pnpm`이야. 주의 보조.");
    expect(payload?.text).not.toContain("⚠");
    expect(payload?.html).not.toContain("data-answer-highlight");
  });

  it("strips highlight markers in captureAssistantMessageOpening fallback when source DOM is absent", () => {
    const raw = ":hl1[가상화된 답변 결론이야.] :hl2[핵심]{.warn}과 `:hl1[코드]`";
    const opening = captureAssistantMessageOpening(null, raw);
    expect(opening?.text).toBe("가상화된 답변 결론이야. 핵심과 `:hl1[코드]`");
  });

  it("strips highlight markers from ProposedPlanCard copy/save contents while keeping code blocks verbatim", async () => {
    const writeText = vi.fn().mockResolvedValue(undefined);
    const prevClipboard = Object.getOwnPropertyDescriptor(navigator, "clipboard");
    Object.defineProperty(navigator, "clipboard", {
      configurable: true,
      value: { writeText },
    });
    const planMarkdown = [
      "# 배포 계획",
      "",
      ":hl1[캐시 키를 pnpm으로 교체한다.] :hl2[첫 실행은 느림]{.warn}",
      "",
      "```md",
      ":hl1[코드 블록 그대로]",
      "```",
    ].join("\n");

    try {
      const { container } = await mount(
        createElement(
          V1I18n,
          null,
          createElement(ProposedPlanCard, {
            planMarkdown,
            environmentId: ENV_ID,
            cwd: undefined,
            workspaceRoot: undefined,
          }),
        ),
      );
      const trigger = container.querySelector<HTMLButtonElement>('button[aria-label="Plan actions"]');
      expect(trigger).not.toBeNull();
      await act(async () => {
        trigger!.click();
      });
      const copyItem = [...document.body.querySelectorAll<HTMLElement>('[role="menuitem"]')].find((el) =>
        el.textContent?.includes("Copy to clipboard"),
      );
      expect(copyItem).not.toBeNull();
      await act(async () => {
        copyItem!.click();
      });
      expect(writeText).toHaveBeenCalledWith(
        [
          "# 배포 계획",
          "",
          "캐시 키를 pnpm으로 교체한다. 첫 실행은 느림",
          "",
          "```md",
          ":hl1[코드 블록 그대로]",
          "```",
          "",
        ].join("\n"),
      );
    } finally {
      if (prevClipboard) Object.defineProperty(navigator, "clipboard", prevClipboard);
      else Reflect.deleteProperty(navigator, "clipboard");
    }
  });
});
