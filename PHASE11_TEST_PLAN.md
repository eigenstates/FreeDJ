# Phase 11: Testing & Validation Plan

**Date**: 2026-07-20  
**Status**: Starting Phase 11  
**Test Files**: ~/Music/MP3/ (3+ tracks) and ~/Music/FLAC/ (18+ tracks)  
**Build**: Clean macOS arm64

---

## Test Session 1: Basic File Loading & BPM Detection

### Objective
Verify that the app can load audio files from both MP3 and FLAC formats, and successfully detect BPM values.

### Test 1.1: Load MP3 File
**Steps:**
1. Launch FreeDJ app
2. Click file browser icon (top-left of Deck A waveform)
3. Navigate to ~/Music/MP3
4. Select first track (e.g., "01. Sketch for Summer.mp3")
5. Verify filename appears in Deck A

**Expected Result:**
- ✓ File loads without crash
- ✓ Filename displayed ("01. Sketch for Summer.mp3")
- ✓ Duration displayed in waveform
- ✓ BPM detection starts (async)

**Pass/Fail**: [ ]  
**Notes**: 

---

### Test 1.2: BPM Detection (MP3)
**Steps:**
1. Load MP3 file from Test 1.1
2. Wait 2-3 seconds for async BPM detection
3. Look at Channel A strip (bottom-left)
4. Check BPM display

**Expected Result:**
- ✓ BPM label shows numeric value (e.g., "120 BPM") OR "— BPM" if detection fails
- ✓ Beat-match toggle state matches BPM validity:
  - BPM exists → toggle enabled
  - BPM is nil → toggle disabled (grayed out)

**Pass/Fail**: [ ]  
**Notes**: _Actual BPM value_: 

---

### Test 1.3: Load FLAC File
**Steps:**
1. Click file browser icon (top-right of Deck B waveform)
2. Navigate to ~/Music/FLAC
3. Select first track (e.g., "01. Sketch for Summer.flac")
4. Verify filename appears in Deck B

**Expected Result:**
- ✓ File loads without crash
- ✓ Filename displayed in Deck B
- ✓ Waveform renders with peaks
- ✓ BPM detection runs

**Pass/Fail**: [ ]  
**Notes**: 

---

### Test 1.4: BPM Detection (FLAC)
**Steps:**
1. Wait for FLAC BPM detection (2-3 sec)
2. Check Channel B BPM display

**Expected Result:**
- ✓ BPM value displays (or "— BPM")
- ✓ Beat-match toggle reflects BPM validity

**Pass/Fail**: [ ]  
**Notes**: _Actual BPM value_: 

---

## Test Session 2: Waveform Rendering

### Test 2.1: Waveform Peaks Display (MP3)
**Steps:**
1. Ensure Deck A has MP3 loaded (from Test 1.1)
2. Observe waveform panel at top-left
3. Look for vertical peak lines

**Expected Result:**
- ✓ Waveform displays as vertical lines (not blank, not spline)
- ✓ Peak heights vary representing amplitude
- ✓ Line density appropriate for track length
- ✓ No visual artifacts/flickering

**Pass/Fail**: [ ]  
**Notes**: 

---

### Test 2.2: Beat Markers (FLAC with valid BPM)
**Steps:**
1. Ensure Deck B has FLAC with detected BPM (from Test 1.4)
2. Observe waveform panel at top-right
3. Look for small vertical marks (beat markers) overlaid on peaks
4. Estimate beat spacing (should be roughly even intervals if BPM is steady)

**Expected Result:**
- ✓ Beat markers visible (if BPM successfully detected)
- ✓ Markers appear at regular intervals
- ✓ No markers if BPM is nil

**Pass/Fail**: [ ]  
**Notes**: 

---

### Test 2.3: Playhead Positioning
**Steps:**
1. Click at various positions on Deck A waveform (center, 75%, 25%)
2. Observe playhead line in waveform

**Expected Result:**
- ✓ Playhead jumps to clicked position
- ✓ Playhead is a vertical line (distinct from peaks)
- ✓ Position corresponds to click location

**Pass/Fail**: [ ]  
**Notes**: 

---

