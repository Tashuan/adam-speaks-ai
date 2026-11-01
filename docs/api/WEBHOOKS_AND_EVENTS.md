# Events

Speech events are scoped to a runtime session. Live `/speech` returns `speech.accepted`, `speech.audio_started`, and `speech.completed` with a `speechId` after synthesis; these events are not proof of playback or iframe animation. Playback must be observed separately by the client playing the audio.

For in-avatar speech (`POST /v1/installations/{installationId}/avatar-speech`), the avatar iframe relays its own playback lifecycle to the embedding page — `speech:start`, `speech:end`, `command:error`, and `session.error` — exposed as `AdamAvatar.on(...)`. `speech:end` with the queued `commandId` is the success signal; `command:error` carries the failure `code`/`message`.
