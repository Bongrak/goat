// The picked highlight theme and its three colors (conclusion, underline, caution). A theme brings its own default
// colors; colors changed under "Customize" are remembered per theme and win over them.
import {
  ANSWER_HIGHLIGHT_THEME_DEFAULT_COLORS,
  type AnswerHighlightColors,
  type AnswerHighlightTheme,
  type AnswerHighlightThemeColors,
} from "@goat2/contracts";
import { useClientSettings } from "../hooks/useSettings";

export function answerHighlightColors(
  theme: AnswerHighlightTheme,
  custom: AnswerHighlightThemeColors,
): AnswerHighlightColors {
  return { ...ANSWER_HIGHLIGHT_THEME_DEFAULT_COLORS[theme], ...custom[theme] };
}

export function hasCustomAnswerHighlightColors(
  theme: AnswerHighlightTheme,
  colors: AnswerHighlightColors,
): boolean {
  const defaults = ANSWER_HIGHLIGHT_THEME_DEFAULT_COLORS[theme];
  return (
    colors.conclusion !== defaults.conclusion ||
    colors.underline !== defaults.underline ||
    colors.warning !== defaults.warning
  );
}

/** Attributes for a `.chat-markdown` element: the CSS shapes come from the theme, its color tokens from the rest. */
export function answerHighlightThemeAttributes(
  theme: AnswerHighlightTheme,
  colors: AnswerHighlightColors,
) {
  return {
    "data-hl-theme": theme,
    "data-hl-conclusion": colors.conclusion,
    "data-hl-underline": colors.underline,
    "data-hl-warning": colors.warning,
  } as const;
}

export function useAnswerHighlightThemeAttributes() {
  const theme = useClientSettings((s) => s.answerHighlightTheme);
  const custom = useClientSettings((s) => s.answerHighlightThemeColors);
  return answerHighlightThemeAttributes(theme, answerHighlightColors(theme, custom));
}
