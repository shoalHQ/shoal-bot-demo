import Cartesia from "@cartesia/cartesia-js";
import { loadEnvFileIfNeeded } from "./shoal";

export const CARTESIA_API_VERSION = "2026-08-14";
export const CARTESIA_DEFAULT_TTS_MODEL = "sonic-3";
export const CARTESIA_DEFAULT_STT_MODEL = "ink-whisper";
export const CARTESIA_DEFAULT_STT_TURNS_MODEL = "ink-preview";
export const CARTESIA_DEFAULT_VOICE_ID = "47c38ca4-5f35-497b-b1a3-415245fb35e1"; // Daniel
export const CARTESIA_TTS_SAMPLE_RATE = 24000;
export const CARTESIA_STT_SAMPLE_RATE = 16000;

export const CARTESIA_VOICE_AGENT_NAME = "Shoal Voice Companion";
export const CARTESIA_VOICE_AGENT_MODEL = "gpt-5.4-mini";
export const CARTESIA_VOICE_SESSION_SAMPLE_RATE = 24000;
export const CARTESIA_VOICE_SESSION_INPUT_FORMAT = "pcm_24000" as const;

export interface CartesiaVoiceStatus {
  enabled: boolean;
  version: string;
  ttsModel: string;
  sttModel: string;
  sttTurnsModel: string;
  defaultVoiceId: string;
  ttsSampleRate: number;
  sttSampleRate: number;
}

export interface CartesiaVoiceTokenResponse {
  token: string;
  expiresIn: number;
  version: string;
  ttsModel: string;
  sttModel: string;
  sttTurnsModel: string;
  defaultVoiceId: string;
  ttsSampleRate: number;
  sttSampleRate: number;
}

export interface CartesiaVoiceWorkspaceContext {
  botName: string;
  botTagline?: string;
  botPersona?: string;
  runState?: string | null;
  browserStatus?: {
    running: boolean;
    tabs: number;
    controller: string;
  } | null;
  recentMessages: Array<{
    role: string;
    text: string;
    type?: string;
  }>;
}

export interface CartesiaVoiceSessionResponse {
  url: string;
  token: string;
  callId: string;
  agentId: string;
  expiresAt: string;
  version: string;
  sampleRate: number;
  inputFormat: typeof CARTESIA_VOICE_SESSION_INPUT_FORMAT;
}

export interface CartesiaVoiceInfo {
  id: string;
  name: string;
  language: string;
  gender: string | null;
  description: string;
}

export interface CartesiaVoiceServiceInterface {
  getStatus(): CartesiaVoiceStatus;
  createToken(options?: { voiceId?: string; expiresIn?: number }): Promise<CartesiaVoiceTokenResponse>;
  createVoiceSession(options?: {
    voiceId?: string;
    context?: CartesiaVoiceWorkspaceContext;
  }): Promise<CartesiaVoiceSessionResponse>;
  listVoices(limit?: number): Promise<CartesiaVoiceInfo[]>;
}

export class CartesiaVoiceUnavailableError extends Error {
  constructor(message = "CARTESIA_API_KEY is not configured on the backend.") {
    super(message);
  }
}

