# Speech Sources

The controller can be an AI system, application, backend service, live operator, or agent. Choose a speech path based on where audio will be played.

## Caller-side vs in-avatar speech — read this first

`AdamAvatar.speak()`, REST `/speech`, and MCP `send_avatar_speech` return live-mode audio and alignment to the caller. The iframe is not sent that audio or its mouth cues; playing it in the host does not animate the avatar. Mock responses contain a preview message rather than audio.

To make the **embedded avatar itself** speak — audio, lip-sync, and captions rendered inside the iframe — the host queues speech on the installation's live session:

```http
POST /v1/installations/{installationId}/avatar-speech
X-Installation-Key: ek_...
Origin: https://example.com
Content-Type: application/json

{ "text": "Hello in my own voice." }
```

`200` → `{ "installationId", "speechMode", "sessionId", "commandId", "command": "speak", "status": "queued" }`. The server resolves the installation's live session, enforces entitlements and rate limits, and writes the command the avatar iframe already listens for. The iframe then synthesizes through the metered runtime speech route, plays the audio itself, and drives lip-sync from the provider's mouth cues. `409 SESSION_STALE` means no live iframe is connected — open the embedded page and retry. In `mock` (trial) workspaces the avatar speaks the host-supplied text through the platform's hosted free voice — the trial provider is locked server-side and the fixed preview line is only a fallback when that service is unavailable.

The host holds the durable installation key, not the short-lived runtime token, so this is the supported host-side trigger. The equivalent runtime-token variant is `POST /v1/runtime-sessions/{sessionId}/avatar-speech`, which the embedded page can call directly.

**Confirm playback, not just the queue.** The iframe relays `speech:start`, `speech:end`, `command:error`, and `session.error` to the embedding page, and the embed script re-emits them as `AdamAvatar.on('speech:start' | 'speech:end' | 'command:error' | 'session.error')`. A `200` only means the command was queued; treat `speech:end` with the matching `commandId` as spoken, and fall back (or surface the error) on `command:error`. Do not use the v1 scene-command `speak` payload for text — it accepts scene fields only.

> Embedded webviews (WKWebView, Android WebView, Electron): the iframe plays through its own audio, so the host must allow it — e.g. set `mediaTypesRequiringUserActionForPlayback = []` on the `WKWebViewConfiguration`. The avatar still starts with a suspended AudioContext, so if no in-page gesture can occur, confirm `speech:start` arrives; otherwise the avatar shows its Begin prompt and the host should surface that instead of silently falling back.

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

Live `/speech` currently returns `speech.accepted`, `speech.audio_started`, and `speech.completed` as synthesis lifecycle events before the caller plays the response. They do not confirm actual playback or iframe animation.

Trial-tier workspaces — provisional (unclaimed) installs and claimed workspaces whose entitlements still resolve to mock speech (trialing or missing provider key) — return real synthesized audio through **Paradee**, the platform's hosted free voice, instead of the canned preview. The response reports `mode: "live"` whenever audio is returned; the entitlement's `speechMode` label stays `mock` until the workspace activates. The provider is locked server-side: requested or configured providers are ignored for trial workspaces, so a trial install cannot self-assign a billable provider. When the hosted voice isn't deployed or fails, these workspaces fall back to the old `mode: "mock"` preview response. Live-mode (non-trial) entitlement currently also checks for a workspace provider credential or the owner's ElevenLabs key, in addition to subscription and lifecycle requirements. Selecting Chatterbox or Paradee alone does not satisfy that check; see [claim and activation](./CLAIM_AND_ACTIVATION.md).

## Voice ID (live mode)

`voiceId` is optional on every speech transport. When omitted, the server resolves the avatar's configured voice in this order — matching what the embed itself uses:

1. The runtime config's `VOICE_MODEL_IDS.elevenLabs` (older configs: `ELEVENLABS_VOICE_ID`) — the voice the owner picked in Admin Console → Voice & AI. Also readable by the agent at `GET /v1/runtime-sessions/{sessionId}/bootstrap` → `config.VOICE_MODEL_IDS.elevenLabs`.
2. The avatar document's `voiceId` field — MCP `get_avatar` / `list_avatars`.

`400 SPEECH_INVALID` only fires when no voice can be resolved at all. Send an explicit `voiceId` (`{"text": "...", "voiceId": "..."}`, `AdamAvatar.speak(text, { voiceId })`, or `send_avatar_speech`) only to override the configured voice — and note that a provider credential may restrict voices to an allowlist, so the configured voice is the one guaranteed to be accepted. In `mock` mode the field is ignored, so preview installs work either way.

When the avatar's `TTS_PROVIDER` is `chatterbox`, `voiceId` instead names a reference-clip stem on the owner's self-hosted sidecar (saved at `VOICE_MODEL_IDS.chatterbox`) and may be omitted entirely — the sidecar's default voice is used and no provider credential is required. The resolution order and `400 SPEECH_INVALID` above apply to the ElevenLabs path.

When the avatar's `TTS_PROVIDER` is `paradee` — or the workspace is trial-tier, where Paradee is forced regardless of configuration — `voiceId` names one of the sidecar's four fixed voices (`af_heart`, `am_puck`, `bf_isabella`, `bm_fable`; saved at `VOICE_MODEL_IDS.paradee`) and may be omitted; unknown or ElevenLabs-UUID-shaped ids fall back to the sidecar default and no provider credential is required.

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

For `setExpression`, a name configured in the avatar's Studio emotion map
uses that mapping (including its preset and tuning), even if an older saved
expression has the same name. Unmapped names can still use saved expressions.
An explicit expression holds for the avatar's configured hold duration and
until active speech finishes.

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
