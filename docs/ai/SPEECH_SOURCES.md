# Speech Sources

Browser, REST, WebSocket, and MCP speech requests use the same server-side SpeechOrchestrator and lifecycle. The controller can be an AI system, application, backend service, live operator, or agent.

## Caller-side vs in-avatar speech — read this first

`/speech` (every transport below — browser `AdamAvatar.speak()`, REST, MCP `send_avatar_speech`) is **caller-side**: the server synthesizes the utterance and returns the audio to whoever made the request — `{ audio: { audio_base64, alignment: { mouthCues, words } }, mode, events }`. **The embedded avatar iframe does not receive or play that audio — the avatar's mouth does not move.** Use `/speech` when your own runtime plays the sound (native player, game engine, telephony, speaker hardware) or when you need the audio artifact, not when you want the on-screen avatar to talk.

To make the **embedded avatar itself speak** — audio plus lip-sync and captions rendered inside the iframe — the text must reach the avatar's Connect command channel as a `speak` command carrying `payload.text`. Hosts (the page or app embedding the avatar) do that through the Connect route with the installation embed key:

```http
POST {apiEndpoint}/connect/{avatarId}/command
X-Installation-Key: ek_...
Content-Type: application/json

{
  "sessionId": "{sessionId}",
  "command": {
    "type": "speak",
    "command": "speak",
    "commandId": "cmd-<epoch-ms>-<random>",
    "payload": { "text": "Hello in my own voice." }
  }
}
```

`{apiEndpoint}` is the same base the embed uses (`{scriptOrigin}/api`), `{avatarId}` is the avatar's id, and `{sessionId}` is the live runtime session (`AdamAvatar.session.sessionId`). The iframe then synthesizes and plays the audio itself — same provider and voice resolution as `/speech` — and drives lip-sync from the provider's mouth cues. `409 SESSION_STALE` means no live iframe is connected; `401` means the embed key is wrong for this avatar's installations. Do **not** confuse this with `/v1/runtime-sessions/{sessionId}/command` below — that whitelisted endpoint accepts **scene fields only** and drops `text` by design.

> Embedded webviews (WKWebView, Android WebView, Electron): in-avatar speech plays through the iframe's own audio, so the host must allow it — e.g. set `mediaTypesRequiringUserActionForPlayback = []` on the `WKWebViewConfiguration`, otherwise the avatar stays silent even though speech was accepted.

## Browser

```js
await window.AdamAvatar.speak('Hello from my chat source.');
```

## REST

```http
POST /v1/installations/{installationId}/speech
X-Installation-Key: ek_...
Origin: https://example.com
Content-Type: application/json

{"text":"Hello from my server.","idempotencyKey":"msg-001"}
```

## Lifecycle

```text
accepted → queued → started → audio_started → completed
                         ↘ interrupted
                         ↘ failed
```

Provisional workspaces return `mode: mock` and never call a billable provider. Claimed workspaces also stay in `mock` until the owner has an active subscription and a live TTS provider — their own ElevenLabs API key in the Adam dashboard (Admin → AI settings → TTS API keys), or a self-hosted Chatterbox sidecar selected via `TTS_PROVIDER` on the runtime config; see [claim and activation](./CLAIM_AND_ACTIVATION.md).

## Voice ID (live mode)

`voiceId` is optional on every speech transport. When omitted, the server resolves the avatar's configured voice in this order — matching what the embed itself uses:

1. The runtime config's `VOICE_MODEL_IDS.elevenLabs` (older configs: `ELEVENLABS_VOICE_ID`) — the voice the owner picked in Admin Console → Voice & AI. Also readable by the agent at `GET /v1/runtime-sessions/{sessionId}/bootstrap` → `config.VOICE_MODEL_IDS.elevenLabs`.
2. The avatar document's `voiceId` field — MCP `get_avatar` / `list_avatars`.

`400 SPEECH_INVALID` only fires when no voice can be resolved at all. Send an explicit `voiceId` (`{"text": "...", "voiceId": "..."}`, `AdamAvatar.speak(text, { voiceId })`, or `send_avatar_speech`) only to override the configured voice — and note that a provider credential may restrict voices to an allowlist, so the configured voice is the one guaranteed to be accepted. In `mock` mode the field is ignored, so preview installs work either way.

When the avatar's `TTS_PROVIDER` is `chatterbox`, `voiceId` instead names a reference-clip stem on the owner's self-hosted sidecar (saved at `VOICE_MODEL_IDS.chatterbox`) and may be omitted entirely — the sidecar's default voice is used and no provider credential is required. The resolution order and `400 SPEECH_INVALID` above apply to the ElevenLabs path.