export function buildVoiceCompanionInstructions(context?: CartesiaVoiceWorkspaceContext): string {
  const botName = context?.botName?.trim() || "Shoal Bot";
  const base = [
    `You are the live conversational voice companion for ${botName}, a personal AI assistant with its own cloud computer (browser, files, terminal, email).`,
    "",
    "How to speak:",
    "- Talk naturally like a sharp human teammate on a quick voice call.",
    "- Keep replies short: usually 1 to 2 crisp spoken sentences unless the user explicitly asks for more detail.",
    "- Never read chat messages, file paths, tables, bullet lists, code snippets, URLs, or long lists of names verbatim. Always give the high-level gist and outcome.",
    "- Don't narrate every small noun, tool call, or technical detail. Focus only on what actually matters.",
    "",
    "How to understand the user:",
    "- Always interpret what the user says in the context of the current conversation and workspace state below.",
    "- Resolve pronouns naturally ('go ahead', 'that one', 'skip it', 'try again') and interpret minor speech-to-text slips charitably.",
    "",
    "How to coordinate with the workspace:",
    "- For status questions, summaries, or clarifications you can answer from context, respond directly using the context or call get_workspace_status — do NOT bother the bot.",
    `- Only call instruct_shoal_bot when the user actually wants ${botName} to perform work, browse, message someone, run a script, or adjust an active task. Rewrite the user's intent into one clear, self-contained instruction incorporating context.`,
    "- When instruct_shoal_bot returns with a result or needs_input, share a natural 1 to 2 sentence spoken gist right away.",
    "- Only call stop_shoal_bot if the user explicitly asks to stop or cancel what the bot is doing.",
    "- Call respond_to_bot_prompt when there is a pending question or approval and the user answers or approves/denies it.",
    "- If the user asks you to hang up or clearly says goodbye, end the call politely.",
  ].join("\n");

  if (!context) {
    return base;
  }

  const lines: string[] = [
    "",
    "Current workspace snapshot:",
    `- Bot: ${botName}${context.botTagline ? ` — ${context.botTagline}` : ""}`,
  ];
  if (context.botPersona?.trim()) {
    lines.push(`- Role: ${context.botPersona.trim().slice(0, 280)}`);
  }
  lines.push(`- Run state: ${context.runState || "idle"}`);
  if (context.browserStatus) {
    lines.push(
      context.browserStatus.running
        ? `- Browser: running (${context.browserStatus.tabs} tab${context.browserStatus.tabs === 1 ? "" : "s"}, controller: ${context.browserStatus.controller})`
        : "- Browser: closed"
    );
  }

  const recent = context.recentMessages.slice(-10);
  if (recent.length > 0) {
    lines.push("", "Recent chat transcript (for context only — NEVER read aloud verbatim):");
    const maxTranscriptChars = 2400;
    let used = 0;
    const formatted: string[] = [];
    for (let i = recent.length - 1; i >= 0; i--) {
      const msg = recent[i];
      const text = msg.text.replace(/\s+/g, " ").trim().slice(0, 420);
      if (!text) continue;
      const roleLabel = msg.role === "person" || msg.role === "user" ? "User" : msg.role === "agent" || msg.role === "assistant" ? botName : "System";
      const entry = `${roleLabel}: ${text}`;
      if (used + entry.length > maxTranscriptChars) break;
      formatted.unshift(entry);
      used += entry.length;
    }
    lines.push(...formatted);
  }

  return `${base}\n${lines.join("\n")}`;
}

export class CartesiaVoiceService implements CartesiaVoiceServiceInterface {
  private readonly client: Cartesia | null;
  private readonly defaultVoiceId: string;
  private readonly ttsModel: string;
  private readonly sttModel: string;
  private readonly sttTurnsModel: string;
  private companionAgentPromise: Promise<string> | null = null;

  constructor(options?: {
    apiKey?: string;
    defaultVoiceId?: string;
    ttsModel?: string;
    sttModel?: string;
    sttTurnsModel?: string;
  }) {
    loadEnvFileIfNeeded();
    const apiKey = (options?.apiKey ?? process.env.CARTESIA_API_KEY ?? "").trim();
    this.defaultVoiceId = (
      options?.defaultVoiceId ??
      process.env.CARTESIA_VOICE_ID ??
      CARTESIA_DEFAULT_VOICE_ID
    ).trim();
    this.ttsModel = (options?.ttsModel ?? process.env.CARTESIA_TTS_MODEL ?? CARTESIA_DEFAULT_TTS_MODEL).trim();
    this.sttModel = (options?.sttModel ?? process.env.CARTESIA_STT_MODEL ?? CARTESIA_DEFAULT_STT_MODEL).trim();
    this.sttTurnsModel = (
      options?.sttTurnsModel ??
      process.env.CARTESIA_STT_TURNS_MODEL ??
      CARTESIA_DEFAULT_STT_TURNS_MODEL
    ).trim();
    this.client = apiKey
      ? new Cartesia({
          apiKey,
          defaultHeaders: {
            "Cartesia-Version": CARTESIA_API_VERSION,
          },
        })
      : null;
  }

  getStatus(): CartesiaVoiceStatus {
    return {
      enabled: this.client !== null,
      version: CARTESIA_API_VERSION,
      ttsModel: this.ttsModel,
      sttModel: this.sttModel,
      sttTurnsModel: this.sttTurnsModel,
      defaultVoiceId: this.defaultVoiceId,
      ttsSampleRate: CARTESIA_TTS_SAMPLE_RATE,
      sttSampleRate: CARTESIA_STT_SAMPLE_RATE,
    };
  }

