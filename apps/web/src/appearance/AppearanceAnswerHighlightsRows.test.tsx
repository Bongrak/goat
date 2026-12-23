// @vitest-environment jsdom
import { act, createElement } from "react";
import { createRoot } from "react-dom/client";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { DEFAULT_CLIENT_SETTINGS } from "@goat2/contracts";
import { AppearanceSettingsScreen } from "../AppearanceSettingsScreen.tsx";
import {
  __resetAppearancePrefsForTests,
} from "../hooks/useAppearancePrefs.ts";
import {
  __resetClientSettingsForTests,
  __setClientSettingsForTests,
  getClientSettings,
} from "../hooks/useSettings.ts";
import { __resetThemeStoreForTests } from "../hooks/useTheme.ts";
import { __resetThemePaletteForTests } from "../appearanceThemeImport.ts";
import { loadWebLocale, setWebLocaleForTest } from "../i18n/index.ts";
import { V1I18n } from "../i18n.tsx";
import { setGoat2Location } from "../npm-shims/tanstack-react-router.tsx";
import { SETTINGS_APPEARANCE_PATH } from "../settings/SettingsMode.tsx";
import { searchSettingsNav } from "../settings/SettingsNav.tsx";
import { LIVE_SETTINGS_SEARCH_ITEMS, searchSettings } from "../components/settings/settingsSearch.ts";
import { GhosttyTerminalSurface } from "../terminal/ghostty/surface";

(globalThis as Record<string, unknown>).IS_REACT_ACT_ENVIRONMENT = true;

let cleanup: (() => void) | null = null;
let disposeClientSettings: Disposable | null = null;

beforeEach(() => {
  localStorage.clear();
  setWebLocaleForTest(null);
  document.documentElement.lang = "en";
  __resetThemeStoreForTests();
  __resetAppearancePrefsForTests();
  __resetThemePaletteForTests();
  disposeClientSettings = __setClientSettingsForTests({ ...DEFAULT_CLIENT_SETTINGS });
  setGoat2Location({ pathname: SETTINGS_APPEARANCE_PATH, hash: "", search: {}, state: {} });
  vi.spyOn(GhosttyTerminalSurface, "create").mockImplementation(
    () => new Promise<GhosttyTerminalSurface>(() => {}),
  );
  if (typeof globalThis.ResizeObserver === "undefined") {
    globalThis.ResizeObserver = class {
      observe() {}
      unobserve() {}
      disconnect() {}
    };
  }
});

afterEach(() => {
  cleanup?.();
  cleanup = null;
  disposeClientSettings?.[Symbol.dispose]();
  disposeClientSettings = null;
  vi.restoreAllMocks();
  localStorage.clear();
  setWebLocaleForTest(null);
  document.documentElement.lang = "en";
  __resetThemeStoreForTests();
  __resetAppearancePrefsForTests();
  __resetClientSettingsForTests();
  document.body.innerHTML = "";
});

async function renderScreen() {
  const container = document.createElement("div");
  document.body.appendChild(container);
  const root = createRoot(container);
  await act(async () => {
    root.render(createElement(V1I18n, null, createElement(AppearanceSettingsScreen)));
  });
  await act(async () => {
    await Promise.resolve();
  });
  cleanup = () => {
    act(() => root.unmount());
    container.remove();
  };
  return container;
}

type Part = "conclusion" | "underline" | "warning";