### Test 2.4: Playhead Drag
**Steps:**
1. Click and drag playhead in Deck B waveform left → right
2. Observe position change smoothly

**Expected Result:**
- ✓ Playhead follows drag cursor
- ✓ Smooth animation (not jumpy)
- ✓ Seek position updates (check via play position)

**Pass/Fail**: [ ]  
**Notes**: 

---

## Test Session 3: Audio Playback & Transport

### Test 3.1: Play Button (Deck A)
**Steps:**
1. Load MP3 in Deck A (from Test 1.1)
2. Click Play button (left side of Channel A strip)
3. Listen for audio output
4. Wait 5 seconds
5. Observe waveform playhead movement

**Expected Result:**
- ✓ Audio plays from speakers/headphones
- ✓ Play button icon changes to Pause
- ✓ Playhead advances in real-time
- ✓ No audio distortion/crackling

**Pass/Fail**: [ ]  
**Notes**: 

---

### Test 3.2: Pause Button (Deck A)
**Steps:**
1. While playing (from Test 3.1), click Pause button
2. Observe playhead stops
3. Listen for audio stopping

**Expected Result:**
- ✓ Audio stops immediately
- ✓ Playhead stops moving
- ✓ Play button icon displays (ready to resume)

**Pass/Fail**: [ ]  
**Notes**: 

---

### Test 3.3: Play/Pause Toggle
**Steps:**
1. Press space bar OR click Play button again
2. Audio resumes from paused position

**Expected Result:**
- ✓ Audio resumes without reset
- ✓ Playhead continues from pause point
- ✓ No audio artifacts on resume

**Pass/Fail**: [ ]  
**Notes**: 

---

### Test 3.4: Dual Playback (Both Decks)
**Steps:**
1. Load MP3 in Deck A, FLAC in Deck B
2. Play Deck A (click Play)
3. Play Deck B (click Play)
4. Listen to both tracks simultaneously

**Expected Result:**
- ✓ Both tracks play at same time
- ✓ Audio from both channels audible
- ✓ Volume levels independent (can control separately)
- ✓ No stuttering/glitching

**Pass/Fail**: [ ]  
**Notes**: 

---

## Test Session 4: Volume & Pan Controls

### Test 4.1: Deck A Volume Fader
**Steps:**
1. Play Deck A audio (from Test 3.1)
2. Drag Volume fader (vertical slider, left side of Channel A)
3. Move up → down
4. Observe audio level change

**Expected Result:**
- ✓ Fader drag is smooth
- ✓ Audio volume decreases when fader moves down
- ✓ Audio volume increases when fader moves up
- ✓ Changes in real-time (no lag)

**Pass/Fail**: [ ]  
**Notes**: 

---

### Test 4.2: Pan Knob (Deck B)
**Steps:**
1. Play Deck B audio
2. Rotate Pan knob (circular, far right of Channel B)
3. Full rotation: left → center → right
4. Listen to stereo imaging

**Expected Result:**
- ✓ Knob drag is smooth (circular motion)
- ✓ Audio pans to left speaker when knob rotated left
- ✓ Audio centered when knob at middle
- ✓ Audio pans to right when knob rotated right

**Pass/Fail**: [ ]  
**Notes**: 

---

### Test 4.3: Crossfader
**Steps:**
1. Both Deck A & B playing simultaneously
2. Drag Crossfader (horizontal slider at bottom center)
3. Full range: left (A only) → center (equal) → right (B only)
4. Listen to blend

**Expected Result:**
- ✓ Fader at left: only Deck A audible, Deck B silent
- ✓ Fader at center: both decks at equal volume
- ✓ Fader at right: only Deck B audible, Deck A silent
- ✓ Smooth transition (no volume dips in middle)

**Pass/Fail**: [ ]  
**Notes**: 

---

## Test Session 5: EQ Controls

### Test 5.1: Low EQ Knob (Deck A)
**Steps:**
1. Play Deck A audio
2. Rotate LOW EQ knob (bottom knob, left of Channel A volume)
3. Rotate fully counterclockwise (-12 dB)
4. Observe bass reduction
5. Rotate fully clockwise (+12 dB)
6. Observe bass boost

