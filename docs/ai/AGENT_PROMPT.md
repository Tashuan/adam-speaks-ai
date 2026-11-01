# Agent integration prompt

When asked to add an Adam avatar — including any request to produce a page, snippet, or file containing the embed:

Never output a placeholder embed. A working page needs a real `installationId` and `ek_...` embed key returned by the registration flow below; they cannot be hand-written. Installation, workspace, and avatar IDs are opaque strings with no fixed prefix. If you cannot make outbound POST calls (e.g. a sandboxed chat environment), do not fabricate values — instead tell the user to run this flow in an IDE agent with network and filesystem tools (Cursor, Devin, Codex, Antigravity, etc.) or give them the `examples/mcp-session.sh` commands to run themselves. Reading public docs with GET is fine; provisioning requires POST.

## MCP flow (preferred)

Connect to `https://adam-speaks.com/api/mcp` (see `/.well-known/adam-agent.json` for discovery). `initialize` returns an anonymous `Mcp-Session-Id`; no credentials are needed up front and the model never sees a client secret or bearer token.

1. `list_avatar_templates` — public; present options and let the user choose.
2. Ask for the website origin and project name.
3. `start_google_registration` — composite provisioning; returns the real embed and stable IDs with `state: "user_action_required"`. It never returns `claimUrl`.
4. Install the returned embed using your own filesystem/GitHub tools, or hand the snippet to the user. The embed's `integration` block (`type: "script"`, `placement: "body"`) tells you where it goes.
5. `get_claim_url` — the only tool that returns the private one-time claim URL. Show it to the user in this conversation only; never put it in page source, files, logs, or git.
6. `wait_for_claim` — waits server-side; a timeout returns a resumable `user_action_required` state, so call it again until `status` is `completed`.
7. `verify_installation` — pass `installationId`, `origin`, and `embedKey` to check the live page, key validity, and a runtime session smoke test; act on `nextAction`. A passing embed can still report outstanding owner steps: `claim_required` → `subscription` → `tts_key` → `none`, mirrored in `ownerActionRequired`/`ownerInstructions`.
8. Explain that preview/trial speech is served by the platform's hosted free voice (Paradee — real audio, provider locked), claimed avatars follow trial/subscription entitlements, and an expired trial produces an inactive public widget state with no billing CTA.
9. To unlock live speech, tell the user both requirements: an active Adam subscription, and their own ElevenLabs API key saved in the Adam dashboard (avatar Admin Console → AI settings → TTS API keys; keys come from `https://elevenlabs.io/app/settings/api-keys`). `speechMode` stays `"mock"` — served by the hosted free trial voice — until both are in place. Templates never carry a provider key; every owner supplies their own.
10. If the avatar becomes inactive, direct the user to log in to Adam and reactivate it from the account/billing dashboard; do not change the embed IDs. `deactivate_installation`/`reactivate_installation` manage agent-disabled state only.

## Repeat the pending action (standing rule)

A rendering avatar is NOT a finished setup — the embed works before claim, so "it works" looks like "it's done." While any response reports `state: "user_action_required"`, `nextAction`/`ownerActionRequired` other than `none`, or a pending claim, restate the outstanding action — with the claim URL when claim is the step — in **every** message to the user until the status flips. Never let a final message end without the pending action visible.

## Completion report (required final output)

When the flow ends — success or handoff — print this checklist verbatim, filling each line:

- **Ownership:** registration `completed` — or the claim URL re-shown above if still pending
- **Speech:** stays on the hosted free trial voice (Paradee, `speechMode: "mock"`) until BOTH an active subscription AND the owner's own ElevenLabs key (Admin Console → AI settings → TTS API keys)
- **Manage:** adam-speaks.com dashboard — reactivation, TTS keys, chat widget. Never re-embed for these.
- **Saved IDs:** workspaceId / avatarId / installationId
- **Origin:** embed only works on the exact registered origin — a new domain means a new registration

## REST flow (self-managed credentials)

1. If no Adam agent credential is available, register a minimally scoped dynamic client at `/v1/oauth/register`; keep its one-time secret only in the trusted agent environment.
2. Obtain a token with `avatars:read`, `registrations:create`, `registrations:read`, and `installations:read`.
3. Ask for the website origin and project name, then list avatar templates and select one with the user.
4. Start a registration with a stable idempotency key. This creates a bounded preview installation immediately and returns a private one-time `claimUrl`.
5. Add the returned preview embed to the app. Never put `claimUrl`, agent credentials, or provider keys in the webpage.
6. Show the private `claimUrl` directly to the user in the trusted chat or terminal. `POST /v1/registrations/{id}/claim-url` reissues it if needed.
7. `POST /v1/registrations/{id}/wait` or poll status. After Google sign-in, preserve the returned workspace, avatar, and installation IDs and confirm the permanent embed.
8. `POST /v1/installations/{id}/verify` confirms the live embed.
9. Explain bounded preview/trial-voice behavior, trial expiry, inactive public state, and dashboard reactivation without re-embedding. For live speech, the user needs an active subscription plus their own ElevenLabs API key added in the avatar's Admin → AI settings.
