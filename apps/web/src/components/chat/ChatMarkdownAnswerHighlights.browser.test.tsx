import "../../app.css";
import "../../bot-home/botChatPolish.css";
import { act, type ReactNode } from "react";
import { createRoot } from "react-dom/client";
import { expect, it } from "vitest";
import { page } from "vitest/browser";
import {
  ANSWER_HIGHLIGHT_COLORS,
  ANSWER_HIGHLIGHT_THEMES,
  ANSWER_HIGHLIGHT_WARNING_COLORS,
  type AnswerHighlightColors,
  type AnswerHighlightIntensity,
  type AnswerHighlightTheme,
} from "@goat2/contracts";
import { V1BotMarkdown } from "../../BotMarkdown";
import ChatMarkdown from "../ChatMarkdown";
import { __resetAppearancePrefsForTests, applyAppearanceDom } from "../../hooks/useAppearancePrefs";
import { __resetClientSettingsForTests, updateClientSettings } from "../../hooks/useSettings";
import { __resetThemeStoreForTests, setTheme } from "../../hooks/useTheme";
import { HostClient } from "../../host/client";
import { demoWorld } from "../../host/demoWorld";
import { FakeHost } from "../../host/fakeHost";
import { HostProvider } from "../../host/HostProvider";
import { memoryStorage } from "../../host/outbox";
import { GOAT2_ENVIRONMENT_ID } from "../../environment";

(globalThis as Record<string, unknown>).IS_REACT_ACT_ENVIRONMENT = true;

const SAMPLE_KO = `:hl1[느려진 원인은 테스트가 아니라 깨진 의존성 캐시야.] PR #482에서 pnpm으로 바꾼 뒤에도 캐시 단계가 아직 \`~/.npm\`을 저장하고 있어서, 실행할 때마다 패키지를 처음부터 다시 설치해.

### 확인한 것

- 월요일 전후 실행 20개씩을 비교했어. 중간값이 8분 12초에서 19분 40초로 늘었고, :hl2[늘어난 시간은 거의 다 설치 단계야] (40초 → 11분 28초).
- :hl3[테스트·빌드 단계 시간은 그대로야]{.ok} (±10초 안). 테스트가 느려진 게 아니야.
- 캐시 단계 로그는 \`Cache restored\`인데 복원된 폴더가 비어 있어. :hl3[pnpm은 저장소를 \`~/.local/share/pnpm/store\`에 두는데] 이 폴더는 캐시하지 않고 있어.

### 고치는 법

:hl1[\`~/.npm\`을 손으로 캐시하지 말고 \`setup-node\`에 pnpm 캐시를 맡기면 돼.] \`.github/workflows/ci.yml\`에서 두 줄만 바꾸면 돼:

\`\`\`yaml
- uses: actions/setup-node@v4
  with:
    node-version: 22
    cache: pnpm   # was: actions/cache on ~/.npm (:hl1[코드 안 그대로])
\`\`\`

:hl2[\`ci/cache-fix\` 브랜치에서 돌려 보니 설치 41초, 전체 8분 05초로 돌아왔어.]{.ok}

### 주의할 것

- :hl2[합친 직후 첫 실행은 캐시가 비어 있어서 여전히 느려(약 12분).]{.warn} 정상이니 되돌리지 마.
- :hl3[야간 워크플로에도 캐시 단계가 따로 있어] {.warning}. \`nightly.yml\`도 똑같이 고쳐야 해.
- :hl1[셋째 결론 표시는 자동으로 핵심 단계로 낮춰져.]`;

const EDGE_KO = `먼저 확인부터 하면 :hl1[\`setup-node\`에 캐시를 맡기고 손으로 만든 캐시 단계는 지우면 돼.] 나머지 설정은 그대로 두고 두 줄만 바꾸면 끝나.

- :hl1[목록 안의 결론도 같은 모양이어야 해.] 뒤에 보통 글이 이어져.
- 앞 글이 이어지다가 :hl2[첫 실행은 캐시가 비어 있어서 느리고 \`nightly.yml\`도 고쳐야 해]{.warn}.
- 짧은 것: :hl2[끝]{.ok} · :hl3[보조 주의]{.warn} · :hl3[보조 좋음]{.ok} · :hl2[기본]`;