**Expected Result:**
- ✓ At -12 dB: bass frequencies reduced (bass sounds thin)
- ✓ At 0 (center): neutral response
- ✓ At +12 dB: bass boosted (more prominent low end)
- ✓ Changes audible in real-time

**Pass/Fail**: [ ]  
**Notes**: 

---

### Test 5.2: Mid EQ Knob (Deck B)
**Steps:**
1. Play Deck B audio
2. Rotate MID EQ knob (middle knob, left of Channel B volume)
3. Range: fully left (-12 dB) → fully right (+12 dB)
4. Listen for midrange presence change

**Expected Result:**
- ✓ At -12 dB: midrange reduced (hollow/scooped)
- ✓ At +12 dB: midrange boosted (presence/punch)
- ✓ Changes audible

**Pass/Fail**: [ ]  
**Notes**: 

---

### Test 5.3: High EQ Knob (Deck A)
**Steps:**
1. Play Deck A audio
2. Rotate HIGH EQ knob (top knob, left of Channel A volume)
3. Counterclockwise: treble reduction
4. Clockwise: treble boost
5. Listen for brightness change

**Expected Result:**
- ✓ At -12 dB: treble reduced (duller/darker)
- ✓ At +12 dB: treble boosted (brighter/more detail)
- ✓ Changes audible in real-time

**Pass/Fail**: [ ]  
**Notes**: 

---

## Test Session 6: Beat-Match Feature

### Test 6.1: Beat-Match Toggle (Setup)
**Steps:**
1. Load two files with different tempos:
   - Deck A: Select any track from MP3/FLAC
   - Deck B: Select different track from MP3/FLAC
2. Ensure both have detected BPM (from Tests 1.2, 1.4)
3. Play both decks simultaneously

**Expected Result:**
- ✓ Both tracks play at their native tempos
- ✓ Playheads advance independently
- ✓ Audible tempo difference (if tracks have different BPMs)

**Pass/Fail**: [ ]  
**Notes**: _Deck A BPM_: ___ _Deck B BPM_: ___

---

### Test 6.2: Enable Beat-Match (Deck A)
**Steps:**
1. From Test 6.1 state (both playing, different tempos)
2. Click Beat-Match toggle on Channel A (green switch)
3. Wait 1-2 seconds
4. Listen to Deck A tempo adjust

**Expected Result:**
- ✓ Deck A tempo speeds up or slows down to match Deck B
- ✓ Adjustment is smooth (no clicks/pops)
- ✓ Tempos sync within ~1 second
- ✓ Tracks now play in sync

**Pass/Fail**: [ ]  
**Notes**: 

---

### Test 6.3: Disable Beat-Match
**Steps:**
1. From synced state (Test 6.2)
2. Click Beat-Match toggle to OFF
3. Listen for Deck A returning to original tempo

**Expected Result:**
- ✓ Deck A tempo returns to original
- ✓ Smooth transition (no glitch)
- ✓ Tempos drift apart again

**Pass/Fail**: [ ]  
**Notes**: 

---

### Test 6.4: Beat-Match with nil BPM
**Steps:**
1. Load file with failed BPM detection (shows "— BPM")
2. Try to click Beat-Match toggle

**Expected Result:**
- ✓ Beat-Match toggle is disabled (grayed out)
- ✓ Cannot be toggled on
- ✓ Tooltip or visual indicator shows why

**Pass/Fail**: [ ]  
**Notes**: 

---

## Test Session 7: Cue (Headphone) Monitoring

### Test 7.1: Cue Toggle (requires headphones plugged in)
**Steps:**
1. Plug in headphones
2. Play Deck A
3. Observe audio in speakers
4. Click CUE button (Channel A, bottom)
5. Listen for audio switching to headphones only
6. Speakers should be silent

**Expected Result:**
- ✓ Audio routes to headphones when CUE active
- ✓ Main speakers muted
- ✓ CUE button highlighted/active state
- ✓ Only headphone bus receives audio

**Pass/Fail**: [ ]  
**Notes**: 

---

### Test 7.2: Toggle CUE Off
**Steps:**
1. From cued state (Test 7.1)
2. Click CUE button again
3. Listen for audio returning to speakers