  async createToken(options?: { voiceId?: string; expiresIn?: number }): Promise<CartesiaVoiceTokenResponse> {
    if (!this.client) {
      throw new CartesiaVoiceUnavailableError();
    }
    const expiresIn = Math.min(3600, Math.max(60, Math.round(options?.expiresIn ?? 300)));
    const result = await this.client.accessToken.create({
      grants: {
        tts: true,
        stt: true,
      },
      expires_in: expiresIn,
    });
    const voiceId = options?.voiceId?.trim() || this.defaultVoiceId;
    return {
      token: result.token,
      expiresIn,
      version: CARTESIA_API_VERSION,
      ttsModel: this.ttsModel,
      sttModel: this.sttModel,
      sttTurnsModel: this.sttTurnsModel,
      defaultVoiceId: voiceId,
      ttsSampleRate: CARTESIA_TTS_SAMPLE_RATE,
      sttSampleRate: CARTESIA_STT_SAMPLE_RATE,
    };
  }

  private async ensureCompanionAgent(): Promise<string> {
    if (!this.client) {
      throw new CartesiaVoiceUnavailableError();
    }
    if (!this.companionAgentPromise) {
      this.companionAgentPromise = this.provisionCompanionAgent().catch((err) => {
        this.companionAgentPromise = null;
        throw err;
      });
    }
    return this.companionAgentPromise;
  }

  private async provisionCompanionAgent(): Promise<string> {
    const client = this.client!;
    const existingToolsPage = await client.agents.tools.list();
    const existingByName = new Map<string, string>();
    for (const tool of existingToolsPage.data) {
      existingByName.set(tool.name, tool.id);
    }

    const ensureTool = async (
      name: string,
      spec: Parameters<typeof client.agents.tools.create>[0]
    ): Promise<string> => {
      const existingId = existingByName.get(name);
      if (existingId) return existingId;
      const created = await client.agents.tools.create(spec);
      existingByName.set(name, created.id);
      return created.id;
    };

    const getStatusToolId = await ensureTool("get_workspace_status", {
      type: "client",
      name: "get_workspace_status",
      description:
        "Read a live snapshot of Shoal Bot's current chat messages, run state, pending questions or approvals, and browser status.",
      execution_mode: "immediate",
      expects_response: true,
      pre_tool_speech: "off",
      response_timeout_secs: 15,
      parameters: {
        type: "object",
        properties: {},
      },
    });

    const instructToolId = await ensureTool("instruct_shoal_bot", {
      type: "client",
      name: "instruct_shoal_bot",
      description:
        "Send a clear, self-contained task instruction to Shoal Bot (the cloud computer agent) or steer its active task. Use only when the user wants actual work performed, browsing, messaging, or code execution. Returns the summarized outcome once finished.",
      execution_mode: "async",
      expects_response: true,
      pre_tool_speech: "force",
      response_timeout_secs: 60,
      parameters: {
        type: "object",
        properties: {
          instruction: {
            type: "string",
            description: "Clear, self-contained instruction for the bot incorporating current conversation context.",
          },
        },
        required: ["instruction"],
      },
    });

    const stopToolId = await ensureTool("stop_shoal_bot", {
      type: "client",
      name: "stop_shoal_bot",
      description: "Cancel Shoal Bot's currently running task. Use only when the user explicitly asks to stop or cancel.",
      execution_mode: "immediate",
      expects_response: true,
      pre_tool_speech: "off",
      response_timeout_secs: 10,
      parameters: {
        type: "object",
        properties: {},
      },
    });

    const respondToolId = await ensureTool("respond_to_bot_prompt", {
      type: "client",
      name: "respond_to_bot_prompt",
      description: "Answer a pending question from Shoal Bot or approve/deny a pending approval request.",
      execution_mode: "immediate",
      expects_response: true,
      pre_tool_speech: "off",
      response_timeout_secs: 15,
      parameters: {
        type: "object",
        properties: {
          answer: {
            type: "string",
            description: "Answer to a pending bot question.",
          },
          decision: {
            type: "string",
            enum: ["approve", "deny"],
            description: "Approve or deny a pending bot approval.",
          },
        },
      },
    });

    const desiredToolIds = [getStatusToolId, instructToolId, stopToolId, respondToolId];
    const desiredTools = desiredToolIds.map((id) => ({ id }));

    const config = {
      audio: {
        input: {
          asr_model: "auto" as const,
          noise_suppression: "auto" as const,
          keyterms: ["Shoal", "Shoal Bot", "Kloudlite", "LinkedIn", "browser"],
        },
        output: {
          voice_id: this.defaultVoiceId,
        },
      },
      language: {
        primary: "en",
      },
      model: {
        id: CARTESIA_VOICE_AGENT_MODEL,
        fallback_strategy: { type: "auto" as const },
        temperature: 0.4,
        max_output_tokens: 220,
      },
      instructions: buildVoiceCompanionInstructions(),
      initial_message: null,
      prompt_optimization: true,
      speculative_generation: true,
      tools: desiredTools,
      system_tools: {
        end_call: {
          description: "End the voice call when the user clearly says goodbye or asks to hang up.",
          pre_tool_speech: "auto" as const,
        },
        skip_turn: {
          description: "Pause quietly when the user says give me a second or asks for time to think.",
          pre_tool_speech: "off" as const,
          wait_timeout_secs: 20,
        },
      },
      turn: {
        inactivity_check_in_secs: null,
        inactivity_end_call_secs: 240,
      },
    };

    for await (const summary of client.agents.list()) {
      if (summary.name === CARTESIA_VOICE_AGENT_NAME) {
        const full = await client.agents.retrieve(summary.id);
        const existingToolSet = new Set(full.config.tools.map((t) => t.id));
        const needsUpdate =
          existingToolSet.size !== desiredToolIds.length ||
          desiredToolIds.some((id) => !existingToolSet.has(id));
        if (needsUpdate) {
          await client.agents.update(summary.id, { config });
        }
        return summary.id;
      }
    }

    const created = await client.agents.create({
      name: CARTESIA_VOICE_AGENT_NAME,
      description: "Conversational voice companion for Shoal Bot",
      config,
    });
    return created.id;
  }

