# Embedding

An agent-created Adam embed starts as an origin-bound preview and becomes a production installation after the user completes the private claim handoff.

## Avatar states

| State | Renders | Speech | What the user does next |
| --- | --- | --- | --- |
| Unclaimed preview | yes, bounded | trial voice (Paradee) | click claim link → Google sign-in |
| Claimed | yes | trial voice (Paradee) | subscription/trial + ElevenLabs key in dashboard |
| Live | yes | live | nothing |
| Trial expired | inactive placeholder | — | reactivate in dashboard, no re-embed |

The embed rendering is not proof the setup is complete — unclaimed previews render. `verify_installation`'s `nextAction` walks the remaining owner steps (`claim_required` → `subscription` → `tts_key` → `none`) and the registration/`verify` responses carry `ownerActionRequired`/`ownerInstructions` describing the current step.

The `installationId` and `ek_...` embed key values below come from the registration flow in [the quickstart](./QUICKSTART.md) and cannot be hand-written. Installation IDs are opaque strings with no fixed prefix. If you are producing this page for a user and do not have real values, run the provisioning flow first — a placeholder page cannot create a runtime session. If you cannot call the API yourself, ask the user for the exact website origin and template choice and give them the commands to run.

```html
<script
  src="https://adam-speaks.com/assets/avatar-widget/ai-first-embed.js"
  data-installation-id="Xy9kPq2mN7wRtVb4cL6d"
  data-embed-key="ek_..."></script>
```

The preview installation can render the selected public avatar and bounded trial-voice speech before claim — provisional workspaces always speak through the platform's hosted free voice. The agent receives a separate one-time `claimUrl`; never put that URL in this snippet or in public page content.

The browser exchanges the scoped installation key for a short-lived runtime session. The server enforces the exact configured `Origin`, installation status, trial/subscription state, and runtime entitlement on every session and runtime authorization request.

When the owner’s trial ends without an active subscription, the widget transitions to its inactive state and does not present public billing controls. The owner reactivates from Adam without changing the snippet.

Installation keys are browser-visible, scoped capabilities. Do not place provider API keys, Firebase credentials, agent client secrets, owner IDs, claim tokens, or private configuration in the embed.

A copied claimed or unclaimed embed fails to create a runtime session on an unauthorized origin. Any intentionally public static template assets remain non-account content, and the private out-of-band claim URL is never available through the embed.

Avatar owners may use Character Studio to correct imported character UV layouts. These edits remain an owner-scoped avatar configuration overlay; they do not rewrite the original GLB/FBX source or require changes to the embed snippet.

## Chat widget

The same script snippet can render a chat widget — the avatar iframe plus a host-page chat chrome (an inline chat bar under the avatar, or a floating launcher bubble that expands into a panel). The widget is a feature of the embed, not a separate product: same `installationId`, same `ek_...` key, same origin enforcement.

The owner enables it in the Adam Admin Console → Chat Widget page and configures the chat scenario there (provider, model, system prompt). Appearance — display mode, theme, position, welcome message, and colors — is set in Admin Console → UI & Styles, which includes a live preview. To force a presentation mode for one page, add `data-widget-mode="floating"` or `data-widget-mode="inline"`; when omitted, the avatar's configured mode wins.

Chat requirements:

- The avatar must be **claimed** with an **active subscription**. Unclaimed/provisional preview installations render the avatar only — no chat UI.
- The owner must configure their own AI provider key (BYOK) in Admin → API Keys. No platform fallback is used; without a key the embed renders the avatar only — no chat UI appears to visitors.
- Visitor messages go through `POST /v1/runtime-sessions/{sessionId}/chat` authorized by the short-lived runtime token. Replies are generated server-side and displayed as text; by default the widget does not deliver synthesized speech audio to the iframe for playback. Sending `"voice": true` in the request body instead queues the reply on the iframe's speak command — the avatar synthesizes it through its configured provider, plays it, and drives lip-sync, returning `voiceQueued` (the queued `commandId`) in the response. Treat `speech:end` with that `commandId` as spoken and `command:error` as the failure signal.
- While the owner's account is in trial, chat turns count against a fixed trial response budget (default 1,000 across chat and speech commands — whichever runs out first with the trial's time limit). Once spent, the endpoint returns `200` with `{ "status": "limited", "text": "...", "limitReached": true }` — a canned reply rather than a provider-generated one — and the session's widget payload carries `trial: { "exhausted": true, "limitReachedMessage": "..." }` so embeds can disable their composer up front.
- The chat scenario (system prompt, provider, model) never leaves the server; session responses carry only presentation fields.

Owners see the full transcript for widget sessions in Connect, and can take over a conversation or interject manually — something plain embeds cannot offer because integrators run their own LLM/TTS loop there.

For programmatic use, `window.AdamAvatar.chat.send(text)` sends a message, `AdamAvatar.chat.enabled` reports whether chat is live, and `adam:chat.message` DOM events fire per turn.
