// Settings > Appearance > Interface: Highlight intensity (Off/Low/Medium/High) and Highlight theme (Highlighter/Plate/Band)
// with a live ChatMarkdown preview. A theme sets shapes and colors at once; Customize inside it changes colors.
import ReactMarkdown from "react-markdown";
import {
  ANSWER_HIGHLIGHT_INTENSITIES,
  ANSWER_HIGHLIGHT_THEMES,
  DEFAULT_ANSWER_HIGHLIGHT_INTENSITY,
  type AnswerHighlightIntensity,
  type AnswerHighlightTheme,
} from "@goat2/contracts";
import {
  CHAT_MARKDOWN_REHYPE_PLUGINS,
  CHAT_MARKDOWN_REMARK_PLUGINS,
} from "../lib/markdownPipeline.ts";
import "../components/chat/recessedPrecisionChat.css";
import { SettingResetButton, SettingsRow } from "../components/settings/settingsLayout";
import { toastManager } from "../components/ui/toast";
import { Toggle, ToggleGroup } from "../components/ui/toggle-group";
import { useOptionalHostClient } from "../host/HostProvider.tsx";
import { updateClientSettings, useClientSettings } from "../hooks/useSettings";
import { useWebT, type WebTranslationKey } from "../i18n/index.ts";
import { AnswerHighlightCustomize } from "./AnswerHighlightCustomize.tsx";
import { tellHostAnswerHighlights } from "./answerHighlightHost.ts";
import { answerHighlightColors, answerHighlightThemeAttributes } from "./answerHighlightTheme.ts";
import { HighlightRadioGroup } from "./HighlightRadioGroup.tsx";

const INTENSITY_LABEL_KEYS: Readonly<Record<AnswerHighlightIntensity, WebTranslationKey>> = {
  off: "settings.appearance.answerHighlights.level.off",
  low: "settings.appearance.answerHighlights.level.low",
  med: "settings.appearance.answerHighlights.level.med",
  high: "settings.appearance.answerHighlights.level.high",
};

const THEME_LABEL_KEYS: Readonly<Record<AnswerHighlightTheme, WebTranslationKey>> = {
  highlighter: "settings.appearance.answerHighlights.theme.highlighter",
  plate: "settings.appearance.answerHighlights.theme.plate",
  band: "settings.appearance.answerHighlights.theme.band",
};

function isIntensity(value: unknown): value is AnswerHighlightIntensity {
  return (
    typeof value === "string" &&
    (ANSWER_HIGHLIGHT_INTENSITIES as readonly string[]).includes(value)
  );
}

