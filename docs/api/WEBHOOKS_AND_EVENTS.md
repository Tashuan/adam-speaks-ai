# Events

Speech events are scoped to a runtime session. Live `/speech` returns `speech.accepted`, `speech.audio_started`, and `speech.completed` with a `speechId` after synthesis; these events are not proof of playback or iframe animation. Playback must be observed separately by the client playing the audio.