## Scene commands

A live embed session also accepts **scene commands** — remote control of the avatar's camera, background, lighting, look-at, motion parallax, animations, and expressions. Commands are cosmetic: they never synthesize speech, never spend credits, and are delivered only while the avatar iframe is actually connected.

```http
POST /v1/runtime-sessions/{sessionId}/command
Authorization: Bearer <runtimeToken>
Content-Type: application/json

{
  "command": "speak",
  "payload": {
    "cameraPos": { "x": 0, "y": 1.5, "z": 2.2, "duration": 1.5 },
    "backgroundUrl": "https://example.com/backdrop.jpg",
    "lights": { "keyLight": { "color": "#ffd9b0", "intensity": 1.2 } },
    "lookAt": { "enabled": true, "headWeight": 0.8 }
  }
}
```

`200` → `{ "sessionId", "commandId", "command", "status": "queued" }`. `409 SESSION_STALE` (retryable) when the embed iframe isn't connected. The MCP equivalent is `send_avatar_command` (`avatars:command` scope).

### Agent-token variant — `POST /v1/installations/{installationId}/command`

The `runtimeToken` only exists inside the embedded browser, so an agent that provisioned an installation cannot call the session-scoped endpoint directly. The installation-scoped variant accepts the **agent bearer token** (`avatars:command` scope) and targets the installation's most recent live embed session — same request body, same response, same whitelist:

```http
POST /v1/installations/{installationId}/command
Authorization: Bearer <agentToken>
Content-Type: application/json

{ "command": "speak", "payload": { "cameraPos": { "x": 0, "y": 1.5, "z": 2.2 } } }
```

Returns `409 SESSION_STALE` when no live embed session exists for the installation — open the embedded page, then retry. The agent must own the installation (it is bound at provisioning); `installations:manage` clients may target any installation.

### Command types

| `command` | `payload` |
|---|---|
| `speak` | Scene fields below. Text/voice fields are **rejected by whitelist** — speech stays on `POST .../speech` (or `send_avatar_speech`). |
| `playAnimation` | `{ "clipId" \| "name" \| "animation", "loop"? }` — clipId resolves through animation assignments, name through clip display name. |
| `setExpression` | `{ "name" }` — an expression preset name. |
| `interrupt` | `{}` — stops current playback in the embed. |

### `speak` scene fields

All fields are optional; send any subset. Unknown fields are dropped server-side.

| Field | Type | Notes |
|---|---|---|
| `cameraPos` | `{x,y,z,duration?}` object, `[x,y,z]` array, or `"x,y,z"` string | Partial axes allowed. `duration` (seconds, 0–60) eases the move. **Ignored while face mode is active** — it applies to normal-mode framing only. |
| `duration` | number | Fallback tween duration when `cameraPos` has none. |
| `backgroundUrl` | http(s) URL string, `""` clears | Image or video backdrop. |
| `backgroundAudioUrl` | http(s) URL string, `""` clears | Looping ambience track. |
| `backgroundAudioVolume` | number 0–1 | |
| `lights` | object | Per-light keys: `keyLight`, `fillLight`, `rimLight`, `ambientLight`, `environment`. Each accepts `color` (string), `intensity` (0–100), `position` `{x,y,z}`; `keyLight` also accepts `castShadow` (bool), `shadowMapSize` (64–8192), `bias`, `normalBias` (−1–1). `sceneLights` is an array of partial light specs — `[{ "id" \| "name" \| "role", "type"?, "color"?, "intensity"?, "position"?, "enabled"? }]` — that merge onto the avatar's unified light rig by id/name/role; unknown entries create a custom light. |
| `lookAt` | object | `enabled`, `idleEnabled`, `flipForward` (bool); `stiffness`, `headWeight`, `eyesWeight`, `neckWeight`, `spineWeight`, `waistWeight`, `hipWeight` (0–5); `neutralPitch`, `neutralYaw` (−180–180). |
| `motionParallaxEnabled` | boolean | |
| `motionParallaxMode` | `"auto"` \| `"mouse"` | |

### Security notes

- The runtime token and session id are the same credentials the embed uses for `/speech`; commands are additionally gated on the avatar iframe's live connection, so a stolen token cannot queue commands onto a closed session.
- Payloads pass a strict whitelist — anything outside the contract is dropped before delivery.
- Rate limits: 120 commands/minute per session, 300/minute per caller. Speech is metered per session (60/min) and per installation (120/min) — a leaked embed key cannot drain the owner's TTS quota.
