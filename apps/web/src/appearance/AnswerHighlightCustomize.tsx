// "Customize" under Highlight theme: conclusion, underline and caution color. The same three rows for every theme;
// each starts at the theme's own color and is remembered for that theme only.
import { useState, type ReactNode } from "react";
import {
  ANSWER_HIGHLIGHT_COLORS,
  ANSWER_HIGHLIGHT_THEME_DEFAULT_COLORS,
  ANSWER_HIGHLIGHT_WARNING_COLORS,
  type AnswerHighlightColor,
  type AnswerHighlightColors,
  type AnswerHighlightTheme,
  type AnswerHighlightWarningColor,
} from "@goat2/contracts";
import { ChevronRightIcon } from "~/components/solar";
import { Button } from "../components/ui/button";
import { Collapsible, CollapsiblePanel, CollapsibleTrigger } from "../components/ui/collapsible";
import { useWebT, type WebTranslationKey } from "../i18n/index.ts";
import { cn } from "../lib/utils";
import { answerHighlightThemeAttributes, hasCustomAnswerHighlightColors } from "./answerHighlightTheme.ts";
import { HighlightRadioGroup } from "./HighlightRadioGroup.tsx";

type AnyColor = AnswerHighlightColor | AnswerHighlightWarningColor;

const COLOR_LABEL_KEYS: Readonly<Record<AnyColor, WebTranslationKey>> = {
  lime: "settings.appearance.answerHighlights.color.lime",
  mono: "settings.appearance.answerHighlights.color.mono",
  amber: "settings.appearance.answerHighlights.color.amber",
  buttercream: "settings.appearance.answerHighlights.color.buttercream",
  "amber-glass": "settings.appearance.answerHighlights.color.amberGlass",
  sunset: "settings.appearance.answerHighlights.color.sunset",
  mint: "settings.appearance.answerHighlights.color.mint",
  orange: "settings.appearance.answerHighlights.color.orange",
  red: "settings.appearance.answerHighlights.color.red",
  yellow: "settings.appearance.answerHighlights.color.yellow",
};

const PART_LABEL_KEYS: Readonly<Record<keyof AnswerHighlightColors, WebTranslationKey>> = {
  conclusion: "settings.appearance.answerHighlights.part.conclusion",
  underline: "settings.appearance.answerHighlights.part.underline",
  warning: "settings.appearance.answerHighlights.part.warning",
};

export function AnswerHighlightCustomize({
  theme,
  colors,
  disabled,
  onChange,
  onReset,
}: {
  theme: AnswerHighlightTheme;
  colors: AnswerHighlightColors;
  disabled: boolean;
  onChange: (changed: Partial<AnswerHighlightColors>) => void;
  onReset: () => void;
}) {
  const webT = useWebT();
  const [open, setOpen] = useState(false);

  const colorRow = <P extends keyof AnswerHighlightColors>(
    part: P,
    options: readonly AnswerHighlightColors[P][],
    sample: (sampleText: string) => ReactNode,
  ) => {
    const label = webT(PART_LABEL_KEYS[part]);
    return (
      <div data-answer-highlight-part={part} className="flex flex-col gap-1.5 sm:flex-row sm:items-center sm:gap-3">
        <div className="shrink-0 sm:w-24">
          <div className="text-xs font-medium text-foreground">{label}</div>
          <div className="text-xs text-muted-foreground">
            {webT("settings.appearance.answerHighlights.defaultColor", {
              color: webT(COLOR_LABEL_KEYS[ANSWER_HIGHLIGHT_THEME_DEFAULT_COLORS[theme][part]]),
            })}
          </div>
        </div>
        <HighlightRadioGroup
          options={options}
          value={colors[part]}
          disabled={disabled}
          label={label}
          onSelect={(color) => onChange({ [part]: color })}
          className="grid min-w-0 flex-1 grid-cols-4 gap-1.5 sm:grid-cols-7"
          optionClassName="items-center gap-1 px-1 py-1.5"
        >
          {(color) => (
            <>
              <span
                aria-hidden="true"
                data-hl="high"
                {...answerHighlightThemeAttributes(theme, { ...colors, [part]: color })}
                className="chat-markdown flex h-7 w-full items-center justify-center overflow-hidden rounded-md bg-background text-sm text-foreground"
              >
                {sample(webT("settings.appearance.answerHighlights.colorSample"))}
              </span>
              <span className="max-w-full text-center text-xs text-foreground">{webT(COLOR_LABEL_KEYS[color])}</span>
            </>
          )}
        </HighlightRadioGroup>
      </div>
    );
  };

  return (
    <Collapsible open={open} onOpenChange={setOpen} data-answer-highlight-customize="" className="mb-2">
      <CollapsibleTrigger className="-mx-2 flex min-h-9 w-[calc(100%+1rem)] items-center gap-2 rounded-md px-2 text-left outline-none focus-visible:ring-2 focus-visible:ring-inset focus-visible:ring-ring">
        <ChevronRightIcon
          aria-hidden
          className={cn(
            "size-4 shrink-0 text-muted-foreground transition-transform duration-150 motion-reduce:transition-none",
            open && "rotate-90",
          )}
        />
        <span className="shrink-0 text-sm font-medium">
          {webT("settings.appearance.answerHighlights.customize")}
        </span>
        <span className="min-w-0 truncate text-xs text-muted-foreground">
          {(["conclusion", "underline", "warning"] as const)
            .map((part) => `${webT(PART_LABEL_KEYS[part])} ${webT(COLOR_LABEL_KEYS[colors[part]])}`)
            .join(" · ")}
        </span>
      </CollapsibleTrigger>
      <CollapsiblePanel>
        <div className="flex flex-col gap-3 pt-2 pb-1">
          {colorRow("conclusion", ANSWER_HIGHLIGHT_COLORS, (text) => (
            <mark data-answer-highlight="1">{text}</mark>
          ))}
          {colorRow("underline", ANSWER_HIGHLIGHT_COLORS, (text) => (
            <mark data-answer-highlight="2" data-answer-highlight-tone="key">{text}</mark>
          ))}
          {colorRow("warning", ANSWER_HIGHLIGHT_WARNING_COLORS, (text) => (
            <mark data-answer-highlight="2" data-answer-highlight-tone="warn">{text}</mark>
          ))}
          <Button
            size="xs"
            variant="outline"
            className="self-start"
            disabled={disabled || !hasCustomAnswerHighlightColors(theme, colors)}
            onClick={onReset}
          >
            {webT("settings.appearance.answerHighlights.resetThemeColors")}
          </Button>
        </div>
      </CollapsiblePanel>
    </Collapsible>
  );
}
