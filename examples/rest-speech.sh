#!/usr/bin/env bash
set -euo pipefail

: "${INSTALLATION_ID:?Set INSTALLATION_ID}"
: "${INSTALLATION_KEY:?Set INSTALLATION_KEY}"
: "${ORIGIN:?Set ORIGIN}"
# voiceId is optional — the server uses the avatar's configured voice
# (VOICE_MODEL_IDS.elevenLabs) when omitted. Set VOICE_ID only to override;
# the configured voice is visible at GET /v1/runtime-sessions/{sid}/bootstrap.
VOICE_ID="${VOICE_ID:-}"
VOICE_FIELD=""
[ -n "$VOICE_ID" ] && VOICE_FIELD="\"voiceId\":\"${VOICE_ID}\","

curl -X POST "https://adam-speaks.com/api/v1/installations/${INSTALLATION_ID}/speech" \
  -H "X-Installation-Key: ${INSTALLATION_KEY}" \
  -H "Origin: ${ORIGIN}" \
  -H "Content-Type: application/json" \
  -d "{\"text\":\"Hello from my AI system.\",${VOICE_FIELD}\"idempotencyKey\":\"example-message-001\"}"
