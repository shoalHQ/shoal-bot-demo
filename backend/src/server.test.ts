import { describe, expect, test } from "bun:test";
import {
  buildVoiceCompanionInstructions,
  CARTESIA_API_VERSION,
  CARTESIA_DEFAULT_STT_MODEL,
  CARTESIA_DEFAULT_STT_TURNS_MODEL,
  CARTESIA_DEFAULT_TTS_MODEL,
  CARTESIA_DEFAULT_VOICE_ID,
  CARTESIA_STT_SAMPLE_RATE,
  CARTESIA_TTS_SAMPLE_RATE,
  CARTESIA_VOICE_SESSION_INPUT_FORMAT,
  CARTESIA_VOICE_SESSION_SAMPLE_RATE,
  CartesiaVoiceUnavailableError,
  type CartesiaVoiceServiceInterface,
  type CartesiaVoiceWorkspaceContext,
} from "./cartesia";
import { createApp } from "./server";
import type { ShoalClientInterface, ShoalComputer, ShoalRun } from "./shoal";

function makeMockVoiceService(
  enabled = true,
  onSession?: (opts?: { voiceId?: string; context?: CartesiaVoiceWorkspaceContext }) => void
): CartesiaVoiceServiceInterface {
  const status = {
    enabled,
    version: CARTESIA_API_VERSION,
    ttsModel: CARTESIA_DEFAULT_TTS_MODEL,
    sttModel: CARTESIA_DEFAULT_STT_MODEL,
    sttTurnsModel: CARTESIA_DEFAULT_STT_TURNS_MODEL,
    defaultVoiceId: CARTESIA_DEFAULT_VOICE_ID,
    ttsSampleRate: CARTESIA_TTS_SAMPLE_RATE,
    sttSampleRate: CARTESIA_STT_SAMPLE_RATE,
  };
  return {
    getStatus: () => status,
    createToken: async (opts) => {
      if (!enabled) throw new CartesiaVoiceUnavailableError();
      return {
        token: "cart_mock_tok",
        expiresIn: opts?.expiresIn ?? 300,
        version: CARTESIA_API_VERSION,
        ttsModel: CARTESIA_DEFAULT_TTS_MODEL,
        sttModel: CARTESIA_DEFAULT_STT_MODEL,
        sttTurnsModel: CARTESIA_DEFAULT_STT_TURNS_MODEL,
        defaultVoiceId: opts?.voiceId ?? CARTESIA_DEFAULT_VOICE_ID,
        ttsSampleRate: CARTESIA_TTS_SAMPLE_RATE,
        sttSampleRate: CARTESIA_STT_SAMPLE_RATE,
      };
    },
    createVoiceSession: async (opts) => {
      if (!enabled) throw new CartesiaVoiceUnavailableError();
      onSession?.(opts);
      return {
        url: "wss://api.cartesia.ai/v1/agents/websocket/agt_mock_123",
        token: "sess_mock_tok",
        callId: "call_mock_456",
        agentId: "agt_mock_123",
        expiresAt: "2026-12-26T00:05:00.000Z",
        version: CARTESIA_API_VERSION,
        sampleRate: CARTESIA_VOICE_SESSION_SAMPLE_RATE,
        inputFormat: CARTESIA_VOICE_SESSION_INPUT_FORMAT,
      };
    },
    listVoices: async () => {
      if (!enabled) throw new CartesiaVoiceUnavailableError();
      return [
        {
          id: CARTESIA_DEFAULT_VOICE_ID,
          name: "Daniel",
          language: "en",
          gender: "masculine",
          description: "Clear digital assistant voice",
        },
      ];
    },
  };
}

