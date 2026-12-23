// @vitest-environment jsdom
// Settings > Appearance > Answer highlights tells the host only off or on; the look stays on the device.
import { act } from "react";
import { createRoot } from "react-dom/client";
import { afterEach, beforeEach, expect, it, vi } from "vitest";
import { DEFAULT_CLIENT_SETTINGS } from "@goat2/contracts";
import { toastManager } from "../components/ui/toast";
import type { HostClient } from "../host/client.ts";
import { setup, tick } from "../host/client.test-utils.ts";
import { HostProvider } from "../host/HostProvider.tsx";
import { __resetClientSettingsForTests, __setClientSettingsForTests } from "../hooks/useSettings.ts";
import { V1I18n } from "../i18n.tsx";
import { AppearanceAnswerHighlightsRows } from "./AppearanceAnswerHighlightsRows.tsx";

(globalThis as Record<string, unknown>).IS_REACT_ACT_ENVIRONMENT = true;

let cleanup: (() => void) | null = null;
let settings: Disposable | null = null;

beforeEach(() => localStorage.clear());
afterEach(() => {
  cleanup?.();
  cleanup = null;
  settings?.[Symbol.dispose]();
  settings = null;
  __resetClientSettingsForTests();
  vi.restoreAllMocks();
  localStorage.clear();
});

async function mount(client: HostClient) {
  settings = __setClientSettingsForTests({ ...DEFAULT_CLIENT_SETTINGS });
  const container = document.body.appendChild(document.createElement("div"));
  const root = createRoot(container);
  await act(async () => {
    root.render(
      <V1I18n>
        <HostProvider value={{ client, now: () => new Date(), desktop: false, build: null }}>
          <AppearanceAnswerHighlightsRows />
        </HostProvider>
      </V1I18n>,
    );
  });
  cleanup = () => {
    act(() => root.unmount());
    container.remove();
    client.close();
  };
  await act(async () => tick(30));
  return (level: "off" | "low" | "med" | "high") =>
    act(async () => {
      container.querySelector<HTMLButtonElement>(`button[data-answer-highlight-intensity="${level}"]`)!.click();
      await tick(30);
    });
}

async function hostValue(client: HostClient) {
  const answer = await client.clientSettingsCommand({ type: "client_settings_get" });
  expect(answer.ok).toBe(true);
  return answer.value?.answerHighlightsEnabled;
}

it("tells the host off or on with each picked intensity", async () => {
  const { client } = setup();
  const pick = await mount(client);
  expect(await hostValue(client)).toBeUndefined();
  for (const level of ["low", "med", "high"] as const) {
    await pick(level);
    expect(await hostValue(client)).toBe(true);
  }
  await pick("off");
  expect(await hostValue(client)).toBe(false);
});

it("says so when the host did not save the pick, but not on a phone, which changes only its own look", async () => {
  const { client } = setup();
  const pick = await mount(client);
  const refuse = (reason: string, message: string) =>
    vi.spyOn(client, "clientSettingsCommand").mockResolvedValue({
      type: "command_result",
      reqId: "r",
      ok: false,
      error: { reason, message },
    } as never);
  const toast = vi.spyOn(toastManager, "add").mockReturnValue("t");
  refuse("not_authorized", "this command is not allowed on a phone connection");
  await pick("med");
  expect(toast).not.toHaveBeenCalled();
  refuse("internal", "disk full");
  await pick("off");
  expect(toast).toHaveBeenCalledWith({ type: "error", title: "Setting not saved", description: "disk full" });
});