export function AppearanceAnswerHighlightsRows() {
  const webT = useWebT();
  const client = useOptionalHostClient();
  const intensity = useClientSettings((s) => s.answerHighlightIntensity);
  const theme = useClientSettings((s) => s.answerHighlightTheme);
  const themeColors = useClientSettings((s) => s.answerHighlightThemeColors);
  const colors = answerHighlightColors(theme, themeColors);
  const highlightsOff = intensity === "off";

  const setIntensity = async (next: AnswerHighlightIntensity) => {
    const saved = await updateClientSettings({ answerHighlightIntensity: next });
    if (!saved || !client) return;
    const told = await tellHostAnswerHighlights(client, next !== "off");
    if (!told.ok) {
      toastManager.add({ type: "error", title: webT("settings.general.toast.notSaved"), description: told.error });
    }
  };

  return (
    <>
      <SettingsRow
        id="answer-highlight-intensity"
        title={webT("settings.appearance.answerHighlights.title")}
        description={webT("settings.appearance.answerHighlights.description")}
        resetAction={
          intensity !== DEFAULT_ANSWER_HIGHLIGHT_INTENSITY ? (
            <SettingResetButton
              label={webT("settings.appearance.answerHighlights.resetLabel")}
              onClick={() => void setIntensity(DEFAULT_ANSWER_HIGHLIGHT_INTENSITY)}
            />
          ) : null
        }
        control={
          <ToggleGroup
            aria-label={webT("settings.appearance.answerHighlights.ariaLabel")}
            variant="segmented"
            value={[intensity]}
            onValueChange={(next) => {
              const picked = next[0];
              if (isIntensity(picked)) void setIntensity(picked);
            }}
          >
            {ANSWER_HIGHLIGHT_INTENSITIES.map((level) => (
              <Toggle
                key={level}
                value={level}
                data-answer-highlight-intensity={level}
              >
                {webT(INTENSITY_LABEL_KEYS[level])}
              </Toggle>
            ))}
          </ToggleGroup>
        }
      />

      <SettingsRow
        id="answer-highlight-theme"
        title={webT("settings.appearance.answerHighlights.themeTitle")}
        description={webT("settings.appearance.answerHighlights.themeDescription")}
      >
        <HighlightRadioGroup
          options={ANSWER_HIGHLIGHT_THEMES}
          value={theme}
          disabled={highlightsOff}
          label={webT("settings.appearance.answerHighlights.themeTitle")}
          onSelect={(next) => void updateClientSettings({ answerHighlightTheme: next })}
          className="grid grid-cols-[repeat(auto-fit,minmax(12.5rem,1fr))] gap-2 pt-3 pb-2"
          optionClassName="gap-1.5 px-2.5 py-2 text-left"
        >
          {(option) => (
            <>
              <span
                aria-hidden="true"
                data-hl="high"
                {...answerHighlightThemeAttributes(option, answerHighlightColors(option, themeColors))}
                className="chat-markdown flex h-24 w-full flex-col justify-center gap-2.5 overflow-hidden rounded-md border border-border/50 bg-background px-3 text-sm whitespace-nowrap text-foreground [--hl-bleed:0.75rem]"
              >
                <span>
                  <mark data-answer-highlight="1" data-answer-highlight-lead="whole">
                    {webT("settings.appearance.answerHighlights.themeSample.conclusion")}
                  </mark>
                </span>
                <span className="flex gap-2 text-xs">
                  <mark data-answer-highlight="2" data-answer-highlight-tone="key">
                    {webT("settings.appearance.answerHighlights.themeSample.underline")}
                  </mark>
                  <mark data-answer-highlight="2" data-answer-highlight-tone="warn">
                    {webT("settings.appearance.answerHighlights.themeSample.warning")}
                  </mark>
                </span>
              </span>
              <span className="truncate text-xs font-medium text-foreground">{webT(THEME_LABEL_KEYS[option])}</span>
            </>
          )}
        </HighlightRadioGroup>

        <div
          data-answer-highlight-preview=""
          className="mt-1 mb-2 rounded-lg border border-border bg-background px-3.5 py-2.5 [--hl-bleed:0.875rem]"
        >
          <div className="mb-1.5 text-xs font-medium text-muted-foreground">
            {webT("settings.appearance.answerHighlights.previewLabel")}
          </div>
          <div
            className="chat-markdown w-full min-w-0 space-y-2 text-sm leading-relaxed text-foreground/92 [overflow-wrap:anywhere]"
            data-hl={intensity}
            {...answerHighlightThemeAttributes(theme, colors)}
          >
            <ReactMarkdown
              remarkPlugins={CHAT_MARKDOWN_REMARK_PLUGINS}
              rehypePlugins={CHAT_MARKDOWN_REHYPE_PLUGINS}
            >
              {webT("settings.appearance.answerHighlights.previewSample")}
            </ReactMarkdown>
          </div>
        </div>

        <AnswerHighlightCustomize
          theme={theme}
          colors={colors}
          disabled={highlightsOff}
          onChange={(changed) =>
            void updateClientSettings({
              answerHighlightThemeColors: { ...themeColors, [theme]: { ...themeColors[theme], ...changed } },
            })
          }
          onReset={() =>
            void updateClientSettings({ answerHighlightThemeColors: { ...themeColors, [theme]: {} } })
          }
        />
      </SettingsRow>
    </>
  );
}
