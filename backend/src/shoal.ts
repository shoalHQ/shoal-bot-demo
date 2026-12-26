import { existsSync, readFileSync } from "node:fs";
import { resolve } from "node:path";

export interface ShoalComputer {
  id: string;
  agent_id: string;
  status: string;
  last_active_at?: string | null;
  blueprint?: string;
  labels?: string[];
  internet?: boolean;
  mail_address?: string | null;
  storage_bytes?: number;
  metadata?: Record<string, unknown>;
  created_at?: string;
  last_run_at?: string | null;
  addresses?: {
    publish_url?: string | null;
    endpoint_url?: string | null;
    mail?: string | null;
  } | null;
}

export interface ShoalAgentSettings {
  provider: string;
  model: string;
  instructions?: string;
  effort?: string;
  wake_on?: string[];
}

export interface ShoalAgent {
  enabled: boolean;
  settings: ShoalAgentSettings | null;
}

export interface ShoalQuestion {
  id: string;
  question?: string;
  choices?: string[] | null;
  state?: string;
  answer?: string | null;
  expires_at?: string | null;
}

export interface ShoalApproval {
  id: string;
  tool?: string | null;
  action?: string | null;
  state?: string;
  expires_at?: string | null;
}

export interface ShoalRun {
  id: string;
  state: "queued" | "running" | "question" | "approval" | "waiting" | "failed" | "cancelled" | string;
  answer?: string | null;
  error?: string | null;
  continued_from?: string | null;
  created_at?: string;
  updated_at?: string;
  questions?: ShoalQuestion[];
  approvals?: ShoalApproval[];
}

export interface ShoalMessage {
  id: string;
  run: string;
  seq: number;
  at?: string | null;
  from: "person" | "agent" | "shoal" | string;
  type: "message" | "question" | "approval" | "status" | string;
  text: string;
  question?: {
    id: string;
    choices?: string[] | null;
    state: "waiting" | "answered" | "expired" | string;
    answer?: string | null;
  };
  approval?: {
    id: string;
    tool?: string | null;
    action?: string | null;
    state: "waiting" | "approved" | "denied" | "expired" | string;
  };
  files?: string[];
}

export interface ShoalConversation {
  runs: ShoalRun[];
  messages: ShoalMessage[];
  more: boolean;
}

export interface ShoalBrowserStatus {
  state: "running" | "starting" | "stopping" | "stopped" | string;
  tabs: number;
  controller: "agent" | "person" | string;
  running_since?: string | null;
  last_active_at?: string | null;
  idle_stop_minutes?: number | null;
  memory_bytes?: number;
  downloads_bytes?: number;
  saved_bytes?: number;
  [k: string]: unknown;
}

export interface ShoalBrowserViewport {
  width: number;
  height: number;
  mobile?: boolean;
  touch?: boolean;
  scale?: number;
}

export interface ShoalBrowserLiveView {
  url: string;
  socket_url?: string | null;
  token?: string | null;
  mode: "view" | "control";
  expires_at?: string | number | null;
  viewport?: ShoalBrowserViewport | null;
  restarted?: boolean;
}

export interface NormalizedBot {
  agentId: string;
  computerId: string;
  name: string;
  tagline: string;
  persona: string;
  mascot: string;
  style: string;
  isStarred: boolean;
  status: string;
  internet: boolean;
  mailAddress: string | null;
  provider: string;
  model: string;
  agentEnabled: boolean;
  storageBytes: number;
  updatedAt: string;
}

export class ShoalAPIError extends Error {
  status: number;
  code: string;

  constructor(status: number, code: string, message: string) {
    super(message);
    this.status = status;
    this.code = code;
  }
}