function makeMockClient(): ShoalClientInterface {
  const computers: ShoalComputer[] = [
    {
      id: "cmp_1",
      agent_id: "shoal-bot",
      status: "idle",
      internet: true,
      labels: ["shoal-app"],
      mail_address: "shoal-bot.kloudlite@agent.useshoal.com",
      metadata: {
        displayName: "Shoal Bot",
        tagline: "General assistant",
        mascot: "whiteOrb",
        style: "concise",
        starred: true,
      },
      storage_bytes: 1024,
      created_at: "2026-12-25T00:00:00.000Z",
    },
  ];
  const runs: ShoalRun[] = [];

  return {
    listComputers: async () => computers,
    getComputer: async (id) => {
      const found = computers.find((c) => c.agent_id === id);
      if (!found) throw new Error("Not found");
      return found;
    },
    createComputer: async (body) => {
      const created: ShoalComputer = {
        id: "cmp_new",
        agent_id: body.agent_id,
        status: "idle",
        internet: body.internet ?? true,
        labels: body.labels ?? [],
        metadata: body.metadata ?? {},
        created_at: "2026-12-25T00:00:00.000Z",
      };
      computers.push(created);
      return created;
    },
    updateComputer: async (id, body) => {
      const found = computers.find((c) => c.agent_id === id)!;
      found.metadata = body.metadata ?? found.metadata;
      return found;
    },
    deleteComputer: async (id) => {
      const idx = computers.findIndex((c) => c.agent_id === id);
      if (idx >= 0) computers.splice(idx, 1);
    },
    getAgent: async () => ({
      enabled: true,
      settings: { provider: "anthropic", model: "claude-haiku-4-5", instructions: "Be helpful." },
    }),
    configureAgent: async (_, body) => ({ enabled: true, settings: body }),
    patchAgent: async (_, body) => ({
      enabled: true,
      settings: {
        provider: body.provider ?? "anthropic",
        model: body.model ?? "claude-haiku-4-5",
        instructions: body.instructions ?? "Be helpful.",
      },
    }),
    listRuns: async () => runs,
    startRun: async (_, body) => {
      const run: ShoalRun = {
        id: "run_1",
        state: "queued",
        answer: null,
        continued_from: body.continue_from ?? null,
      };
      runs.unshift(run);
      return run;
    },
    getRun: async (_, id) => runs.find((r) => r.id === id)!,
    getConversation: async () => ({
      runs,
      messages: [
        { id: "run_1:1", run: "run_1", seq: 1, from: "person", type: "message", text: "Hello" },
      ],
      more: false,
    }),
    sendRunMessage: async () => ({ ok: true }),
    cancelRun: async () => ({ ok: true }),
    answerQuestion: async (_, runId) => runs.find((r) => r.id === runId)!,
    decideApproval: async () => ({ ok: true }),
    createSession: async (agentId) => ({
      token: "cs_test",
      expires_at: "2026-12-26T00:00:00.000Z",
      agent_id: agentId,
      mcp_url: `https://dev.useshoal.com/api/v1/computers/${agentId}/mcp`,
    }),
    streamRunEvents: async () => {
      const sse = [
        "event: delta",
        'data: {"thread":"main","text":"Hi "}',
        "",
        "event: event",
        "id: 2",
        'data: {"seq":2,"kind":"assistant","text":"Hi there"}',
        "",
        "event: end",
        'data: {"next":2,"missed":false}',
        "",
        "",
      ].join("\n");
      return new Response(sse, {
        status: 200,
        headers: { "Content-Type": "text/event-stream; charset=utf-8" },
      });
    },
    createStreamLink: async () => ({
      url: "wss://dev.useshoal.com/api/v1/stream/connect?ticket=abc",
      expires_at: "2026-12-25T00:01:00.000Z",
    }),
    uploadFile: async () => ({ ok: true }),
    downloadFile: async (_, filePath) => ({
      data: new TextEncoder().encode(`%PDF-1.7 mock ${filePath}`).buffer as ArrayBuffer,
      contentType: filePath.endsWith(".pdf") ? "application/pdf" : "application/octet-stream",
    }),
    getBrowserStatus: async () => ({
      state: "running",
      tabs: 2,
      controller: "agent",
      idle_stop_minutes: 5,
    }),
    startBrowser: async () => ({ state: "running" }),
    stopBrowser: async () => ({ state: "stopped" }),
    createBrowserLiveView: async (_, mode = "view", opts) => ({
      url: `https://dev.useshoal.com/live/${mode}`,
      socket_url: `wss://dev.useshoal.com/live/${mode}/view`,
      token: "tok_mock_live_view",
      mode,
      expires_at: "2026-12-25T15:00:00Z",
      viewport: opts?.viewport ?? null,
      restarted: false,
      ...(opts ? { forwarded: opts } : {}),
    }),
    runBrowserAction: async (_, action, fields) => ({ ok: true, action, ...(fields ?? {}) }),
  };
}

