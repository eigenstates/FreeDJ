# FreeDJ DJ Mixer App — Full Chat History & Plan
**Session Date**: 2026-07-20  
**Status**: Planning Complete → Ready for Implementation

---

## Executive Summary

**FreeDJ** is a native Swift + SwiftUI DJ mixer app for iOS and macOS. It supports two-channel simultaneous audio playback with 3-band EQ, headphone cue mixing, waveform visualization with beat detection, and time-stretching beat-matching.

- **Stack**: Swift + SwiftUI + AVAudioEngine + CoreMIDI + Accelerate (no JUCE, no external C++ libs)
- **GitHub**: `eigenstates/FreeDJ` (private)
- **Directory**: `~/Documents/FreeDJ`
- **Bundle ID**: `com.eigenstates.FreeDJ`
- **Platforms**: iOS 16+ | macOS 13+

---

## Requirements (Locked)

### Core Features
1. ✅ **Two-channel audio file mixing** — simultaneous playback
2. ✅ **Per-channel controls**:
   - Volume slider (vertical)
   - Pan knob
   - 3-band EQ (fixed frequencies: 100Hz bass, 1kHz mid, 10kHz treble)
   - Play/pause button
   - Cue toggle (headphones only when active)
   - Beat-match toggle (time-stretch without pitch change)
3. ✅ **Master section**:
   - Master volume slider
   - Horizontal crossfader (A/B mix blend)
4. ✅ **Waveform display**:
   - Full waveform rendered as vertical peak lines
   - Beat markers aligned to inferred beat locations (used for BPM)
   - Draggable playhead for seeking
   - Click to jump to position

### Audio Format Support
- **Formats**: MP3, WAV, AIFF, FLAC, AAC, M4A (all native AVFoundation)

### File Browser
- **iOS**: Access app's own directory OR VLC shared folder
- **macOS**: Configurable music directory (default `~/Music`)
- Tree view + flat list view

### Input Control System
**Keyboard** (default mappings):
- **Channel A**: ASWD keys
- **Channel B**: JIKL keys
- **Master crossfader**: Arrow keys (left/right)

**Mouse/Touch**: Standard slider/knob drag + waveform tap/drag

**MIDI**: Notes + CC messages + transport (Start/Stop/Continue)

**Learn Mode**: Interactive control mapping (highlight → send MIDI/key → map)

### BPM & Beat-Matching (Logic)
- **Independent playback** by default (each deck plays at its own speed)
- **Beat-match toggle per channel**:
  - When ON + other deck has track loaded → stretch to match other deck's BPM
  - When ON + other deck empty/finished → use own BPM (no-op, auto-disable toggle)
- **BPM display**:
  - Success: Show `128 BPM`
  - Failure: Show `— BPM`, beat-match disabled

### UI Layout (Final)
```
┌──────────────────────────────────────────────────────────────────┐
│ DJ MIXER APP                                     [Settings][Learn]│
├──────────────────────────────────────────────────────────────────┤
│ DECK A WAVEFORM                                                   │
│ [📂] house_groove.mp3                                             │
│  |  |  || |||||  ||  |  ||||||||  |  |||  ||  |||||              │
│  .     .     .     .     .     .     .     .     .                │
│                              ▲ playhead (draggable)              │
├──────────────────────────────────────────────────────────────────┤
│ DECK B WAVEFORM                                deep_techno.mp3 [📂]│
│  |||  |  ||  |||||  |||  ||  ||||  |  ||  |||||                 │
│  .     .     .     .     .     .     .     .     .                │
│                      ▲ playhead (draggable)                       │
├────────────────────┬────────────────────┬────────────────────────┤
│ CHANNEL A          │   VU METERS (both) │ CHANNEL B              │
│                    │   A          B     │                        │
│ VOL  HIGH          │   ████       ███   │ VOL  HIGH              │
│  │   MID           │   ██        ████   │  │   MID               │
│ ─┤├─  LOW          │                    │ ─┤├─  LOW              │
│  │   PAN           │  A ◆────────── B   │  │   PAN               │
│ ─┴─                │  CROSSFADER        │ ─┴─                    │
│                    │                    │                        │
│ [PLAY]  [CUE]      │                    │ [PLAY]  [CUE]          │
│ BPM: 128           │                    │ BPM: 124               │
│ [BeatMatch ON]     │                    │ [BeatMatch    ]        │
└────────────────────┴────────────────────┴────────────────────────┘
```

---

## Architecture

### Audio Pipeline (per deck)
```
AVAudioPlayerNode
    ↓ (plays PCM buffer)
AVAudioUnitTimePitch
    ↓ (pitch-preserving tempo stretch, rate: beatMatchTarget)
AVAudioUnitEQ (3-band)
    ↓
AVAudioMixerNode (volume + pan)
    ↓
┌─────────────────────────────────┐
│ Crossfader Logic                 │ (equal-power curve)
│ A: gain = cos(theta)             │
│ B: gain = sin(theta)             │
└─────────────────────────────────┘
    ↓
┌─────────────────────────────────┐
│ Main Mixer → Master Vol → Output │
│ Headphone Mixer (cue only) → HP  │
└─────────────────────────────────┘
```