export interface ShoalClientInterface {
  listComputers(label?: string): Promise<ShoalComputer[]>;
  getComputer(agentId: string): Promise<ShoalComputer>;
  createComputer(body: {
    agent_id: string;
    blueprint?: string;
    internet?: boolean;
    labels?: string[];
    metadata?: Record<string, unknown>;
  }): Promise<ShoalComputer>;
  updateComputer(
    agentId: string,
    body: {
      labels?: string[];
      internet?: boolean;
      metadata?: Record<string, unknown>;
    }
  ): Promise<ShoalComputer>;
  deleteComputer(agentId: string): Promise<void>;
  getAgent(agentId: string): Promise<ShoalAgent>;
  configureAgent(agentId: string, body: ShoalAgentSettings): Promise<ShoalAgent>;
  patchAgent(agentId: string, body: Partial<ShoalAgentSettings>): Promise<ShoalAgent>;
  listRuns(agentId: string, limit?: number): Promise<ShoalRun[]>;
  startRun(
    agentId: string,
    body: { input?: string; files?: string[]; continue_from?: string }
  ): Promise<ShoalRun>;
  getRun(agentId: string, runId: string): Promise<ShoalRun>;
  getConversation(agentId: string, runId: string): Promise<ShoalConversation>;
  sendRunMessage(
    agentId: string,
    runId: string,
    body: { input?: string; files?: string[] }
  ): Promise<Record<string, unknown>>;
  cancelRun(agentId: string, runId: string): Promise<Record<string, unknown>>;
  answerQuestion(
    agentId: string,
    runId: string,
    questionId: string,
    answer: string
  ): Promise<ShoalRun>;
  decideApproval(
    agentId: string,
    runId: string,
    approvalId: string,
    decision: "approve" | "deny",
    reason?: string
  ): Promise<Record<string, unknown>>;
  createSession(agentId: string, ttlSecs?: number): Promise<{ token: string; expires_at: string; agent_id: string; mcp_url?: string | null }>;
  streamRunEvents(
    agentId: string,
    runId: string,
    options?: { after?: string | number; signal?: AbortSignal }
  ): Promise<Response>;
  createStreamLink(
    agentId: string,
    types?: string[],
    after?: string
  ): Promise<{ url: string; expires_at: string }>;
  uploadFile(agentId: string, path: string, body: ArrayBuffer, contentType?: string): Promise<Record<string, unknown>>;
  downloadFile(agentId: string, path: string): Promise<{ data: ArrayBuffer; contentType: string }>;
  getBrowserStatus(agentId: string): Promise<ShoalBrowserStatus>;
  startBrowser(agentId: string): Promise<{ state: string }>;
  stopBrowser(agentId: string): Promise<{ state: string }>;
  createBrowserLiveView(
    agentId: string,
    mode?: "view" | "control",
    opts?: { viewport?: ShoalBrowserViewport; embed?: boolean }
  ): Promise<ShoalBrowserLiveView>;
  runBrowserAction(agentId: string, action: string, fields?: Record<string, unknown>): Promise<Record<string, unknown>>;
}

