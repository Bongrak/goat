// External store polling Desktop's LocalUiOnly `/api/account/phone-admits` endpoint
// so online Desktop members surface 1-click Approve / Deny cards with 6-digit SAS codes
// when a mobile phone signs into the same GOAT account (T6). Zero useEffect hooks.
//
// Polling policy:
// - While visible: polls every 3 s via `visibleInterval`, plus an immediate refresh on window `focus`.
// - While hidden and NOT signed into a cloud account: holds zero timers and sends zero requests.
// - While hidden and signed into a cloud account: polls gently every 15 s (single non-overlapping
//   chained timeout) so phone pairing requests initiated while Desktop is minimized/backgrounded
//   are already fetched and ready in AccountJoinDock when the user returns.
import { visibleInterval } from "../lib/visibleInterval.ts";
import { resolveHostHttpConfig } from "../fleet/fleetControlClient.ts";
import { getCloudAccountHttpBridge } from "../auth/cloudAccountClient.ts";
import {
  answerPhoneAccountAdmit,
  fetchPhoneAccountAdmits,
  type PhoneAccountAdmitRequest,
} from "../auth/cloudAccountApi.ts";
import { onAccountBoundary } from "../host/hostIdentity.ts";

const EMPTY: ReadonlyArray<PhoneAccountAdmitRequest> = [];
const FOREGROUND_POLL_INTERVAL_MS = 3_000;
const BACKGROUND_POLL_INTERVAL_MS = 15_000;

let requests: ReadonlyArray<PhoneAccountAdmitRequest> = EMPTY;
const listeners = new Set<() => void>();
let stopForegroundPolling: (() => void) | null = null;
let backgroundTimer: ReturnType<typeof setTimeout> | null = null;
let stopLifecycleWatchers: (() => void) | null = null;
let inFlight = false;
let pollGeneration = 0;
let lastAccountId: string | null = null;

function isPageHidden(): boolean {
  return typeof document !== "undefined" && document.visibilityState === "hidden";
}

function currentAccountId(): string | null {
  const data = getCloudAccountHttpBridge().snapshot.data;
  return data?.authenticated === true ? (data.account?.accountId ?? null) : null;
}

function isSignedInToCloudAccount(): boolean {
  return currentAccountId() !== null;
}

function emit(next: ReadonlyArray<PhoneAccountAdmitRequest>): void {
  if (JSON.stringify(next) === JSON.stringify(requests)) return;
  requests = next.length === 0 ? EMPTY : next;
  for (const l of listeners) l();
}

function clearBackgroundTimer(): void {
  if (backgroundTimer !== null) {
    clearTimeout(backgroundTimer);
    backgroundTimer = null;
  }
}

function syncBackgroundTimer(): void {
  if (listeners.size === 0 || !isPageHidden() || !isSignedInToCloudAccount()) {
    clearBackgroundTimer();
    return;
  }
  if (backgroundTimer === null && !inFlight) {
    backgroundTimer = setTimeout(() => {
      backgroundTimer = null;
      void pollOnce();
    }, BACKGROUND_POLL_INTERVAL_MS);
  }
}

async function pollOnce(): Promise<void> {
  if (inFlight || listeners.size === 0) return;
  if (isPageHidden() && !isSignedInToCloudAccount()) {
    clearBackgroundTimer();
    return;
  }
  const config = resolveHostHttpConfig();
  if (!config) {
    // Keep background timer armed while hidden and signed in so polling recovers if the endpoint returns.
    syncBackgroundTimer();
    return;
  }
  const gen = pollGeneration;
  inFlight = true;
  try {
    const next = await fetchPhoneAccountAdmits(config);
    if (gen !== pollGeneration || listeners.size === 0) return;
    emit(next);
  } catch {
    // Ignore transient local host / Pen restarts cleanly.
  } finally {
    if (gen === pollGeneration) {
      inFlight = false;
      syncBackgroundTimer();
    }
  }
}

function handleAccountBoundary(): void {
  const nextAccountId = currentAccountId();
  if (nextAccountId !== lastAccountId) {
    lastAccountId = nextAccountId;
    // Invalidate any in-flight poll from the previous account/session so a late response
    // cannot repopulate stale requests after sign-out or a direct account switch.
    pollGeneration += 1;
    inFlight = false;
    emit(EMPTY);
  }
  syncBackgroundTimer();
}

function startPolling(): void {
  lastAccountId = currentAccountId();
  const poll = () => void pollOnce();
  if (!isPageHidden()) {
    poll();
  } else {
    syncBackgroundTimer();
  }
  stopForegroundPolling = visibleInterval(poll, FOREGROUND_POLL_INTERVAL_MS);

  const onVisibilityChange = () => {
    if (isPageHidden()) {
      syncBackgroundTimer();
    } else {
      // visibleInterval's own visibilitychange handler triggers the immediate catch-up poll.
      clearBackgroundTimer();
    }
  };
  const onFocus = () => {
    clearBackgroundTimer();
    if (!isPageHidden()) poll();
  };
  const stopAccountWatch =
    typeof window !== "undefined" ? onAccountBoundary(handleAccountBoundary) : null;

  if (typeof document !== "undefined") {
    document.addEventListener("visibilitychange", onVisibilityChange);
  }
  if (typeof window !== "undefined") {
    window.addEventListener("focus", onFocus);
  }
  stopLifecycleWatchers = () => {
    if (typeof document !== "undefined") {
      document.removeEventListener("visibilitychange", onVisibilityChange);
    }
    if (typeof window !== "undefined") {
      window.removeEventListener("focus", onFocus);
    }
    stopAccountWatch?.();
  };
}

function stopAllPolling(): void {
  pollGeneration += 1;
  inFlight = false;
  lastAccountId = null;
  stopForegroundPolling?.();
  stopForegroundPolling = null;
  clearBackgroundTimer();
  stopLifecycleWatchers?.();
  stopLifecycleWatchers = null;
}

export const phoneAccountAdmitsStore = {
  subscribe(listener: () => void): () => void {
    listeners.add(listener);
    if (listeners.size === 1 && stopForegroundPolling === null && resolveHostHttpConfig() !== null) {
      startPolling();
    }
    return () => {
      listeners.delete(listener);
      if (listeners.size === 0) {
        stopAllPolling();
      }
    };
  },
  getSnapshot(): ReadonlyArray<PhoneAccountAdmitRequest> {
    return requests;
  },
  async answer(id: string, accept: boolean): Promise<{ readonly ok: true; readonly state: string } | { readonly ok: false; readonly message: string }> {
    const config = resolveHostHttpConfig();
    if (!config) return { ok: false, message: "Local host unavailable." };
    const result = await answerPhoneAccountAdmit(config, id, accept);
    if (result.ok) {
      emit(requests.filter((r) => r.id !== id));
    }
    return result;
  },
};