**Expected Result:**
- ✓ Audio returns to speakers/main output
- ✓ Smooth routing transition
- ✓ CUE button no longer highlighted

**Pass/Fail**: [ ]  
**Notes**: 

---

## Test Session 8: File Browser Navigation

### Test 8.1: Tree View (macOS)
**Steps:**
1. Click file browser icon (any waveform)
2. Verify "Tree" tab is selected
3. Expand folders by clicking disclosure triangles
4. Navigate to ~/Music/MP3 and ~/Music/FLAC

**Expected Result:**
- ✓ Folder hierarchy displays correctly
- ✓ Can expand/collapse folders
- ✓ Audio files show music note icon
- ✓ File extensions visible (.mp3, .flac)

**Pass/Fail**: [ ]  
**Notes**: 

---

### Test 8.2: Flat List View
**Steps:**
1. Click "List" tab in file browser
2. Observe all audio files in flat list

**Expected Result:**
- ✓ All audio files display in single list
- ✓ Can sort by Name or Date (picker at top)
- ✓ File extensions visible

**Pass/Fail**: [ ]  
**Notes**: 

---

### Test 8.3: Change Folder (macOS)
**Steps:**
1. In file browser, click "Change Folder" button
2. Select a different directory (e.g., ~/Desktop)
3. Browser updates to new folder

**Expected Result:**
- ✓ Folder selection dialog opens
- ✓ Can navigate to new directory
- ✓ Browser reloads with new files

**Pass/Fail**: [ ]  
**Notes**: 

---

## Test Session 9: Settings & Persistence

### Test 9.1: Open Settings
**Steps:**
1. Click "Settings" button (top toolbar)
2. Observe Settings sheet

**Expected Result:**
- ✓ Settings view opens
- ✓ Audio device selection visible
- ✓ MIDI device selection visible
- ✓ Can close sheet (Cancel or dismiss)

**Pass/Fail**: [ ]  
**Notes**: 

---

### Test 9.2: Audio Device Selection
**Steps:**
1. In Settings, find audio device dropdown
2. List available audio output devices
3. Select different device (if multiple available)

**Expected Result:**
- ✓ Device list populates
- ✓ Can select device
- ✓ Audio routes to selected device on next playback

**Pass/Fail**: [ ]  
**Notes**: 

---

### Test 9.3: Settings Persistence
**Steps:**
1. Configure a setting (e.g., select audio device)
2. Close Settings
3. Quit app (Cmd+Q)
4. Relaunch app
5. Open Settings again

**Expected Result:**
- ✓ Setting persists (device still selected)
- ✓ No reset to defaults
- ✓ State preserved across restarts

**Pass/Fail**: [ ]  
**Notes**: 

---

## Test Session 10: Keyboard Input (macOS)

### Test 10.1: Deck A Keyboard Shortcuts
**Steps:**
1. Load audio in Deck A
2. Press each key and verify behavior:
   - Q: Volume up
   - A: Volume down
   - Z: Rewind to start
   - W: High EQ up
   - S: High EQ down
   - X: Play/Pause toggle
   - E: Mid EQ up
   - D: Mid EQ down
   - R: Low EQ up
   - F: Low EQ down

**Expected Result:**
- ✓ All keys map to expected controls
- ✓ Volume/EQ knobs respond to key presses
- ✓ Play/Pause and Rewind functions work
- ✓ Changes are smooth and responsive

**Pass/Fail**: [ ]  
**Notes**: 

---

### Test 10.2: Deck B Keyboard Shortcuts
**Steps:**
1. Load audio in Deck B
2. Press each key and verify behavior:
   - U: Volume up
   - J: Volume down
   - M: Rewind to start
   - I: High EQ up
   - K: High EQ down
   - ,: Play/Pause toggle
   - O: Mid EQ up
   - L: Mid EQ down
   - .: Cue toggle
   - P: Low EQ up
   - ;: Low EQ down

**Expected Result:**
- ✓ All keys map to expected controls (Deck B)
- ✓ Volume/EQ knobs respond to key presses
- ✓ Play/Pause, Cue, and Rewind functions work