export function loadEnvFileIfNeeded(): void {
  if (process.env.SHOAL_API_KEY) return;
  const candidates = [
    resolve(process.cwd(), ".env"),
    resolve(process.cwd(), "..", ".env"),
    resolve(import.meta.dir, "..", "..", ".env"),
  ];
  for (const filePath of candidates) {
    if (!existsSync(filePath)) continue;
    const raw = readFileSync(filePath, "utf8");
    for (const line of raw.split("\n")) {
      const trimmed = line.trim();
      if (!trimmed || trimmed.startsWith("#")) continue;
      const eq = trimmed.indexOf("=");
      if (eq === -1) continue;
      const key = trimmed.slice(0, eq).trim();
      const value = trimmed.slice(eq + 1).trim().replace(/^['"]|['"]$/g, "");
      if (!(key in process.env)) {
        process.env[key] = value;
      }
    }
    break;
  }
}

export class ShoalClient implements ShoalClientInterface {
  private readonly baseURL: string;
  private readonly apiKey: string;

  constructor(options?: { baseURL?: string; apiKey?: string }) {
    loadEnvFileIfNeeded();
    this.baseURL = (options?.baseURL ?? process.env.SHOAL_API_URL ?? "https://dev.useshoal.com/api/v1").replace(/\/$/, "");
    this.apiKey = options?.apiKey ?? process.env.SHOAL_API_KEY ?? "";
    if (!this.apiKey) {
      throw new Error("SHOAL_API_KEY is not set. Add it to .env or environment.");
    }
  }

  private async request<T>(
    path: string,
    init: RequestInit = {}
  ): Promise<T> {
    const headers = new Headers(init.headers);
    headers.set("Authorization", `Bearer ${this.apiKey}`);
    if (init.body && !headers.has("Content-Type")) {
      headers.set("Content-Type", "application/json");
    }
    if (!headers.has("Accept")) {
      headers.set("Accept", "application/json");
    }

    const res = await fetch(`${this.baseURL}${path}`, {
      ...init,
      headers,
    });

    if (res.status === 204) {
      return undefined as T;
    }

    const text = await res.text();
    let json: any = null;
    if (text) {
      try {
        json = JSON.parse(text);
      } catch {
        // non-JSON error body
      }
    }

    if (!res.ok) {
      const code = json?.error?.code ?? "http_error";
      const message = json?.error?.message ?? (text || `Shoal API HTTP ${res.status}`);
      throw new ShoalAPIError(res.status, code, message);
    }

    return json as T;
  }

  private enc(value: string): string {
    return encodeURIComponent(value);
  }

  async listComputers(label?: string): Promise<ShoalComputer[]> {
    const qs = label ? `?label=${encodeURIComponent(label)}&limit=100` : "?limit=100";
    const res = await this.request<{ data: ShoalComputer[] }>(`/computers${qs}`);
    return res?.data ?? [];
  }

  async getComputer(agentId: string): Promise<ShoalComputer> {
    return this.request<ShoalComputer>(`/computers/${this.enc(agentId)}`);
  }

  async createComputer(body: {
    agent_id: string;
    blueprint?: string;
    internet?: boolean;
    labels?: string[];
    metadata?: Record<string, unknown>;
  }): Promise<ShoalComputer> {
    return this.request<ShoalComputer>("/computers", {
      method: "POST",
      body: JSON.stringify(body),
    });
  }

  async updateComputer(
    agentId: string,
    body: { labels?: string[]; internet?: boolean; metadata?: Record<string, unknown> }
  ): Promise<ShoalComputer> {
    return this.request<ShoalComputer>(`/computers/${this.enc(agentId)}`, {
      method: "PATCH",
      body: JSON.stringify(body),
    });
  }

  async deleteComputer(agentId: string): Promise<void> {
    await this.request<void>(`/computers/${this.enc(agentId)}`, { method: "DELETE" });
  }

  async getAgent(agentId: string): Promise<ShoalAgent> {
    return this.request<ShoalAgent>(`/computers/${this.enc(agentId)}/agent`);
  }

  async configureAgent(agentId: string, body: ShoalAgentSettings): Promise<ShoalAgent> {
    return this.request<ShoalAgent>(`/computers/${this.enc(agentId)}/agent`, {
      method: "PUT",
      body: JSON.stringify(body),
    });
  }

  async patchAgent(agentId: string, body: Partial<ShoalAgentSettings>): Promise<ShoalAgent> {
    return this.request<ShoalAgent>(`/computers/${this.enc(agentId)}/agent`, {
      method: "PATCH",
      body: JSON.stringify(body),
    });
  }

  async listRuns(agentId: string, limit = 10): Promise<ShoalRun[]> {
    const res = await this.request<{ runs: ShoalRun[] }>(
      `/computers/${this.enc(agentId)}/runs?limit=${limit}`
    );
    return res?.runs ?? [];
  }

  async startRun(
    agentId: string,
    body: { input?: string; files?: string[]; continue_from?: string }
  ): Promise<ShoalRun> {
    return this.request<ShoalRun>(`/computers/${this.enc(agentId)}/runs`, {
      method: "POST",
      body: JSON.stringify(body),
    });
  }

  async getRun(agentId: string, runId: string): Promise<ShoalRun> {
    return this.request<ShoalRun>(`/computers/${this.enc(agentId)}/runs/${this.enc(runId)}`);
  }

  async getConversation(agentId: string, runId: string): Promise<ShoalConversation> {
    return this.request<ShoalConversation>(
      `/computers/${this.enc(agentId)}/runs/${this.enc(runId)}/conversation`
    );
  }

  async sendRunMessage(
    agentId: string,
    runId: string,
    body: { input?: string; files?: string[] }
  ): Promise<Record<string, unknown>> {
    return this.request<Record<string, unknown>>(
      `/computers/${this.enc(agentId)}/runs/${this.enc(runId)}/messages`,
      {
        method: "POST",
        body: JSON.stringify(body),
      }
    );
  }

  async cancelRun(agentId: string, runId: string): Promise<Record<string, unknown>> {
    return this.request<Record<string, unknown>>(
      `/computers/${this.enc(agentId)}/runs/${this.enc(runId)}/cancel`,
      { method: "POST" }
    );
  }

  async answerQuestion(
    agentId: string,
    runId: string,
    questionId: string,
    answer: string
  ): Promise<ShoalRun> {
    return this.request<ShoalRun>(
      `/computers/${this.enc(agentId)}/runs/${this.enc(runId)}/questions/${this.enc(questionId)}`,
      {
        method: "POST",
        body: JSON.stringify({ answer }),
      }
    );
  }

  async decideApproval(
    agentId: string,
    runId: string,
    approvalId: string,
    decision: "approve" | "deny",
    reason?: string
  ): Promise<Record<string, unknown>> {
    return this.request<Record<string, unknown>>(
      `/computers/${this.enc(agentId)}/runs/${this.enc(runId)}/approvals/${this.enc(approvalId)}`,
      {
        method: "POST",
        body: JSON.stringify({ decision, reason }),
      }
    );
  }

  async createSession(
    agentId: string,
    ttlSecs = 3600
  ): Promise<{ token: string; expires_at: string; agent_id: string; mcp_url?: string | null }> {
    return this.request(`/computers/${this.enc(agentId)}/sessions`, {
      method: "POST",
      body: JSON.stringify({ ttl_secs: ttlSecs }),
    });
  }

  async streamRunEvents(
    agentId: string,
    runId: string,
    options?: { after?: string | number; signal?: AbortSignal }
  ): Promise<Response> {
    const after = String(options?.after ?? 0);
    const url = `${this.baseURL}/computers/${this.enc(agentId)}/runs/${this.enc(runId)}/events?after=${encodeURIComponent(after)}`;
    const res = await fetch(url, {
      method: "GET",
      headers: {
        Authorization: `Bearer ${this.apiKey}`,
        Accept: "text/event-stream",
        "Last-Event-ID": after,
      },
      signal: options?.signal,
    });

    if (!res.ok) {
      const text = await res.text();
      let parsed: any = null;
      if (text) {
        try {
          parsed = JSON.parse(text);
        } catch {
          // non-JSON error body
        }
      }
      const code = parsed?.error?.code ?? "http_error";
      const message = parsed?.error?.message ?? (text || `Shoal API HTTP ${res.status}`);
      throw new ShoalAPIError(res.status, code, message);
    }

    return res;
  }

  async createStreamLink(
    agentId: string,
    types: string[] = [
      "agent.said",
      "agent.question",
      "agent.needs_approval",
      "agent.answered",
      "agent.failed",
      "agent.sent",
    ],
    after?: string
  ): Promise<{ url: string; expires_at: string }> {
    return this.request("/stream", {
      method: "POST",
      body: JSON.stringify({ agent_id: agentId, types, after }),
    });
  }

  async uploadFile(
    agentId: string,
    path: string,
    body: ArrayBuffer,
    contentType = "application/octet-stream"
  ): Promise<Record<string, unknown>> {
    return this.request<Record<string, unknown>>(
      `/computers/${this.enc(agentId)}/files?path=${encodeURIComponent(path)}`,
      {
        method: "PUT",
        headers: { "Content-Type": contentType },
        body,
      }
    );
  }

  async downloadFile(
    agentId: string,
    path: string
  ): Promise<{ data: ArrayBuffer; contentType: string }> {
    const cleanPath = path.replace(/^\/+/, "");
    const res = await fetch(
      `${this.baseURL}/computers/${this.enc(agentId)}/files?path=${encodeURIComponent(cleanPath)}`,
      {
        method: "GET",
        headers: {
          Authorization: `Bearer ${this.apiKey}`,
          "User-Agent": "shoal-bot/1.0",
        },
      }
    );

    if (!res.ok) {
      const text = await res.text();
      let parsed: any = null;
      if (text) {
        try {
          parsed = JSON.parse(text);
        } catch {
          // non-JSON error body
        }
      }
      const code = parsed?.error?.code ?? "http_error";
      const message = parsed?.error?.message ?? (text || `Shoal API HTTP ${res.status}`);
      throw new ShoalAPIError(res.status, code, message);
    }

    const upstreamType = (res.headers.get("Content-Type") ?? "").split(";")[0].trim().toLowerCase();
    const contentType =
      upstreamType && upstreamType !== "application/octet-stream"
        ? upstreamType
        : inferMimeType(cleanPath);

    return { data: await res.arrayBuffer(), contentType };
  }

  async getBrowserStatus(agentId: string): Promise<ShoalBrowserStatus> {
    return this.request<ShoalBrowserStatus>(`/computers/${this.enc(agentId)}/browser`);
  }

  async startBrowser(agentId: string): Promise<{ state: string }> {
    return this.request<{ state: string }>(`/computers/${this.enc(agentId)}/browser/start`, {
      method: "POST",
      body: JSON.stringify({}),
    });
  }

  async stopBrowser(agentId: string): Promise<{ state: string }> {
    return this.request<{ state: string }>(`/computers/${this.enc(agentId)}/browser/stop`, {
      method: "POST",
      body: JSON.stringify({}),
    });
  }

  async createBrowserLiveView(
    agentId: string,
    mode: "view" | "control" = "view",
    opts?: { viewport?: ShoalBrowserViewport; embed?: boolean }
  ): Promise<ShoalBrowserLiveView> {
    const payload: Record<string, unknown> = { mode };
    if (opts?.viewport) payload.viewport = opts.viewport;
    if (opts?.embed !== undefined) payload.embed = opts.embed;
    try {
      return await this.request<ShoalBrowserLiveView>(`/computers/${this.enc(agentId)}/browser/live_view`, {
        method: "POST",
        body: JSON.stringify(payload),
      });
    } catch (err) {
      // Fallback to minimal { mode } if server validates strict schema before viewport/embed lands
      const hasExtras = opts?.viewport !== undefined || opts?.embed !== undefined;
      if (hasExtras && err instanceof ShoalAPIError && (err.status === 400 || err.status === 422)) {
        return this.request<ShoalBrowserLiveView>(`/computers/${this.enc(agentId)}/browser/live_view`, {
          method: "POST",
          body: JSON.stringify({ mode }),
        });
      }
      throw err;
    }
  }

  async runBrowserAction(
    agentId: string,
    action: string,
    fields: Record<string, unknown> = {}
  ): Promise<Record<string, unknown>> {
    return this.request<Record<string, unknown>>(`/computers/${this.enc(agentId)}/browser/actions`, {
      method: "POST",
      body: JSON.stringify({ action, ...fields }),
      signal: AbortSignal.timeout(130_000),
    });
  }
}

export function inferMimeType(filePath: string): string {
  const lower = filePath.toLowerCase();
  const dot = lower.lastIndexOf(".");
  const ext = dot >= 0 ? lower.slice(dot + 1) : "";
  switch (ext) {
    case "pdf": return "application/pdf";
    case "png": return "image/png";
    case "jpg":
    case "jpeg": return "image/jpeg";
    case "webp": return "image/webp";
    case "gif": return "image/gif";
    case "heic": return "image/heic";
    case "svg": return "image/svg+xml";
    case "docx": return "application/vnd.openxmlformats-officedocument.wordprocessingml.document";
    case "doc": return "application/msword";
    case "xlsx": return "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet";
    case "xls": return "application/vnd.ms-excel";
    case "pptx": return "application/vnd.openxmlformats-officedocument.presentationml.presentation";
    case "ppt": return "application/vnd.ms-powerpoint";
    case "csv": return "text/csv; charset=utf-8";
    case "md": return "text/markdown; charset=utf-8";
    case "txt": return "text/plain; charset=utf-8";
    case "html": return "text/html; charset=utf-8";
    case "json": return "application/json; charset=utf-8";
    case "rtf": return "application/rtf";
    default: return "application/octet-stream";
  }
}

export function normalizeBot(computer: ShoalComputer, agent: ShoalAgent | null): NormalizedBot {
  const meta = (computer.metadata ?? {}) as Record<string, unknown>;
  const str = (k: string, fallback: string) =>
    typeof meta[k] === "string" && (meta[k] as string).trim().length > 0
      ? (meta[k] as string).trim()
      : fallback;

  return {
    agentId: computer.agent_id,
    computerId: computer.id,
    name: str("displayName", prettyAgentName(computer.agent_id)),
    tagline: str("tagline", agent?.enabled ? "Shoal agent computer" : "Agent disabled"),
    persona: agent?.settings?.instructions ?? "",
    mascot: str("mascot", computer.agent_id === "shoal-bot" ? "whiteOrb" : "blueBean"),
    style: str("style", "concise"),
    isStarred: Boolean(meta.starred ?? computer.agent_id === "shoal-bot"),
    status: computer.status ?? "idle",
    internet: Boolean(computer.internet),
    mailAddress: computer.mail_address ?? computer.addresses?.mail ?? null,
    provider: agent?.settings?.provider ?? "deepseek",
    model: agent?.settings?.model ?? "deepseek-flash",
    agentEnabled: Boolean(agent?.enabled),
    storageBytes: computer.storage_bytes ?? 0,
    updatedAt: computer.last_active_at ?? computer.last_run_at ?? computer.created_at ?? new Date().toISOString(),
  };
}

export function slugifyAgentId(name: string): string {
  const base = name
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, "-")
    .replace(/^-+|-+$/g, "")
    .slice(0, 40);
  const safe = base.length > 0 && /^[a-z0-9]/.test(base) ? base : "bot";
  const suffix = Math.random().toString(36).slice(2, 6);
  return `${safe}-${suffix}`;
}

function prettyAgentName(agentId: string): string {
  return agentId
    .split(/[-_]+/)
    .filter(Boolean)
    .map((part) => part.charAt(0).toUpperCase() + part.slice(1))
    .join(" ");
}