/** The highlight rows by what a person sees: the theme cards, the fold, the color rows and the preview. */
function rows(container: HTMLElement) {
  const one = <T extends HTMLElement = HTMLButtonElement>(selector: string) => container.querySelector<T>(selector)!;
  const themeRow = "#answer-highlight-theme";
  const preview = () => one<HTMLElement>("[data-answer-highlight-preview] .chat-markdown").dataset;
  return {
    intensity: (level: string) => one(`button[data-answer-highlight-intensity="${level}"]`),
    theme: (theme: string) => one(`${themeRow} [data-answer-highlight-option="${theme}"]`),
    fold: () => one("[data-answer-highlight-customize] button[aria-expanded]"),
    parts: () =>
      [...container.querySelectorAll<HTMLElement>(`${themeRow} [data-answer-highlight-part]`)].map((part) => [
        part.dataset.answerHighlightPart,
        [...part.querySelectorAll<HTMLElement>("[role=radio]")].map((option) => option.dataset.answerHighlightOption),
      ]),
    color: (part: Part, color: string) =>
      one(`[data-answer-highlight-part="${part}"] [data-answer-highlight-option="${color}"]`),
    reset: () =>
      [...container.querySelectorAll("button")].find((button) => button.textContent === "Reset to theme colors")!,
    look: () => {
      const { hlTheme, hlConclusion, hlUnderline, hlWarning } = preview();
      return [hlTheme, hlConclusion, hlUnderline, hlWarning].join(" ");
    },
    level: () => preview().hl,
  };
}

const click = (element: HTMLElement) =>
  act(async () => {
    element.click();
    await Promise.resolve();
  });

function startWith(settings: Partial<typeof DEFAULT_CLIENT_SETTINGS>) {
  disposeClientSettings?.[Symbol.dispose]();
  disposeClientSettings = __setClientSettingsForTests({ ...DEFAULT_CLIENT_SETTINGS, ...settings });
}

const COLORS = ["lime", "mono", "amber", "buttercream", "amber-glass", "sunset", "mint"];

