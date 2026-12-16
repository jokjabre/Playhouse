# Sound Pack WAV Assets

Drop generated `.wav` files into the matching pack folder to replace the built-in synth clips automatically:

```text
tv-godot/assets/audio/
  plastic-toy/
  diecast-metal/
  real-cars/
```

## Clip Filenames

Looping clips (automatically configured with seamless forward looping):
- `rolling.wav`
- `wind.wav`
- `scrub.wav`
- `siren_police.wav`
- `siren_fire.wav`
- `siren_ambulance.wav`

One-shot clips:
- `booster.wav`
- `jump.wav`
- `landing.wav`
- `splash.wav`
- `countdown_tick.wav`
- `countdown_go.wav`
- `fanfare_win.wav`
- `fanfare_lose.wav`

## Notes
- **Partial packs work:** Any missing `.wav` file automatically falls back to the built-in synth for that clip.
- **Recommended format:** Mono, 16-bit PCM WAV, `22050` Hz (other standard PCM WAV sample rates and stereo files also load automatically).
- **Runtime overrides:** Files placed in `user://audio/<pack-id>/<clip>.wav` take priority over `res://assets/audio/<pack-id>/<clip>.wav` without needing to re-export.
