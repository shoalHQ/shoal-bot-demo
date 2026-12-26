import {
  CartesiaVoiceService,
  CartesiaVoiceUnavailableError,
  type CartesiaVoiceServiceInterface,
  type CartesiaVoiceWorkspaceContext,
} from "./cartesia";
import {
  normalizeBot,
  ShoalAPIError,
  ShoalClient,
  type ShoalClientInterface,
  slugifyAgentId,
} from "./shoal";

const DEFAULT_PROVIDER = process.env.SHOAL_MODEL_PROVIDER ?? "deepseek";
const DEFAULT_MODEL = process.env.SHOAL_MODEL ?? "deepseek-flash";
const APP_LABEL = "shoal-app";

function json(data: unknown, status = 200): Response {
  return new Response(JSON.stringify(data), {
    status,
    headers: {
      "Content-Type": "application/json",
      "Access-Control-Allow-Origin": "*",
      "Access-Control-Allow-Methods": "GET,POST,PATCH,PUT,DELETE,OPTIONS",
      "Access-Control-Allow-Headers": "Content-Type,Authorization",
    },
  });
}

function errorResponse(err: unknown): Response {
  if (err instanceof CartesiaVoiceUnavailableError) {
    return json({ error: { code: "voice_unavailable", message: err.message } }, 503);
  }
  if (err instanceof ShoalAPIError) {
    return json({ error: { code: err.code, message: err.message } }, err.status);
  }
  const message = err instanceof Error ? err.message : "Internal server error";
  return json({ error: { code: "internal_error", message } }, 500);
}

async function safeGetAgent(client: ShoalClientInterface, agentId: string) {
  try {
    return await client.getAgent(agentId);
  } catch {
    return null;
  }
}

