# Account avatar management

The authenticated Adam dashboard is the user-facing management surface for avatars created through agent registration.

## Canonical resource model

```text
workspace
  → avatar
  → installation
  → entitlement
```

A claimed avatar is owned through the verified Firebase user identity. The browser must never choose or submit an `ownerUid` to establish ownership.

Stable identifiers remain unchanged through claim and later edits:

- `workspaceId`
- `avatarId`
- `installationId`

## Account endpoints

These endpoints require a Firebase ID token from the signed-in Adam user:

```text
GET    /api/v1/account/avatars
GET    /api/v1/account/avatars/{avatarId}
GET    /api/v1/account/avatars/{avatarId}/usage
PATCH  /api/v1/account/avatars/{avatarId}
DELETE /api/v1/account/avatars/{avatarId}
GET    /api/v1/account/avatars/chat-prompt
POST   /api/v1/account/avatars/chat-prompt
GET    /api/v1/account/avatars/chat-prompt-drafts/{draftId}
```

The API verifies the token, checks that the avatar belongs to the authenticated user, and returns the public avatar state:

- Ownership: `claimed` or `provisional`
- Speech mode: `mock` or `live`
- Template and runtime references
- Installation ID and allowed origins
- Display name and description
- Greeting and personality metadata
- Voice ID
- Entitlement state
- Plan fields: `planTier` (`standard` | `pro`), `monthlyLoadCap`, `unlimitedOrigins`, `maxOrigins`
- Access state: active or inactive
- Inactive reason when a trial/subscription has ended

The update endpoint accepts avatar presentation/behavior fields, `planTier`, `monthlyLoadCap`, and `allowedOrigins`. It does not allow changing ownership, workspace identity, avatar identity, installation identity, or entitlement state from the browser.

## Chat prompt management

The avatar's chat prompt is stored as structured sections (`widget.chat.prompt`): `persona`, `tone`, `knowledge`, `style`, `rules`, `length`, `custom`. The server composes non-empty sections into the single system prompt each provider receives; the prompt never appears in the embed.

`POST /api/v1/account/avatars/chat-prompt` overwrites the stored sections — unlike PATCH, which deep-merges them — and clears the legacy `systemPrompt` string. It accepts either `{avatarId, prompt}` for a direct owner save, or `{draftId}` to apply a draft staged by an installation-key holder.

`GET /api/v1/account/avatars/chat-prompt` on the same resource reads the *effective* sections — saved `prompt` wins, legacy `systemPrompt` folds into sections, and a bare avatar gets the default persona + response length. Pass `?installationId=` to resolve the bound avatar (the Adam Voice app's "Load prompt" flow) or `?avatarId=` directly.

The draft path is the Adam Voice handoff: a desktop or agent client with the embed key calls `POST /api/v1/installations/{installationId}/chat-prompt` to stage `{prompt}`, then hands the returned `draftId` to the owner review page (`https://adam-speaks.com/adam-voice/prompt?nonce={draftId}`). The signed-in owner previews it via `GET /api/v1/account/avatars/chat-prompt-drafts/{draftId}` and applies it — a leaked embed key alone can never rewrite the chat scenario. Drafts expire after 15 minutes and are single-use.

## Per-avatar plans

Each avatar is billed on its own plan — **Standard ($10/mo)** or **Pro ($15/mo)** — rolled up onto a single subscription invoice. Every runtime session start counts as one **load** against that avatar.

| | Standard | Pro |
|---|---|---|
| Included loads / billing period | 5,000 | 10,000 |
| Trusted origins | 1 | unlimited |
| Depth & video backgrounds | no | yes |
| Share pages / showcase | no | yes |
| Monthly credits | — | 250 |

- Loads beyond the included allowance bill at **$0.002 per load** ($2 per 1,000), metered on the same invoice.
- `monthlyLoadCap` is a hard session ceiling the owner can raise, lower, or set to `0` (unlimited). Default is 2× the included allowance. Sessions past the cap fail with `ENTITLEMENT_DENIED` and `details.atCapacity: true` — the included→cap band bills as overage instead of rejecting.
- `GET .../usage` returns `{ usage: { avatarTier, periodKey, loadsUsed, includedLoads, loadCap, overageLoads, estimatedOverageCents } }` for the current billing period. The period follows the subscription's billing cycle (`p{currentPeriodStart}`), falling back to a calendar month (`m{YYYYMM}`) for trial accounts.
- Switching `planTier` requires an active per-avatar subscription (HTTP 402 `PLAN_UPGRADE_REQUIRED` otherwise) and re-prices the seat immediately; downgrade turns off that avatar's premium features — share/showcase keys minted earlier stop working and depth media falls back to the flat poster.

`allowedOrigins` entries that point at localhost or private-network addresses (loopback, RFC-1918, `.local`, and similar) are platform-admin only. Updates containing them are rejected with HTTP 400 for other accounts, and provisioning seeds only public origins — origins already stored on an avatar continue to work. Origin counts are capped per avatar plan: 1 on Standard, effectively unlimited on Pro (over-limit writes return HTTP 402 `PLAN_UPGRADE_REQUIRED`).

The delete endpoint permanently removes the avatar from the account. It deletes the installation and embed keys, ends any active sessions, and clears the public showcase pointer when set — live embeds for that avatar stop working immediately. For avatars provisioned from a platform template, only the account copy is removed; the template itself remains available to other users. The response reports per-resource removal counts and any failed cleanup phases, and the operation is safe to retry.

## Agent/user handoff

1. The agent starts an origin-bound preview registration.
2. The agent embeds the preview and shows the one-time private `claimUrl` only in trusted chat or terminal.
3. The user signs in once through that private URL.
4. Adam binds the workspace/avatar/installation to the verified Firebase account.
5. The agent polls registration status and preserves the stable embed IDs.
6. The user can later manage or reactivate the avatar from the dashboard without asking the agent to reinstall it.
7. Live speech unlocks when the owner has an active subscription and adds their own ElevenLabs API key in the avatar's Admin → AI settings → TTS API keys. Until then, `speechMode` stays `mock` and speech is served by the platform's hosted free trial voice (Paradee).

## Security

- Keep agent client secrets in the trusted agent environment.
- Keep provider credentials server-side.
- Use the Firebase ID token only for authenticated account requests.
- Treat installation keys as browser capabilities, not account credentials.
- Do not log raw tokens, installation keys, or client secrets.
