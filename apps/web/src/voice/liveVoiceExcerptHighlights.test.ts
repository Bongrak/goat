import { describe, expect, it } from "vitest";
import type { HostClient } from "../host/client.ts";
import { blankCard } from "../host/fakeHost.ts";
import {
  buildLiveVoiceContextDelta,
  buildLiveVoiceInitialItems,
  evaluateLiveVoiceToolCall,
} from "./liveVoiceContext.ts";
import { readLiveVoiceThreadPreview } from "./liveVoicePanelData.ts";

function fakeClientWithExcerpt(excerpt: string): HostClient {
  const card = {
    ...blankCard("t-hl", "user", "Highlight thread", "2026-12-21T10:00:00.000Z", {
      botId: null,
      parent: null,
      model: "m",
      cwd: "/",
    }),
    latestAnswerExcerpt: excerpt,
  };
  return {
    getSnapshot: () => ({
      state: {
        cards: { "t-hl": card },
        threads: {},
        bots: {},
      },
    }),
  } as unknown as HostClient;
}

describe("liveVoice latestAnswerExcerpt highlight stripping", () => {
  const raw = ":hl1[원인은 깨진 pnpm 캐시야.] :hl2[첫 실행 주의]{.warn} `:hl1[코드]` :hl1[중간에 잘린 결론";
  const expectedClean = "원인은 깨진 pnpm 캐시야. 첫 실행 주의 `:hl1[코드]` 중간에 잘린 결론";

  it("strips closed and truncated :hl markers in readLiveVoiceThreadPreview", () => {
    const client = fakeClientWithExcerpt(raw);
    const preview = readLiveVoiceThreadPreview(client, "t-hl");
    expect(preview?.excerpt).toBe(expectedClean);
  });

  it("strips closed and truncated :hl markers in initial items, context delta, and read_thread_status tool output", () => {
    const client = fakeClientWithExcerpt(raw);
    const source = {
      client,
      activeThreadId: "t-hl",
      activeBotId: null,
      activeBotName: null,
      mode: "thread_live" as const,
    };

    const initialText = buildLiveVoiceInitialItems(source)
      .map((item) => item.text)
      .join("\n");
    expect(initialText).toContain("원인은 깨진 pnpm 캐시야. 첫 실행 주의");
    expect(initialText).not.toContain(":hl1[원인은");
    expect(initialText).not.toContain(":hl2[");
    expect(initialText).not.toContain("{.warn}");

    const delta = buildLiveVoiceContextDelta(source, "turn_updated");
    expect(delta).toContain("원인은 깨진 pnpm 캐시야. 첫 실행 주의");
    expect(delta).not.toContain(":hl1[원인은");
    expect(delta).not.toContain(":hl2[");

    const toolResult = evaluateLiveVoiceToolCall(
      "call-1",
      "read_thread_status",
      JSON.stringify({ threadId: "t-hl" }),
      source,
    );
    expect(toolResult.kind).toBe("output");
    if (toolResult.kind === "output") {
      expect(toolResult.output).toContain(`Latest excerpt: ${expectedClean}`);
      expect(toolResult.output).not.toContain(":hl1[원인은");
      expect(toolResult.output).not.toContain(":hl1[중간에");
      expect(toolResult.output).not.toContain("{.warn}");
    }
  });
});
