import { renderCodexDirectivesForCopy } from "@goat2/shared/codexMarkdownDirectives";
import { stripAnswerHighlightsForCopy } from "@goat2/shared/markdownAnswerHighlights";

export function resolveAssistantMessageCopyState({
  text,
  showCopyButton,
  streaming,
}: {
  text: string | null;
  showCopyButton: boolean;
  streaming: boolean;
}) {
  const hasText = text !== null && text.trim().length > 0;
  const visible = showCopyButton && hasText && !streaming;
  return {
    text: hasText
      ? visible
        ? stripAnswerHighlightsForCopy(renderCodexDirectivesForCopy(text))
        : text
      : null,
    visible,
  };
}