**Pass/Fail**: [ ]  
**Notes**: 

---

### Test 10.3: Crossfader Keyboard
**Steps:**
1. Press each key and observe crossfader movement:
   - V: Move fader toward Deck A
   - N: Move fader toward Deck B
   - C: Move fader all the way to Deck A
   - M: Move fader all the way to Deck B
2. Verify smooth movement

**Expected Result:**
- ✓ V: fader moves incrementally left (toward A)
- ✓ N: fader moves incrementally right (toward B)
- ✓ C: fader snaps all the way to Deck A
- ✓ M: fader snaps all the way to Deck B
- ✓ Smooth movement

**Pass/Fail**: [ ]  
**Notes**: 

---

## Test Session 11: Performance & Stability

### Test 11.1: Long File Playback
**Steps:**
1. Load longer track (10+ min FLAC)
2. Play to end
3. Monitor CPU usage (Activity Monitor)
4. Check for audio glitches/dropout

**Expected Result:**
- ✓ No glitches during playback
- ✓ CPU usage reasonable (<30% on single core)
- ✓ Memory stable (no leak)
- ✓ Playhead accurate at end of file

**Pass/Fail**: [ ]  
**Notes**: 

---

### Test 11.2: Rapid Control Changes
**Steps:**
1. While playing audio:
   - Adjust volume rapidly
   - Change EQ quickly
   - Move crossfader back/forth
   - Seek multiple times

**Expected Result:**
- ✓ No crashes
- ✓ Audio doesn't stutter
- ✓ All controls remain responsive

**Pass/Fail**: [ ]  
**Notes**: 

---

### Test 11.3: Load Multiple Files Quickly
**Steps:**
1. Load MP3 in Deck A
2. Load FLAC in Deck B
3. Load different MP3 in Deck A again
4. Load different FLAC in Deck B

**Expected Result:**
- ✓ All loads succeed
- ✓ Filenames update correctly
- ✓ No crashes or hangs
- ✓ BPM detection re-runs each time

**Pass/Fail**: [ ]  
**Notes**: 

---

## Summary Results

### Test Sessions Passed
- Session 1 (File Loading & BPM): [ ] ✓ / [ ] ✗
- Session 2 (Waveform): [ ] ✓ / [ ] ✗
- Session 3 (Playback & Transport): [ ] ✓ / [ ] ✗
- Session 4 (Volume & Pan): [ ] ✓ / [ ] ✗
- Session 5 (EQ): [ ] ✓ / [ ] ✗
- Session 6 (Beat-Match): [ ] ✓ / [ ] ✗
- Session 7 (Cue): [ ] ✓ / [ ] ✗ (requires headphones)
- Session 8 (File Browser): [ ] ✓ / [ ] ✗
- Session 9 (Settings): [ ] ✓ / [ ] ✗
- Session 10 (Keyboard): [ ] ✓ / [ ] ✗
- Session 11 (Performance): [ ] ✓ / [ ] ✗

### Critical Issues Found
(To be filled during testing)

### Minor Issues Found
(To be filled during testing)

### Recommendations
(To be filled after testing)

---

## How to Run Tests

### Option 1: Manual Testing (Recommended First Pass)
1. Open PHASE11_TEST_PLAN.md (this file)
2. Launch FreeDJ app: `open ~/Library/Developer/Xcode/DerivedData/FreeDJ-gpohtqlljmfweybneajknnczvxiy/Build/Products/Debug/FreeDJ.app`
3. Work through test sessions sequentially
4. Mark Pass/Fail and notes in this document
5. Commit results to git

### Option 2: Quick Spot Check (If time-constrained)
Run Sessions 1, 3, 4, 6 only (core functionality):
- File Loading & BPM Detection
- Audio Playback & Transport
- Volume & Pan Controls
- Beat-Match Feature

---

## Notes for Test Execution
- All test audio files are in ~/Music/{MP3,FLAC}
- Session 7 (Cue) requires headphones to be plugged in
- Sessions 10 (Keyboard) is macOS-specific
- Timing for BPM detection: expect 1-3 seconds after file load
- If a test fails, capture error message/logs for debugging