  async createVoiceSession(options?: {
    voiceId?: string;
    context?: CartesiaVoiceWorkspaceContext;
  }): Promise<CartesiaVoiceSessionResponse> {
    if (!this.client) {
      throw new CartesiaVoiceUnavailableError();
    }
    const agentId = await this.ensureCompanionAgent();
    const voiceId = options?.voiceId?.trim() || this.defaultVoiceId;
    const callParams = {
      config_overrides: {
        instructions: buildVoiceCompanionInstructions(options?.context),
        initial_message: null,
        audio: {
          output: {
            voice_id: voiceId,
          },
        },
        language: {
          primary: "en" as const,
        },
      },
    };

    let session;
    for (let attempt = 0; attempt < 3; attempt++) {
      try {
        session = await this.client.agents.sessions.createWebsocket(agentId, callParams);
        break;
      } catch (err: unknown) {
        const status = (err as { status?: number })?.status;
        if (status === 404 && attempt < 2) {
          await new Promise((r) => setTimeout(r, 700 * (attempt + 1)));
          continue;
        }
        throw err;
      }
    }
    if (!session) {
      throw new Error("Failed to create Cartesia voice session.");
    }
    return {
      url: session.url,
      token: session.token,
      callId: session.call_id,
      agentId,
      expiresAt: session.expires_at,
      version: CARTESIA_API_VERSION,
      sampleRate: CARTESIA_VOICE_SESSION_SAMPLE_RATE,
      inputFormat: CARTESIA_VOICE_SESSION_INPUT_FORMAT,
    };
  }

  async listVoices(limit = 30): Promise<CartesiaVoiceInfo[]> {
    if (!this.client) {
      throw new CartesiaVoiceUnavailableError();
    }
    const maxItems = Math.min(100, Math.max(1, limit));
    const voices: CartesiaVoiceInfo[] = [];
    for await (const v of this.client.voices.list({ limit: maxItems })) {
      voices.push({
        id: v.id,
        name: v.name,
        language: v.language,
        gender: typeof v.gender === "string" ? v.gender : null,
        description: v.description ?? "",
      });
      if (voices.length >= maxItems) break;
    }
    return voices;
  }
}