export function createApp(
  client: ShoalClientInterface,
  voiceService: CartesiaVoiceServiceInterface = new CartesiaVoiceService({ apiKey: "" })
) {
  return async function handle(req: Request): Promise<Response> {
    if (req.method === "OPTIONS") {
      return new Response(null, {
        status: 204,
        headers: {
          "Access-Control-Allow-Origin": "*",
          "Access-Control-Allow-Methods": "GET,POST,PATCH,PUT,DELETE,OPTIONS",
          "Access-Control-Allow-Headers": "Content-Type,Authorization",
        },
      });
    }

    const url = new URL(req.url);
    const parts = url.pathname.split("/").filter(Boolean).map(decodeURIComponent);

    try {
      // GET /health
      if (req.method === "GET" && parts.length === 1 && parts[0] === "health") {
        return json({ status: "ok", service: "shoal-bot-backend" });
      }

      // GET /voice/status
      if (req.method === "GET" && parts.length === 2 && parts[0] === "voice" && parts[1] === "status") {
        return json(voiceService.getStatus());
      }

      // POST /voice/token
      if (req.method === "POST" && parts.length === 2 && parts[0] === "voice" && parts[1] === "token") {
        const body = (await req.json().catch(() => ({}))) as { voiceId?: string; expiresIn?: number };
        const token = await voiceService.createToken({
          voiceId: typeof body.voiceId === "string" ? body.voiceId : undefined,
          expiresIn: typeof body.expiresIn === "number" ? body.expiresIn : undefined,
        });
        return json(token);
      }

      // POST /voice/session (Cartesia Managed Voice Companion session with live workspace context)
      if (req.method === "POST" && parts.length === 2 && parts[0] === "voice" && parts[1] === "session") {
        const body = (await req.json().catch(() => ({}))) as { agentId?: string; voiceId?: string };
        let context: CartesiaVoiceWorkspaceContext | undefined;
        const agentId = typeof body.agentId === "string" ? body.agentId.trim() : "";
        if (agentId) {
          try {
            const computer = await client.getComputer(agentId);
            const agent = await safeGetAgent(client, agentId);
            const normalized = normalizeBot(computer, agent);
            let runState: string | null = null;
            let recentMessages: Array<{ role: string; text: string; type?: string }> = [];
            try {
              const runs = await client.listRuns(agentId, 1);
              if (runs.length > 0) {
                runState = runs[0].state;
                const convo = await client.getConversation(agentId, runs[0].id);
                recentMessages = (convo.messages ?? [])
                  .filter((m) => (m.text ?? "").trim().length > 0)
                  .slice(-10)
                  .map((m) => ({
                    role: m.from,
                    text: m.text,
                    type: m.type,
                  }));
              }
            } catch {
              // Empty or unavailable conversation should never block voice session creation
            }
            let browserStatus: { running: boolean; tabs: number; controller: string } | null = null;
            try {
              const status = await client.getBrowserStatus(agentId);
              browserStatus = {
                running: status.state === "running" || status.state === "starting",
                tabs: status.tabs ?? 0,
                controller: status.controller ?? "agent",
              };
            } catch {
              browserStatus = null;
            }
            context = {
              botName: normalized.name,
              botTagline: normalized.tagline,
              botPersona: normalized.persona,
              runState,
              browserStatus,
              recentMessages,
            };
          } catch {
            // Fall back to default instructions without workspace snapshot if bot lookup fails
          }
        }
        const session = await voiceService.createVoiceSession({
          voiceId: typeof body.voiceId === "string" ? body.voiceId : undefined,
          context,
        });
        return json(session);
      }

      // GET /voice/voices
      if (req.method === "GET" && parts.length === 2 && parts[0] === "voice" && parts[1] === "voices") {
        const limitParam = Number(url.searchParams.get("limit") ?? "30");
        const voices = await voiceService.listVoices(Number.isFinite(limitParam) ? limitParam : 30);
        return json({ voices });
      }

      // GET /bots
      if (req.method === "GET" && parts.length === 1 && parts[0] === "bots") {
        let computers = await client.listComputers(APP_LABEL);
        if (computers.length === 0) {
          computers = await client.listComputers();
        }
        const enriched = await Promise.all(
          computers.map(async (c) => normalizeBot(c, await safeGetAgent(client, c.agent_id)))
        );
        enriched.sort((a, b) => {
          if (a.isStarred !== b.isStarred) return a.isStarred ? -1 : 1;
          return new Date(b.updatedAt).getTime() - new Date(a.updatedAt).getTime();
        });
        return json({ bots: enriched });
      }

      // POST /bots
      if (req.method === "POST" && parts.length === 1 && parts[0] === "bots") {
        const body = (await req.json()) as {
          name?: string;
          agentId?: string;
          tagline?: string;
          persona?: string;
          mascot?: string;
          style?: string;
          provider?: string;
          model?: string;
        };
        const name = (body.name ?? "New Bot").trim() || "New Bot";
        const agentId = (body.agentId?.trim() || slugifyAgentId(name));
        const tagline = (body.tagline ?? "Personal assistant").trim() || "Personal assistant";
        const persona =
          (body.persona ?? "").trim() ||
          `You are ${name}, a sharp, helpful personal assistant with your own persistent Shoal computer. Keep answers clear, direct, and concise.`;

        const computer = await client.createComputer({
          agent_id: agentId,
          blueprint: "default",
          internet: true,
          labels: [APP_LABEL],
          metadata: {
            displayName: name,
            tagline,
            mascot: body.mascot ?? "blueBean",
            style: body.style ?? "concise",
            starred: false,
          },
        });

        const agent = await client.configureAgent(agentId, {
          provider: body.provider ?? DEFAULT_PROVIDER,
          model: body.model ?? DEFAULT_MODEL,
          instructions: persona,
          wake_on: ["mail", "request"],
        });

        return json({ bot: normalizeBot(computer, agent) }, 201);
      }

      // Routes under /bots/:agentId
      if (parts[0] === "bots" && parts.length >= 2) {
        const agentId = parts[1];

        // PATCH /bots/:agentId
        if (req.method === "PATCH" && parts.length === 2) {
          const body = (await req.json()) as {
            name?: string;
            tagline?: string;
            persona?: string;
            mascot?: string;
            style?: string;
            isStarred?: boolean;
            provider?: string;
            model?: string;
          };
          const existing = await client.getComputer(agentId);
          const nextMeta: Record<string, unknown> = { ...(existing.metadata ?? {}) };
          if (body.name !== undefined) nextMeta.displayName = body.name.trim();
          if (body.tagline !== undefined) nextMeta.tagline = body.tagline.trim();
          if (body.mascot !== undefined) nextMeta.mascot = body.mascot;
          if (body.style !== undefined) nextMeta.style = body.style;
          if (body.isStarred !== undefined) nextMeta.starred = body.isStarred;

          const updated = await client.updateComputer(agentId, { metadata: nextMeta });

          let agent = await safeGetAgent(client, agentId);
          if (body.persona !== undefined || body.provider !== undefined || body.model !== undefined) {
            const patch: { instructions?: string; provider?: string; model?: string } = {};
            if (body.persona !== undefined) patch.instructions = body.persona.trim();
            if (body.provider !== undefined) patch.provider = body.provider;
            if (body.model !== undefined) patch.model = body.model;
            agent = agent?.enabled
              ? await client.patchAgent(agentId, patch)
              : await client.configureAgent(agentId, {
                  provider: patch.provider ?? DEFAULT_PROVIDER,
                  model: patch.model ?? DEFAULT_MODEL,
                  instructions: patch.instructions,
                  wake_on: ["mail", "request"],
                });
          }

          return json({ bot: normalizeBot(updated, agent) });
        }

        // DELETE /bots/:agentId
        if (req.method === "DELETE" && parts.length === 2) {
          await client.deleteComputer(agentId);
          return new Response(null, { status: 204 });
        }

        // GET /bots/:agentId/messages
        if (req.method === "GET" && parts.length === 3 && parts[2] === "messages") {
          const runs = await client.listRuns(agentId, 1);
          if (runs.length === 0) {
            return json({ run: null, messages: [] });
          }
          const latest = runs[0];
          const convo = await client.getConversation(agentId, latest.id);
          return json({ run: latest, messages: convo.messages ?? [] });
        }

        // POST /bots/:agentId/messages
        if (req.method === "POST" && parts.length === 3 && parts[2] === "messages") {
          const body = (await req.json()) as {
            input?: string;
            files?: string[];
            activeRunId?: string;
            continueFrom?: string;
          };
          const input = (body.input ?? "").trim();
          const files = body.files?.length ? body.files : undefined;
          if (!input && !files) {
            return json({ error: { code: "invalid_request", message: "input or files required" } }, 400);
          }

          if (body.activeRunId) {
            try {
              const current = await client.getRun(agentId, body.activeRunId);
              if (current.state === "queued" || current.state === "running") {
                await client.sendRunMessage(agentId, body.activeRunId, { input, files });
                return json({ run: current });
              }
            } catch {
              // Fall through and start a new run
            }
          }

          const run = await client.startRun(agentId, {
            input,
            files,
            continue_from: body.continueFrom,
          });
          return json({ run }, 201);
        }

        // GET /bots/:agentId/runs/:runId
        if (req.method === "GET" && parts.length === 4 && parts[2] === "runs") {
          const runId = parts[3];
          const [run, convo] = await Promise.all([
            client.getRun(agentId, runId),
            client.getConversation(agentId, runId),
          ]);
          return json({ run, messages: convo.messages ?? [] });
        }

        // GET /bots/:agentId/runs/:runId/events (SSE live stream)
        if (req.method === "GET" && parts.length === 5 && parts[2] === "runs" && parts[4] === "events") {
          const after = url.searchParams.get("after") ?? req.headers.get("Last-Event-ID") ?? "0";
          const upstream = await client.streamRunEvents(agentId, parts[3], {
            after,
            signal: req.signal,
          });
          return new Response(upstream.body, {
            status: 200,
            headers: {
              "Content-Type": "text/event-stream; charset=utf-8",
              "Cache-Control": "no-cache, no-transform",
              Connection: "keep-alive",
              "Access-Control-Allow-Origin": "*",
            },
          });
        }

        // POST /bots/:agentId/runs/:runId/cancel
        if (req.method === "POST" && parts.length === 5 && parts[2] === "runs" && parts[4] === "cancel") {
          const result = await client.cancelRun(agentId, parts[3]);
          return json({ result });
        }

        // POST /bots/:agentId/runs/:runId/questions/:questionId
        if (
          req.method === "POST" &&
          parts.length === 6 &&
          parts[2] === "runs" &&
          parts[4] === "questions"
        ) {
          const body = (await req.json()) as { answer?: string };
          if (!body.answer?.trim()) {
            return json({ error: { code: "invalid_request", message: "answer is required" } }, 400);
          }
          const run = await client.answerQuestion(agentId, parts[3], parts[5], body.answer.trim());
          return json({ run });
        }

        // POST /bots/:agentId/runs/:runId/approvals/:approvalId
        if (
          req.method === "POST" &&
          parts.length === 6 &&
          parts[2] === "runs" &&
          parts[4] === "approvals"
        ) {
          const body = (await req.json()) as { decision?: "approve" | "deny"; reason?: string };
          if (body.decision !== "approve" && body.decision !== "deny") {
            return json(
              { error: { code: "invalid_request", message: "decision must be approve or deny" } },
              400
            );
          }
          const result = await client.decideApproval(agentId, parts[3], parts[5], body.decision, body.reason);
          return json({ result });
        }

        // POST /bots/:agentId/stream
        if (req.method === "POST" && parts.length === 3 && parts[2] === "stream") {
          const body = (await req.json().catch(() => ({}))) as { after?: string };
          const link = await client.createStreamLink(agentId, undefined, body.after);
          return json(link);
        }

        // POST /bots/:agentId/session
        if (req.method === "POST" && parts.length === 3 && parts[2] === "session") {
          const session = await client.createSession(agentId, 3600);
          return json(session);
        }

        // GET /bots/:agentId/browser
        if (req.method === "GET" && parts.length === 3 && parts[2] === "browser") {
          const status = await client.getBrowserStatus(agentId);
          return json(status);
        }

        // POST /bots/:agentId/browser/start
        if (req.method === "POST" && parts.length === 4 && parts[2] === "browser" && parts[3] === "start") {
          const result = await client.startBrowser(agentId);
          return json(result);
        }

        // POST /bots/:agentId/browser/stop
        if (req.method === "POST" && parts.length === 4 && parts[2] === "browser" && parts[3] === "stop") {
          const result = await client.stopBrowser(agentId);
          return json(result);
        }

        // POST /bots/:agentId/browser/live_view
        if (req.method === "POST" && parts.length === 4 && parts[2] === "browser" && parts[3] === "live_view") {
          const body = (await req.json().catch(() => ({}))) as {
            mode?: string;
            viewport?: {
              width?: number;
              height?: number;
              mobile?: boolean;
              touch?: boolean;
              scale?: number;
            };
            embed?: boolean;
          };
          const mode = body.mode ?? "view";
          if (mode !== "view" && mode !== "control") {
            return json(
              { error: { code: "invalid_request", message: "mode must be view or control" } },
              400
            );
          }
          const viewport =
            body.viewport &&
            typeof body.viewport.width === "number" &&
            typeof body.viewport.height === "number"
              ? (() => {
                  const mobile = body.viewport!.mobile ?? true;
                  const vp: {
                    width: number;
                    height: number;
                    mobile: boolean;
                    touch?: boolean;
                    scale?: number;
                  } = {
                    width: Math.round(body.viewport!.width!),
                    height: Math.round(body.viewport!.height!),
                    mobile,
                  };
                  if (typeof body.viewport!.touch === "boolean") {
                    vp.touch = body.viewport!.touch;
                  } else if (mobile) {
                    vp.touch = true;
                  }
                  if (
                    typeof body.viewport!.scale === "number" &&
                    Number.isFinite(body.viewport!.scale)
                  ) {
                    vp.scale = Math.min(4, Math.max(1, body.viewport!.scale));
                  }
                  return vp;
                })()
              : undefined;
          const embed = typeof body.embed === "boolean" ? body.embed : undefined;
          const liveView = await client.createBrowserLiveView(agentId, mode, { viewport, embed });
          return json(liveView);
        }

        // POST /bots/:agentId/browser/actions
        if (req.method === "POST" && parts.length === 4 && parts[2] === "browser" && parts[3] === "actions") {
          const body = (await req.json().catch(() => ({}))) as Record<string, unknown>;
          const action = typeof body.action === "string" ? body.action.trim() : "";
          if (!action) {
            return json(
              { error: { code: "invalid_request", message: "action is required" } },
              400
            );
          }
          const { action: _ignored, ...fields } = body;
          const result = await client.runBrowserAction(agentId, action, fields);
          return json(result);
        }

        // GET /bots/:agentId/files?path=...
        if (req.method === "GET" && parts.length === 3 && parts[2] === "files") {
          const rawPath = url.searchParams.get("path") ?? "";
          const cleanPath = rawPath.trim().replace(/^\/+/, "");
          const segments = cleanPath.split("/").filter(Boolean);
          if (!cleanPath || segments.length === 0 || segments.some((s) => s === "..")) {
            return json(
              { error: { code: "invalid_request", message: "Valid relative file path is required" } },
              400
            );
          }
          const { data, contentType } = await client.downloadFile(agentId, cleanPath);
          const filename = segments[segments.length - 1].replace(/["\r\n]/g, "_");
          return new Response(data, {
            status: 200,
            headers: {
              "Content-Type": contentType,
              "Content-Disposition": `inline; filename="${filename}"`,
              "Cache-Control": "private, max-age=300",
              "Access-Control-Allow-Origin": "*",
            },
          });
        }

        // PUT /bots/:agentId/files?path=uploads/...
        if (req.method === "PUT" && parts.length === 3 && parts[2] === "files") {
          const filePath = url.searchParams.get("path");
          if (!filePath || !filePath.startsWith("uploads/")) {
            return json(
              { error: { code: "invalid_request", message: "path must start with uploads/" } },
              400
            );
          }
          const bytes = await req.arrayBuffer();
          const result = await client.uploadFile(
            agentId,
            filePath,
            bytes,
            req.headers.get("Content-Type") ?? "application/octet-stream"
          );
          return json({ result });
        }
      }

      return json({ error: { code: "not_found", message: `Unknown route: ${req.method} ${url.pathname}` } }, 404);
    } catch (err) {
      return errorResponse(err);
    }
  };
}

if (import.meta.main) {
  const port = Number(process.env.PORT ?? 8787);
  const client = new ShoalClient();
  const voiceService = new CartesiaVoiceService();
  const app = createApp(client, voiceService);

  const server = Bun.serve({
    hostname: "0.0.0.0",
    port,
    fetch: app,
  });

  console.log(
    `Shoal Bot backend listening on http://${server.hostname}:${server.port} (voice: ${voiceService.getStatus().enabled ? "enabled" : "disabled"})`
  );
}