### Key Classes
- `AudioEngine.swift` — Wraps AVAudioEngine, coordinates decks
- `DeckController.swift` — Per-channel playback, EQ, cue, beat-match
- `BPMAnalyzer.swift` — Accelerate vDSP onset detection → BPM
- `WaveformData.swift` — Peak extraction + beat-grid rendering
- `MainView.swift` — SwiftUI root layout
- `ChannelStripView.swift` — Volume, pan, EQ knobs, transport
- `FileBrowserView.swift` — macOS/iOS file picker
- `InputController.swift` — Keyboard, MIDI, mouse event mapping
- `LearnModeView.swift` — Interactive control learning

---

## 11-Phase Implementation Plan

### Phase 1: Xcode Project Setup
- Create new SwiftUI multiplatform app
- iOS 16+, macOS 13+ targets
- Configure audio background mode, sandbox entitlements, Info.plist

### Phase 2: Audio Engine & Deck Playback *(parallel with 3)*
- `AudioEngine` + `DeckController` classes
- AVAudioPlayerNode → AVAudioUnitTimePitch → AVAudioUnitEQ → AVAudioMixerNode
- File loading (AVAudioFile + PCMBuffer)
- Crossfader equal-power curve

### Phase 3: BPM Detection & Beat-Match *(parallel with 2)*
- `BPMAnalyzer.swift` using vDSP onset signal + autocorrelation
- `BeatMatchController.swift` sets timePitch.rate smoothly

### Phase 4: Waveform Rendering *(parallel with 2-3)*
- `WaveformData.swift` — downsampled peaks [Float]
- `WaveformView.swift` — Canvas rendering, beat grid overlay, playhead

### Phase 5: File Browser
- **macOS**: FileBrowser using NSOpenPanel, configurable root directory
- **iOS**: DocumentPickerViewController + app container access

### Phase 6: Input Control System
- **Keyboard handler**: ASWD, JIKL, arrow keys default mappings
- **MIDI**: CoreMIDI input, note/CC message routing
- **Mouse/Touch**: Gesture recognizers for slider/knob drag

### Phase 7: Learn Mode
- `LearnModeView.swift` — highlight control → wait for input → map

### Phase 8: UI Layout & Components
- `MainView.swift` — HStack (Channel A | Waveforms | Channel B), stacked layout
- `ChannelStripView.swift` — Volume, pan, EQ knobs, transport, cue/beat-match toggles
- `VU Meter` — simple bar chart (AVAudioPlayerNode level taps)

### Phase 9: Settings & Persistence
- `SettingsView.swift` — file browser root (macOS), audio device selection
- UserDefaults for control mappings, app state

### Phase 10: Testing & Debugging
- Test all three file formats (MP3, WAV, FLAC)
- Test beat-match transitions
- Test MIDI learn mode with USB controller
- Profile audio performance

### Phase 11: Final Refinements & Deployment
- Code cleanup, comments
- Asset imports (icons, launch screen)
- Prepare for App Store submission (privacy policy, entitlements)

---

## Key Technical Decisions

1. **Why Swift, not JUCE?**
   - Native `AVAudioUnitTimePitch` eliminates need for external library (Rubber Band)
   - SwiftUI single codebase for iOS + macOS
   - No licensing costs
   - Better OS integration (file pickers, audio routing)

2. **BPM Detection:**
   - Accelerate framework's vDSP for onset signal analysis
   - Autocorrelation to find periodicity
   - If detection fails → show "— BPM", disable beat-match

3. **Waveform Rendering:**
   - Downsampled to ~2000 peaks for screen width
   - Canvas API (SwiftUI 4.0+) for efficient rendering
   - Beat grid markers aligned to detected beat locations

4. **Crossfader Algorithm:**
   - Equal-power curve: A.gain = cos(θ), B.gain = sin(θ)
   - Smooth 50ms blend time on fader movement

5. **Headphone Cue:**
   - Separate mixer output bus routed when cue toggle active
   - OS audio routing handles headphone detection

---

## Verification Checklist

- [ ] Load 3 different file formats, playback works
- [ ] Beat-match toggle syncs two tracks without audible glitches
- [ ] Waveform visualization shows peaks + beat grid markers
- [ ] Keyboard shortcuts work: ASWD, JIKL, arrows
- [ ] MIDI learn mode maps arbitrary controller to EQ/volume
- [ ] Headphone cue mutes main output, plays via headphones only
- [ ] File browser (macOS: configurable path; iOS: app + VLC container)
- [ ] EQ 3-band (100Hz, 1kHz, 10kHz) audibly affects playback
- [ ] Pan knob pans stereo image L/C/R
- [ ] Crossfader blends A ↔ B smoothly
- [ ] App runs on both iOS simulator + macOS

---

## Notes

- **No relation to DrumPal** — This is a completely independent native app
- **No external C++ libraries** — Pure Swift + system frameworks
- **Single Xcode project** — Multiplatform target handles both iOS + macOS
- **Git from day 1** — GitHub integration starts at Phase 1

---

## Next Steps

1. Create directory & GitHub repo: `eigenstates/FreeDJ` private
2. Scaffold Xcode multiplatform SwiftUI project
3. Begin Phase 2-3 audio engine implementation (parallel)
4. Iterate through remaining phases

**Status**: Ready to hand off to implementation agent. All decisions locked, all requirements documented.
