// @vitest-environment jsdom
import { afterEach, beforeEach, describe, expect, it } from "vitest";
import { __resetClientSettingsForTests, getClientSettings, updateClientSettings } from "./useSettings";

const CLIENT_SETTINGS_KEY = "goat2:v1-client-settings";

function reset() {
  localStorage.clear();
  __resetClientSettingsForTests();
}
beforeEach(reset);
afterEach(reset);

const stored = (settings: object) => {
  localStorage.setItem(CLIENT_SETTINGS_KEY, JSON.stringify(settings));
  __resetClientSettingsForTests();
};
const current = () => {
  const { answerHighlightIntensity, answerHighlightTheme, answerHighlightThemeColors } = getClientSettings();
  return [answerHighlightIntensity, answerHighlightTheme, answerHighlightThemeColors];
};

describe("answer highlight client settings", () => {
  it("starts at low with the Highlighter theme and keeps changes across a reload", async () => {
    expect(current()).toEqual(["low", "highlighter", {}]);
    const answerHighlightThemeColors = { plate: { conclusion: "mint", warning: "red" } } as const;
    expect(
      await updateClientSettings({
        answerHighlightIntensity: "high",
        answerHighlightTheme: "plate",
        answerHighlightThemeColors,
      }),
    ).toBe(true);
    __resetClientSettingsForTests();
    expect(current()).toEqual(["high", "plate", answerHighlightThemeColors]);
  });

  it("reads unknown or broken stored values as the defaults without losing the valid ones", () => {
    stored({ answerHighlightIntensity: "blinding", answerHighlightTheme: "plate" });
    expect(current()).toEqual(["low", "plate", {}]);

    stored({
      answerHighlightIntensity: "med",
      answerHighlightTheme: "a-theme-from-a-newer-version",
      answerHighlightThemeColors: { plate: { underline: "sunset" } },
    });
    expect(current()).toEqual(["med", "highlighter", { plate: { underline: "sunset" } }]);

    for (const broken of [null, "mint", { plate: "mint" }, { plate: { conclusion: "ultraviolet" } }]) {
      stored({ answerHighlightTheme: "plate", answerHighlightThemeColors: broken });
      expect(current()).toEqual(["low", "plate", {}]);
    }
  });

  it("rejects unknown values", async () => {
    for (const patch of [
      { answerHighlightIntensity: "blinding" },
      { answerHighlightTheme: "neon" },
      { answerHighlightThemeColors: { plate: { warning: "mint" } } },
    ]) {
      expect(await updateClientSettings(patch as never)).toBe(false);
    }
    expect(current()).toEqual(["low", "highlighter", {}]);
  });
});