async function settleFrames(count = 6) {
  await document.fonts.ready;
  await act(async () => {
    for (let frame = 0; frame < count; frame += 1) {
      await new Promise<void>((resolve) => requestAnimationFrame(() => resolve()));
    }
  });
}

async function set(patch: Parameters<typeof updateClientSettings>[0]) {
  await act(async () => {
    expect(await updateClientSettings(patch)).toBe(true);
  });
  await settleFrames(2);
}

/** Mounts one answer on the chat surface, with the browser language set to Korean. */
async function withAnswer(
  theme: "dark" | "light",
  width: number,
  answer: ReactNode,
  run: (host: HTMLElement) => Promise<void>,
) {
  await page.viewport(900, 980);
  const html = document.documentElement;
  const prevLang = html.lang;
  localStorage.clear();
  __resetClientSettingsForTests();
  setTheme(theme);
  html.lang = "ko";
  applyAppearanceDom();
  const host = document.createElement("div");
  host.setAttribute("data-v1", "");
  host.style.cssText = `width: ${width}px; padding: 24px 36px; background: var(--goat2-canvas); color: var(--goat2-ink); font-family: var(--font-sans);`;
  document.body.append(host);
  const root = createRoot(host);
  try {
    await act(async () => root.render(answer));
    await settleFrames();
    await run(host);
  } finally {
    act(() => root.unmount());
    host.remove();
    localStorage.clear();
    __resetClientSettingsForTests();
    __resetAppearancePrefsForTests();
    __resetThemeStoreForTests();
    html.lang = prevLang;
  }
}

const markIn = (host: HTMLElement) => (level: 1 | 2 | 3, tone?: "key" | "ok" | "warn") =>
  host.querySelector<HTMLElement>(
    `mark[data-answer-highlight="${level}"]${tone ? `[data-answer-highlight-tone="${tone}"]` : ""}`,
  )!;
const icon = (el: HTMLElement) => getComputedStyle(el, "::before").maskImage;

/** The color of a key point, detail or caution line or outline. A Plate detail has none: only a faint plate. */
function lineColor(el: HTMLElement): string | undefined {
  const style = getComputedStyle(el);
  return /rgba?\([^)]*\)/.exec(`${style.backgroundImage} ${style.boxShadow}`)?.[0];
}

type Rgb = readonly [number, number, number];

/** Paints CSS backgrounds over each other on a canvas and reads one pixel, so alpha, gradients and SVGs all count. */
async function paint(at: number, ...layers: readonly string[]): Promise<Rgb> {
  const canvas = document.createElement("canvas");
  canvas.width = 100;
  canvas.height = 20;
  const context = canvas.getContext("2d", { willReadFrequently: true })!;
  for (const layer of layers) {
    const url = /url\("(data:[^"]*)"\)/.exec(layer)?.[1];
    if (url) {
      const image = new Image(100, 20);
      image.src = url;
      await image.decode();
      context.drawImage(image, 0, 0, 100, 20);
    } else if (layer.startsWith("linear-gradient(90deg")) {
      const gradient = context.createLinearGradient(0, 0, 100, 0);
      for (const [, color, offset] of layer.matchAll(/(rgba?\([^)]*\)) ([\d.]+)%/g)) {
        gradient.addColorStop(Number(offset) / 100, color!);
      }
      context.fillStyle = gradient;
      context.fillRect(0, 0, 100, 20);
    } else {
      context.fillStyle = layer;
      context.fillRect(0, 0, 100, 20);
    }
  }
  const [r, g, b] = context.getImageData(at, 10, 1, 1).data;
  return [r!, g!, b!];
}

