#!/usr/bin/env bash
set -euo pipefail

: "${INSTALLATION_ID:?Set INSTALLATION_ID}"
: "${INSTALLATION_KEY:?Set INSTALLATION_KEY}"
: "${ORIGIN:?Set ORIGIN}"
# Live sessions (speechMode: "live") require voiceId — omitting it returns
# SPEECH_INVALID. Read the owner's configured voice from the session bootstrap:
#   GET /v1/runtime-sessions/{sid}/bootstrap → config.VOICE_MODEL_IDS.elevenLabs
# (older configs may use config.ELEVENLABS_VOICE_ID). Mock mode ignores it.
: "${VOICE_ID:?Set VOICE_ID — see bootstrap config.VOICE_MODEL_IDS.elevenLabs}"

curl -X POST "https://adam-speaks.com/api/v1/installations/${INSTALLATION_ID}/speech" \
  -H "X-Installation-Key: ${INSTALLATION_KEY}" \
  -H "Origin: ${ORIGIN}" \
  -H "Content-Type: application/json" \
  -d "{\"text\":\"Hello from my AI system.\",\"voiceId\":\"${VOICE_ID}\",\"idempotencyKey\":\"example-message-001\"}"