describe("shoal-bot backend", () => {
  test("GET /health returns ok", async () => {
    const app = createApp(makeMockClient());
    const res = await app(new Request("http://localhost:8080/health"));
    expect(res.status).toBe(200);
    const body = (await res.json()) as { status: string; service: string };
    expect(body.status).toBe("ok");
    expect(body.service).toBe("shoal-bot-backend");
  });

  test("GET /bots lists normalized bots", async () => {
    const app = createApp(makeMockClient());
    const res = await app(new Request("http://localhost:8080/bots"));
    expect(res.status).toBe(200);
    const body = (await res.json()) as { bots: Array<{ agentId: string; name: string; isStarred: boolean }> };
    expect(body.bots.length).toBe(1);
    expect(body.bots[0].agentId).toBe("shoal-bot");
    expect(body.bots[0].name).toBe("Shoal Bot");
    expect(body.bots[0].isStarred).toBe(true);
  });

  test("POST /bots creates computer and enables agent", async () => {
    const app = createApp(makeMockClient());
    const res = await app(
      new Request("http://localhost:8080/bots", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ name: "Researcher", tagline: "Reads papers", mascot: "blueBean" }),
      })
    );
    expect(res.status).toBe(201);
    const body = (await res.json()) as { bot: { name: string; agentEnabled: boolean; mascot: string } };
    expect(body.bot.name).toBe("Researcher");
    expect(body.bot.agentEnabled).toBe(true);
    expect(body.bot.mascot).toBe("blueBean");
  });

  test("POST /bots/:id/messages starts run and GET returns conversation", async () => {
    const app = createApp(makeMockClient());
    const postRes = await app(
      new Request("http://localhost:8080/bots/shoal-bot/messages", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ input: "Hello" }),
      })
    );
    expect(postRes.status).toBe(201);
    const postBody = (await postRes.json()) as { run: { id: string; state: string } };
    expect(postBody.run.id).toBe("run_1");

    const getRes = await app(new Request("http://localhost:8080/bots/shoal-bot/messages"));
    expect(getRes.status).toBe(200);
    const getBody = (await getRes.json()) as { messages: Array<{ text: string }> };
    expect(getBody.messages[0].text).toBe("Hello");
  });

  test("POST /bots/:id/messages validates input", async () => {
    const app = createApp(makeMockClient());
    const res = await app(
      new Request("http://localhost:8080/bots/shoal-bot/messages", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ input: "   " }),
      })
    );
    expect(res.status).toBe(400);
  });

  test("GET /bots/:id/runs/:runId/events proxies SSE stream", async () => {
    const app = createApp(makeMockClient());
    const res = await app(
      new Request("http://localhost:8080/bots/shoal-bot/runs/run_1/events?after=0")
    );
    expect(res.status).toBe(200);
    expect(res.headers.get("Content-Type")).toContain("text/event-stream");
    const body = await res.text();
    expect(body).toContain("event: delta");
    expect(body).toContain('{"thread":"main","text":"Hi "}');
    expect(body).toContain("event: event");
    expect(body).toContain("event: end");
  });

  test("GET /bots/:id/files downloads PDF with proper Content-Type and rejects traversal", async () => {
    const app = createApp(makeMockClient());
    const okRes = await app(
      new Request("http://localhost:8787/bots/shoal-bot/files?path=hackernews/report.pdf")
    );
    expect(okRes.status).toBe(200);
    expect(okRes.headers.get("Content-Type")).toBe("application/pdf");
    expect(okRes.headers.get("Content-Disposition")).toContain('filename="report.pdf"');
    expect(await okRes.text()).toContain("%PDF-1.7 mock hackernews/report.pdf");

    const badRes = await app(
      new Request("http://localhost:8787/bots/shoal-bot/files?path=../../etc/passwd")
    );
    expect(badRes.status).toBe(400);
  });

  test("browser status, lifecycle, live_view, and actions routes work with validation", async () => {
    const app = createApp(makeMockClient());

    const statusRes = await app(new Request("http://localhost:8787/bots/shoal-bot/browser"));
    expect(statusRes.status).toBe(200);
    const status = (await statusRes.json()) as { state: string; tabs: number; controller: string };
    expect(status.state).toBe("running");
    expect(status.tabs).toBe(2);
    expect(status.controller).toBe("agent");

    const startRes = await app(
      new Request("http://localhost:8787/bots/shoal-bot/browser/start", { method: "POST" })
    );
    expect(startRes.status).toBe(200);
    expect(((await startRes.json()) as { state: string }).state).toBe("running");

    const stopRes = await app(
      new Request("http://localhost:8787/bots/shoal-bot/browser/stop", { method: "POST" })
    );
    expect(stopRes.status).toBe(200);
    expect(((await stopRes.json()) as { state: string }).state).toBe("stopped");

    const lvRes = await app(
      new Request("http://localhost:8787/bots/shoal-bot/browser/live_view", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ mode: "control" }),
      })
    );
    expect(lvRes.status).toBe(200);
    const lv = (await lvRes.json()) as { url: string; mode: string };
    expect(lv.mode).toBe("control");
    expect(lv.url).toContain("control");

    const badLvRes = await app(
      new Request("http://localhost:8787/bots/shoal-bot/browser/live_view", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ mode: "invalid" }),
      })
    );
    expect(badLvRes.status).toBe(400);

    const actionRes = await app(
      new Request("http://localhost:8787/bots/shoal-bot/browser/actions", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ action: "navigate", url: "https://example.com" }),
      })
    );
    expect(actionRes.status).toBe(200);
    const actionBody = (await actionRes.json()) as { ok: boolean; action: string; url: string };
    expect(actionBody.ok).toBe(true);
    expect(actionBody.action).toBe("navigate");
    expect(actionBody.url).toBe("https://example.com");

    const badActionRes = await app(
      new Request("http://localhost:8787/bots/shoal-bot/browser/actions", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ action: "" }),
      })
    );
    expect(badActionRes.status).toBe(400);
  });

  test("POST /bots/:id/browser/live_view forwards mobile viewport, touch, scale, and embed options", async () => {
    const app = createApp(makeMockClient());
    const res = await app(
      new Request("http://localhost:8787/bots/shoal-bot/browser/live_view", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          mode: "control",
          viewport: { width: 390, height: 700, mobile: true, touch: true, scale: 2 },
          embed: true,
        }),
      })
    );
    expect(res.status).toBe(200);
    const body = (await res.json()) as {
      mode: string;
      socket_url?: string;
      token?: string;
      restarted?: boolean;
      forwarded?: {
        viewport?: { width: number; height: number; mobile: boolean; touch?: boolean; scale?: number };
        embed?: boolean;
      };
    };
    expect(body.mode).toBe("control");
    expect(body.socket_url).toBe("wss://dev.useshoal.com/live/control/view");
    expect(body.token).toBe("tok_mock_live_view");
    expect(body.restarted).toBe(false);
    expect(body.forwarded?.viewport).toEqual({
      width: 390,
      height: 700,
      mobile: true,
      touch: true,
      scale: 2,
    });
    expect(body.forwarded?.embed).toBe(true);
  });

  test("POST /bots/:id/browser/live_view defaults touch to true for mobile and clamps scale", async () => {
    const app = createApp(makeMockClient());
    const res = await app(
      new Request("http://localhost:8787/bots/shoal-bot/browser/live_view", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          mode: "view",
          viewport: { width: 390, height: 844, mobile: true, scale: 6 },
        }),
      })
    );
    expect(res.status).toBe(200);
    const body = (await res.json()) as {
      forwarded?: {
        viewport?: { width: number; height: number; mobile: boolean; touch?: boolean; scale?: number };
      };
    };
    expect(body.forwarded?.viewport).toEqual({
      width: 390,
      height: 844,
      mobile: true,
      touch: true,
      scale: 4,
    });
  });

  test("voice status, token, and voices routes work when enabled and return 503 when disabled", async () => {
    const enabledApp = createApp(makeMockClient(), makeMockVoiceService(true));

    const statusRes = await enabledApp(new Request("http://localhost:8787/voice/status"));
    expect(statusRes.status).toBe(200);
    const status = (await statusRes.json()) as {
      enabled: boolean;
      ttsModel: string;
      sttModel: string;
      sttTurnsModel: string;
    };
    expect(status.enabled).toBe(true);
    expect(status.ttsModel).toBe("sonic-3");
    expect(status.sttModel).toBe("ink-whisper");
    expect(status.sttTurnsModel).toBe("ink-preview");

    const tokenRes = await enabledApp(
      new Request("http://localhost:8787/voice/token", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ voiceId: "custom-voice-1", expiresIn: 180 }),
      })
    );
    expect(tokenRes.status).toBe(200);
    const tokenBody = (await tokenRes.json()) as {
      token: string;
      defaultVoiceId: string;
      expiresIn: number;
      sttTurnsModel: string;
    };
    expect(tokenBody.token).toBe("cart_mock_tok");
    expect(tokenBody.defaultVoiceId).toBe("custom-voice-1");
    expect(tokenBody.expiresIn).toBe(180);
    expect(tokenBody.sttTurnsModel).toBe("ink-preview");

    const voicesRes = await enabledApp(new Request("http://localhost:8787/voice/voices"));
    expect(voicesRes.status).toBe(200);
    const voicesBody = (await voicesRes.json()) as { voices: Array<{ id: string; name: string }> };
    expect(voicesBody.voices.length).toBe(1);
    expect(voicesBody.voices[0].name).toBe("Daniel");

    const disabledApp = createApp(makeMockClient(), makeMockVoiceService(false));
    const disabledStatus = await disabledApp(new Request("http://localhost:8787/voice/status"));
    expect(((await disabledStatus.json()) as { enabled: boolean }).enabled).toBe(false);

    const disabledToken = await disabledApp(
      new Request("http://localhost:8787/voice/token", { method: "POST" })
    );
    expect(disabledToken.status).toBe(503);

    const disabledSession = await disabledApp(
      new Request("http://localhost:8787/voice/session", { method: "POST" })
    );
    expect(disabledSession.status).toBe(503);
  });

  test("POST /voice/session injects live workspace context and builds gist-oriented instructions", async () => {
    let capturedContext: CartesiaVoiceWorkspaceContext | undefined;
    const app = createApp(
      makeMockClient(),
      makeMockVoiceService(true, (opts) => {
        capturedContext = opts?.context;
      })
    );

    const res = await app(
      new Request("http://localhost:8787/voice/session", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ agentId: "shoal-bot", voiceId: "voice-1" }),
      })
    );
    expect(res.status).toBe(200);
    const body = (await res.json()) as {
      url: string;
      callId: string;
      agentId: string;
      sampleRate: number;
      inputFormat: string;
    };
    expect(body.url).toContain("wss://api.cartesia.ai/v1/agents/websocket/");
    expect(body.callId).toBe("call_mock_456");
    expect(body.sampleRate).toBe(24000);
    expect(body.inputFormat).toBe("pcm_24000");
    expect(capturedContext?.botName).toBe("Shoal Bot");

    const prompt = buildVoiceCompanionInstructions({
      botName: "Shoal Bot",
      botTagline: "General assistant",
      runState: "running",
      browserStatus: { running: true, tabs: 2, controller: "agent" },
      recentMessages: [
        { role: "person", text: "Grab my LinkedIn contacts." },
        { role: "agent", text: "Captured 149 contacts in /data/linkedin.db so far." },
      ],
    });
    expect(prompt).toContain("NEVER read aloud verbatim");
    expect(prompt).toContain("instruct_shoal_bot");
    expect(prompt).toContain("Browser: running (2 tabs, controller: agent)");
    expect(prompt).toContain("Captured 149 contacts");
  });
});
