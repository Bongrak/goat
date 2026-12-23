import * as Effect from "effect/Effect";
import * as Schema from "effect/Schema";

export const ANSWER_HIGHLIGHT_INTENSITIES = ["off", "low", "med", "high"] as const;
export const AnswerHighlightIntensity = Schema.Literals(ANSWER_HIGHLIGHT_INTENSITIES);
export type AnswerHighlightIntensity = typeof AnswerHighlightIntensity.Type;
export const DEFAULT_ANSWER_HIGHLIGHT_INTENSITY: AnswerHighlightIntensity = "off";

// "Highlight theme" in Settings: one look for conclusions, underlines and cautions, with its own default colors.
export const ANSWER_HIGHLIGHT_THEMES = ["highlighter", "plate", "band"] as const;
export const AnswerHighlightTheme = Schema.Literals(ANSWER_HIGHLIGHT_THEMES);
export type AnswerHighlightTheme = typeof AnswerHighlightTheme.Type;
export const DEFAULT_ANSWER_HIGHLIGHT_THEME: AnswerHighlightTheme = "highlighter";

export const ANSWER_HIGHLIGHT_COLORS = [
  "lime",
  "mono",
  "amber",
  "buttercream",
  "amber-glass",
  "sunset",
  "mint",
] as const;
export const AnswerHighlightColor = Schema.Literals(ANSWER_HIGHLIGHT_COLORS);
export type AnswerHighlightColor = typeof AnswerHighlightColor.Type;

// Cautions pick from colors that read as a warning, so they never blend into the other two.
export const ANSWER_HIGHLIGHT_WARNING_COLORS = ["orange", "red", "yellow"] as const;
export const AnswerHighlightWarningColor = Schema.Literals(ANSWER_HIGHLIGHT_WARNING_COLORS);
export type AnswerHighlightWarningColor = typeof AnswerHighlightWarningColor.Type;

export interface AnswerHighlightColors {
  readonly conclusion: AnswerHighlightColor;
  readonly underline: AnswerHighlightColor;
  readonly warning: AnswerHighlightWarningColor;
}

export const ANSWER_HIGHLIGHT_THEME_DEFAULT_COLORS: Readonly<
  Record<AnswerHighlightTheme, AnswerHighlightColors>
> = {
  highlighter: { conclusion: "lime", underline: "lime", warning: "orange" },
  plate: { conclusion: "mono", underline: "mono", warning: "orange" },
  band: { conclusion: "amber", underline: "amber", warning: "orange" },
};

// Colors changed under "Customize", kept per theme. A missing color is the theme's default.
const AnswerHighlightCustomColors = Schema.Struct({
  conclusion: Schema.optionalKey(AnswerHighlightColor),
  underline: Schema.optionalKey(AnswerHighlightColor),
  warning: Schema.optionalKey(AnswerHighlightWarningColor),
});
export const AnswerHighlightThemeColors = Schema.Struct({
  highlighter: Schema.optionalKey(AnswerHighlightCustomColors),
  plate: Schema.optionalKey(AnswerHighlightCustomColors),
  band: Schema.optionalKey(AnswerHighlightCustomColors),
});
export type AnswerHighlightThemeColors = typeof AnswerHighlightThemeColors.Type;

// Spread into ClientSettingsSchema and ClientSettingsPatch, which sit at their code budget.
export const AnswerHighlightClientSettingFields = {
  answerHighlightIntensity: AnswerHighlightIntensity.pipe(
    Schema.withDecodingDefault(Effect.succeed(DEFAULT_ANSWER_HIGHLIGHT_INTENSITY)),
  ),
  answerHighlightTheme: AnswerHighlightTheme.pipe(
    Schema.withDecodingDefault(Effect.succeed(DEFAULT_ANSWER_HIGHLIGHT_THEME)),
  ),
  answerHighlightThemeColors: AnswerHighlightThemeColors.pipe(
    Schema.withDecodingDefault(Effect.succeed({})),
  ),
};

export const AnswerHighlightClientSettingPatchFields = {
  answerHighlightIntensity: Schema.optionalKey(AnswerHighlightIntensity),
  answerHighlightTheme: Schema.optionalKey(AnswerHighlightTheme),
  answerHighlightThemeColors: Schema.optionalKey(AnswerHighlightThemeColors),
};