function contrast(a: Rgb, b: Rgb): number {
  const luminance = (rgb: Rgb) => {
    const [r, g, blue] = rgb.map((v) => v / 255).map((v) => (v <= 0.04045 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4));
    return 0.2126 * r! + 0.7152 * g! + 0.0722 * blue!;
  };
  const [hi, lo] = [luminance(a), luminance(b)].sort((x, y) => y - x);
  return (hi! + 0.05) / (lo! + 0.05);
}

for (const theme of ["dark", "light"] as const) {
  it(`paints the levels each intensity asks for and keeps marks out of the text in ${theme}`, async () => {
    const client = new HostClient(new FakeHost(demoWorld(), {}), {
      outbox: memoryStorage(),
      cache: null,
      demo: "test",
    });
    await withAnswer(
      theme,
      440,
      <HostProvider value={{ client, now: () => new Date(), desktop: false, build: null }}>
        <V1BotMarkdown text={SAMPLE_KO} streaming={false} streamingId={`hl-browser-${theme}`} />
      </HostProvider>,
      async (host) => {
        // The third conclusion is painted as a key point.
        expect(host.querySelectorAll('mark[data-answer-highlight="1"]')).toHaveLength(2);
        expect(host.querySelectorAll('mark[data-answer-highlight="2"]')).toHaveLength(4);
        expect(host.textContent).not.toMatch(/:hl[23]\[|\{\.(?:ok|warn|warning)\}/);
        expect(host.textContent).toContain(":hl1[코드 안 그대로]");

        const mark = markIn(host);
        const painted = () => ({
          conclusion: getComputedStyle(mark(1)).fontWeight === "700",
          key: icon(mark(2, "warn")) !== "none",
          detail: icon(mark(3, "ok")) !== "none",
        });
        for (const highlightTheme of ANSWER_HIGHLIGHT_THEMES) {
          await set({ answerHighlightTheme: highlightTheme });
          for (const [level, expected] of [
            ["off", { conclusion: false, key: false, detail: false }],
            ["low", { conclusion: true, key: false, detail: false }],
            ["med", { conclusion: true, key: true, detail: false }],
            ["high", { conclusion: true, key: true, detail: true }],
          ] as const satisfies readonly (readonly [AnswerHighlightIntensity, object])[]) {
            await set({ answerHighlightIntensity: level });
            expect(painted(), `${highlightTheme} ${level}`).toEqual(expected);
          }
        }

        // Screen readers get the labels; find never matches them.
        expect(getComputedStyle(mark(1), "::before").content).toContain("결론: ");
        expect(getComputedStyle(mark(2, "warn"), "::before").content).toContain("주의: ");
        const { find } = window as unknown as { find: (query: string) => boolean };
        for (const label of ["결론:", "주의:", "좋음:"]) expect(find(label)).toBe(false);
      },
    );
  });

  it(`gives every color enough contrast in every theme in ${theme}`, async () => {
    await withAnswer(
      theme,
      560,
      <ChatMarkdown text={EDGE_KO} cwd={undefined} environmentId={GOAT2_ENVIRONMENT_ID} />,
      async (host) => {
        await set({ answerHighlightIntensity: "high" });
        const mark = markIn(host);
        // Threads paint answers on the canvas, bot chats in a bubble.
        const root = getComputedStyle(document.documentElement);
        const surfaces = ["--goat2-canvas", "--goat2-bot-bubble-bot"].map((token) => root.getPropertyValue(token).trim());
        expect(surfaces.every((surface) => surface.startsWith("#"))).toBe(true);
        const pick = (highlightTheme: AnswerHighlightTheme, colors: Partial<AnswerHighlightColors>) =>
          set({ answerHighlightTheme: highlightTheme, answerHighlightThemeColors: { [highlightTheme]: colors } });
        /** The lowest contrast of a line and its icon on either surface. */
        const lineContrast = async (el: HTMLElement) => {
          const line = lineColor(el);
          const colors = line ? [line] : [];
          if (icon(el) !== "none") colors.push(getComputedStyle(el, "::before").backgroundColor);
          expect(colors).not.toEqual([]);
          let lowest = Infinity;
          for (const surface of surfaces) {
            for (const color of colors) {
              lowest = Math.min(lowest, contrast(await paint(50, surface, color), await paint(50, surface)));
            }
          }
          return lowest;
        };

        for (const highlightTheme of ANSWER_HIGHLIGHT_THEMES) {
          const seen = { conclusion: new Set<string>(), underline: new Set<string>(), warning: new Set<string>() };
          for (const conclusion of ANSWER_HIGHLIGHT_COLORS) {
            await pick(highlightTheme, { conclusion });
            const style = getComputedStyle(mark(1));
            const code = getComputedStyle(mark(1).querySelector("code")!);
            // Band draws only its two edges as images; the wash behind the words is the background color.
            const edge = highlightTheme === "band" ? lineColor(mark(1)) : undefined;
            const band = edge || style.backgroundImage === "none" ? style.backgroundColor : style.backgroundImage;
            seen.conclusion.add(band);
            for (const surface of surfaces) {
              if (edge) {
                const seenEdge = contrast(await paint(50, surface, edge), await paint(50, surface));
                expect(seenEdge, `conclusion edge ${conclusion}`).toBeGreaterThanOrEqual(3);
              }
              for (const x of [4, 50, 96]) {
                const behind = await paint(x, surface, band);
                const label = `${highlightTheme} conclusion ${conclusion} on ${surface} at ${x}`;
                expect(contrast(await paint(x, style.color), behind), label).toBeGreaterThanOrEqual(4.5);
                const chip = await paint(x, `rgb(${behind.join(" ")})`, code.backgroundColor);
                expect(contrast(await paint(x, code.color), chip), `${label} code`).toBeGreaterThanOrEqual(4.5);
              }
            }
          }
          for (const underline of ANSWER_HIGHLIGHT_COLORS) {
            await pick(highlightTheme, { underline });
            seen.underline.add(lineColor(mark(2, "key"))!);
            expect(lineColor(mark(3, "ok"))).toBe(highlightTheme === "plate" ? undefined : lineColor(mark(2, "key")));
            for (const el of [mark(2, "key"), mark(2, "ok"), mark(3, "ok")]) {
              expect(await lineContrast(el), `${highlightTheme} underline ${underline}`).toBeGreaterThanOrEqual(3);
            }
          }
          for (const warning of ANSWER_HIGHLIGHT_WARNING_COLORS) {
            await pick(highlightTheme, { warning });
            seen.warning.add(lineColor(mark(2, "warn"))!);
            for (const el of [mark(2, "warn"), mark(3, "warn")]) {
              expect(await lineContrast(el), `${highlightTheme} caution ${warning}`).toBeGreaterThanOrEqual(3);
            }
          }
          // Every choice changes what is painted, and a caution keeps its own icon.
          expect([seen.conclusion.size, seen.underline.size, seen.warning.size]).toEqual([7, 7, 3]);
          expect(icon(mark(2, "warn"))).not.toBe(icon(mark(2, "ok")));
          expect(icon(mark(2, "key"))).toBe("none");
        }
      },
    );
  });

  it(`draws a conclusion that opens a paragraph as one block and paints any other line by line in ${theme}`, async () => {
    const LEAD = ":hl1[결론이 문단 맨 앞이면 두 줄이 되어도 한 덩어리로 보여야 하고 줄마다 나뉘면 안 돼.] 이어지는 글이야.";
    const INLINE = "먼저 말하면 :hl1[결론이 문장 중간이면 문단이 아니라 결론 글자만 줄마다 칠해야 해.] 이어지는 글이야.";
    await withAnswer(
      theme,
      420,
      <div data-bot-polish="">
        <div data-bot-calm-timeline="">
          <div data-timeline-row-kind="message" data-message-role="assistant">
            <div>
              <div data-thread-find-text="">
                <ChatMarkdown text={`${LEAD}\n\n${INLINE}`} cwd={undefined} environmentId={GOAT2_ENVIRONMENT_ID} />
              </div>
            </div>
          </div>
        </div>
      </div>,
      async (host) => {
        await set({ answerHighlightIntensity: "low" });
        const [lead, inline] = host.querySelectorAll<HTMLElement>('mark[data-answer-highlight="1"]');
        const bubble = host.querySelector<HTMLElement>("[data-thread-find-text]")!;
        for (const highlightTheme of ANSWER_HIGHLIGHT_THEMES) {
          await set({ answerHighlightTheme: highlightTheme });
          const block = highlightTheme !== "highlighter";
          expect(getComputedStyle(lead!).display, highlightTheme).toBe(block ? "block" : "inline");
          expect(getComputedStyle(inline!).display, highlightTheme).toBe("inline");
          const tops = new Set([...inline!.getClientRects()].map((rect) => Math.round(rect.top)));
          expect(tops.size, highlightTheme).toBeGreaterThan(1);
          if (!block) continue;
          const box = lead!.getBoundingClientRect();
          const around = bubble.getBoundingClientRect();
          expect(box.height, highlightTheme).toBeGreaterThan(50);
          // Band touches the bubble's border on both sides; Plate stays inside its padding.
          const gap = highlightTheme === "band" ? 1 : 15;
          expect(box.left - around.left, highlightTheme).toBeCloseTo(gap, 0);
          if (highlightTheme === "band") expect(around.right - box.right).toBeCloseTo(gap, 0);
          else expect(around.right - box.right).toBeGreaterThanOrEqual(gap - 0.5);
        }
        // Off leaves the paragraph exactly as plain text.
        await set({ answerHighlightIntensity: "off" });
        expect(getComputedStyle(lead!).display).toBe("inline");
      },
    );
  });

  it(`copies only the words and never leaves an empty plate or a lone icon on a line in ${theme}`, async () => {
    await withAnswer(
      theme,
      560,
      <ChatMarkdown text={EDGE_KO} cwd={undefined} environmentId={GOAT2_ENVIRONMENT_ID} />,
      async (host) => {
        for (const highlightTheme of ANSWER_HIGHLIGHT_THEMES) {
          await set({ answerHighlightTheme: highlightTheme, answerHighlightIntensity: "high" });
          const selection = window.getSelection()!;
          selection.selectAllChildren(host);
          const copied = selection.toString();
          selection.removeAllRanges();
          expect(copied).toContain("짧은 것: 끝 · 보조 주의 · 보조 좋음 · 기본");
          expect(copied).not.toMatch(/[\u2060\u200B]|결론:|주의:|좋음:/);

          for (let width = 240; width <= 560; width += 8) {
            host.style.width = `${width}px`;
            for (const el of host.querySelectorAll<HTMLElement>("mark[data-answer-highlight]")) {
              // The icon and the text beside it are separate rects of one line: measure per line.
              const lines = new Map<number, number>();
              for (const rect of el.getClientRects()) {
                const line = Math.round(rect.top);
                lines.set(line, (lines.get(line) ?? 0) + rect.width);
              }
              const label = `${highlightTheme} ${width}px "${el.textContent}"`;
              if (el.dataset.answerHighlight === "1") {
                expect(Math.min(...lines.values()), label).toBeGreaterThan(16);
              } else if (el.dataset.answerHighlightTone !== "key") {
                expect([...lines][0]![1], label).toBeGreaterThan(20);
              }
            }
            expect(host.scrollWidth, `${highlightTheme} ${width}px`).toBeLessThanOrEqual(host.clientWidth);
          }
          host.style.width = "560px";
        }
      },
    );
  });
}
