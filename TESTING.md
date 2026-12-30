# batcam — on-device test checklist (iPhone X, iOS 16.7.x)

Install through SideStore using the source URL:

`https://raw.githubusercontent.com/jashanpreet141/batcam/main/source.json`

Work through the checks in order. If something fails, note the checklist number, what you expected, what happened, and (if possible) grab a screenshot before force-quitting.

## 1. First launch

- [ ] App launches straight into landscape, full screen, black background, lime `batcam` accent.
- [ ] Camera permission prompt appears once. Denying shows the "Camera access is off" screen with an **OPEN SETTINGS** button; granting after that starts the camera automatically.
- [ ] Launch screen is short and the live preview appears within a few seconds.
- [ ] Top-left readout shows **TELE** selected by default and aperture **f/2.4** (tele lens is forced by default; no auto lens jump).

## 2. Top bar and lens switching

- [ ] Chips exist for **TELE f/2.4**, **WIDE f/1.8** and (if present) **FRONT**.
- [ ] Tapping **WIDE** switches the picture to the wider view, the chip highlights, and the aperture readout changes to **f/1.8**. Zoom resets to 1.0×.
- [ ] Tapping **TELE** switches back; **f/2.4** returns. This is a physical lens switch, not a fake aperture slider.
- [ ] **PROBE** opens the capability probe; the eye/sliders button hides and shows the right-hand control panel.
- [ ] HUD chips never overlap the top bar or the panel at either landscape angle (notch on the left or on the right).

## 3. Live HUD

- [ ] ISO and shutter readings update a few times per second in AUTO mode.
- [ ] Mode indicator shows **A** in auto and **M** in manual.
- [ ] FOCUS shows **AF** / **MF**, WB shows **AWB** or the Kelvin value, ZOOM shows `1.0×`…, FORMAT shows the selected still format.

## 4. Exposure

- [ ] In **AUTO**, dragging **EXPOSURE BIAS** from −3 to +3 EV visibly darkens and brightens the preview.
- [ ] Switching **AUTO → MANUAL** snaps the ISO and shutter sliders to the current live values (no sudden exposure jump).
- [ ] In **MANUAL**, raising ISO brightens the preview; lowering shutter speed (e.g. 1/15s) brightens it; 1/2000s darkens it.
- [ ] The ISO and shutter ranges shown under the sliders match the active lens format.
- [ ] Take a photo in MANUAL at e.g. ISO 200, 1/30s. In Photos, the image visibly matches the preview and its metadata shows the chosen ISO/shutter (not an auto value).
- [ ] While any manual mode is active, the capture should not silently override exposure/focus/WB (`.quality` prioritization is disabled while manual).

## 5. Focus

- [ ] In **AF**, tapping the preview at different subjects makes the picture refocus there.
- [ ] Switching **AF → MF** keeps the lens at the last position; dragging **FOCUS POSITION** smoothly moves focus from near to far and the readout changes.
- [ ] **AF NOW** returns to auto focus and switches the picker to AF; tapping the preview while in MF also returns to AF.
- [ ] In MANUAL focus, a taken photo is sharp where the preview was sharp.

## 6. White balance

- [ ] In **AUTO**, the preview adapts color to warm/cool light.
- [ ] Switching to **MANUAL WB** shows KELVIN and TINT sliders plus 3200K / 5600K / 6500K presets.
- [ ] Dragging KELVIN from 2000K to 10000K makes the preview cooler/bluer at low K and warmer/oranger at high K (or as the hardware defines it), without crashing or freezing at the extremes.
- [ ] TINT moves green ↔ magenta and captures keep the chosen look.

## 7. Zoom

- [ ] With TELE selected, dragging **ZOOM** past 1.0× enlarges the image smoothly up to the reported max zoom.
- [ ] Zoom is clamped to the device range and resets to 1.0× when switching lenses.
- [ ] No "jump" to the other physical lens happens when zooming (no virtual device switching).
- [ ] Selecting **RAW** or **RAW+JPG** while zoomed resets zoom to 1.0×, shows the "RAW LOCK" zoom state, and disables the zoom slider. Switching back to HEIC re-enables zoom. (Bayer RAW on iPhone X is only legal at 1.0×; the app refuses instead of crashing if the device is still zoomed.)

## 8. Still capture and saving

- [ ] Still format picker offers **RAW**, **RAW+JPG**, **HEIC** (when RAW is reported). If RAW is not reported, it explains the HEIC/JPEG fallback.
- [ ] **HEIC**: shutter button animates briefly; first toast says `Saved HEIC → Files`, then a second toast says `Saved to Photos ✓`; the image appears in Photos and in **Files → On My iPhone → batcam → Shots**. Extension is `.heic` (or `.jpg` if the codec was unavailable). The shutter must become tappable again before the Photos toast appears.
- [ ] **RAW**: produces a `.dng` in Shots and Photos; the DNG opens in Photos/Darkroom/Affinity/Lightroom with full tonal latitude and 12 MP dimensions.
- [ ] **RAW+JPG**: produces both a `.dng` and a `.jpg` with the same timestamp prefix, both in Shots and Photos (in Photos they form a single asset with the DNG as the alternate).
- [ ] Photos permission prompt: first save asks to add to Photos; denying still keeps the file in Files and the toast mentions the Photos failure instead of pretending it worked.
- [ ] A photo taken while the phone is held with the notch on the **left** and again with the notch on the **right** both come out upright (not rotated 180° or sideways) in Photos and in Files.
- [ ] Burst of 3 captures: the shutter button disables while saving and each capture completes; no capture gets stuck on "SAVING…".

## 9. Capability probe

- [ ] Opening PROBE shows a loading state, then a report with phone model, iOS version, app version, thermal state and a card for each camera device.
- [ ] Each device lists formats (resolution, fourCC, fps, ISO range, shutter range), RAW pixel formats, photo codecs, video pixel formats, active max zoom, fixed aperture.
- [ ] **SHARE / EXPORT JSON** opens the share sheet with `batcam-capability-report.json`; **COPY JSON** copies it and flips to COPIED.
- [ ] **RUN AGAIN** refreshes the report; **DONE** closes it and the camera preview is still alive.
- [ ] Report the JSON back (share or copy) — it tells us the real supported formats so later video/BATLog features match this exact iPhone X.

## 10. Lifecycle and interruptions

- [ ] Backgrounding the app (Home swipe) pauses the camera; returning to it restarts the preview automatically within a second or two.
- [ ] Opening Control Center / Notification Center does not break the preview; after closing it the camera still works.
- [ ] A phone call or another camera app interrupting the session shows the "CAMERA PAUSED" overlay with **RESUME CAMERA**; tapping it (or returning to the app) recovers the preview.
- [ ] After 5+ minutes of live preview or a few RAW captures the phone may get warm; the app should keep working or show the thermal/system-pressure message instead of freezing.

## 11. Known limits (not bugs)

- Aperture is fixed hardware: f/2.4 tele, f/1.8 wide. batcam only switches lenses and reads it back.
- iPhone X cannot do Apple Log, ProRAW, ProRes, 10-bit capture or stacked Night mode through third-party APIs. 8-bit 4:2:0 video + DNG stills is the real hardware ceiling.
- Free Apple ID signing expires every 7 days; SideStore refreshes it on Wi-Fi with LocalDevVPN connected. 3 active sideloaded apps max including SideStore.

## Reporting a bug

Send: checklist number, expected vs actual, whether it reproduces after relaunch, and the probe JSON if the issue is format/capture related. Issues: <https://github.com/jashanpreet141/batcam/issues>.