describe("Settings > Appearance > Answer highlights", () => {
  it("offers intensity and one theme row, with colors folded inside the theme", async () => {
    startWith({ answerHighlightIntensity: "low" });
    const container = await renderScreen();
    const ui = rows(container);
    expect([...container.querySelectorAll("[id^=answer-highlight]")].map((row) => row.id)).toEqual([
      "answer-highlight-intensity",
      "answer-highlight-theme",
    ]);
    expect(ui.look()).toBe("highlighter lime lime orange");
    expect(ui.fold().getAttribute("aria-expanded")).toBe("false");
    expect(ui.parts()).toEqual([]);

    await click(ui.intensity("high"));
    expect(ui.level()).toBe("high");
    expect(getClientSettings().answerHighlightIntensity).toBe("high");
  });

  it("applies a theme's own colors, remembers changed ones per theme, and resets only the current theme", async () => {
    startWith({ answerHighlightIntensity: "high" });
    const ui = rows(await renderScreen());
    await click(ui.fold());
    const allParts = [
      ["conclusion", COLORS],
      ["underline", COLORS],
      ["warning", ["orange", "red", "yellow"]],
    ];
    expect(ui.parts()).toEqual(allParts);
    expect(ui.reset().disabled).toBe(true);

    await click(ui.color("conclusion", "mint"));
    await click(ui.color("underline", "sunset"));
    await click(ui.color("warning", "red"));
    expect(ui.look()).toBe("highlighter mint sunset red");

    // The other theme brings its own defaults and offers the same three color rows.
    await click(ui.theme("plate"));
    expect(ui.look()).toBe("plate mono mono orange");
    expect(ui.parts()).toEqual(allParts);
    expect(ui.reset().disabled).toBe(true);
    await click(ui.color("conclusion", "amber"));
    await click(ui.color("underline", "lime"));
    await click(ui.color("warning", "yellow"));
    expect(ui.look()).toBe("plate amber lime yellow");

    await click(ui.theme("highlighter"));
    expect(ui.look()).toBe("highlighter mint sunset red");
    expect(ui.color("conclusion", "mint").getAttribute("aria-checked")).toBe("true");
    await click(ui.reset());
    expect(ui.look()).toBe("highlighter lime lime orange");
    expect(getClientSettings().answerHighlightThemeColors).toEqual({
      highlighter: {},
      plate: { conclusion: "amber", underline: "lime", warning: "yellow" },
    });
    await click(ui.theme("plate"));
    expect(ui.look()).toBe("plate amber lime yellow");
    await click(ui.theme("band"));
    expect(ui.look()).toBe("band amber amber orange");
    expect(ui.parts()).toEqual(allParts);
  });

  it("keeps the picked theme and colors after a restart", async () => {
    startWith({ answerHighlightIntensity: "high" });
    const ui = rows(await renderScreen());
    await click(ui.theme("plate"));
    await click(ui.fold());
    await click(ui.color("underline", "mint"));
    act(() => {
      disposeClientSettings?.[Symbol.dispose]();
      disposeClientSettings = null;
      __resetClientSettingsForTests();
    });
    expect(ui.look()).toBe("plate mono mint orange");
  });

  it("moves through theme cards and colors with the arrow keys", async () => {
    startWith({ answerHighlightIntensity: "high" });
    const ui = rows(await renderScreen());
    const press = (element: HTMLElement, key: string) =>
      act(async () => {
        element.dispatchEvent(new KeyboardEvent("keydown", { key, bubbles: true, cancelable: true }));
        await Promise.resolve();
      });
    await press(ui.theme("highlighter"), "ArrowRight");
    expect(ui.look()).toBe("plate mono mono orange");
    expect(document.activeElement).toBe(ui.theme("plate"));
    await press(ui.theme("plate"), "End");
    expect(ui.look()).toBe("band amber amber orange");
    await press(ui.theme("band"), "ArrowLeft");
    await click(ui.fold());
    await press(ui.color("warning", "orange"), "End");
    expect(ui.look()).toBe("plate mono mono yellow");
    await press(ui.color("warning", "yellow"), "ArrowRight");
    expect(ui.look()).toBe("plate mono mono orange");
  });

  it("turns the theme and color choices off with the highlights and back on", async () => {
    startWith({ answerHighlightIntensity: "low", answerHighlightThemeColors: { highlighter: { warning: "red" } } });
    const ui = rows(await renderScreen());
    await click(ui.fold());
    const disabled = () => [ui.theme("plate"), ui.color("warning", "yellow"), ui.reset()].map((b) => b.disabled);
    expect(disabled()).toEqual([false, false, false]);
    await click(ui.intensity("off"));
    expect(ui.level()).toBe("off");
    expect(disabled()).toEqual([true, true, true]);
    await click(ui.intensity("med"));
    expect(disabled()).toEqual([false, false, false]);
    expect(ui.look()).toBe("highlighter lime lime red");
  });

  it("renders Korean labels when the locale is ko", async () => {
    startWith({ answerHighlightIntensity: "high" });
    setWebLocaleForTest("ko");
    await loadWebLocale("ko");
    const container = await renderScreen();
    await click(rows(container).fold());
    for (const label of [
      ["강조 세기", "끄기", "소", "중", "대"],
      ["강조 테마", "형광펜", "판", "띠", "세부 설정", "결론 색", "밑줄 색", "경고 색", "기본 라임", "테마 기본값으로 되돌리기"],
      ["라임", "흑백", "앰버", "버터크림", "앰버 글래스", "선셋", "민트", "주황", "빨강", "노랑"],
    ].flat()) {
      expect(container.textContent).toContain(label);
    }
  });

  it("finds intensity and theme in Settings and Command Palette search, and leads color searches to the theme", async () => {
    const sidebar = (query: string) => searchSettingsNav(query).map((e) => e.targetId);
    const palette = (query: string) =>
      searchSettings(query, LIVE_SETTINGS_SEARCH_ITEMS)
        .filter((e) => e.to === "/settings/appearance")
        .map((e) => e.targetId);
    const check = (query: string, target: string) => {
      expect(sidebar(query), query).toContain(target);
      expect(palette(query), query).toContain(target);
    };

    check("answer highlights", "answer-highlight-intensity");
    check("highlight intensity", "answer-highlight-intensity");
    for (const query of ["highlight theme", "highlighter", "band", "highlight color", "underline color"]) {
      check(query, "answer-highlight-theme");
    }

    setWebLocaleForTest("ko");
    await loadWebLocale("ko");
    check("답변 강조", "answer-highlight-intensity");
    for (const query of ["강조 테마", "형광펜", "띠", "강조 색", "결론 색", "색"]) check(query, "answer-highlight-theme");
  });
});
