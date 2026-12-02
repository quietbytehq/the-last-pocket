# Release verification — 0.7.1

- The original 16 source suites plus the new champion/online suite passed: 19,628 assertions, zero failures. These cover rules, AI, manual saves, controls, all 48 rivals and the new ending/posting flow.
- New native title/ending/privacy playthrough: 9/9 checks passed. Title-only group art, final-win trophy scene, player name, Continue, champion share offer, F2/local-only and no unintended HTTP request were exercised with viewport key and mouse events. Rendered title, corrected trophy handover and privacy screens were visually inspected.
- Local Worker integration: 19 checks passed under real wrangler dev and disposable D1. Valid/best-per-name score, threshold/ceiling/increment/type validation, blocked/leetspeak name, unknown/prototype/array mode, concurrent six-per-hour limit, full salted IP hashes, admin access/deletion, generic server errors, real game post, and champion badge persistence alongside higher incomplete scores.
- Clean Linux x86-64 export: all 55 compiled runtime checks passed, including both new illustrations. At 1920×1080 Compatibility/Performance on Mesa Intel RPL-P, pool averaged 59.64 fps, snooker 60.00 fps and GOAT AI 59.39 fps across 600/360/360 real GPU frames. Individual frames may exceed 16.67 ms; other hardware/drivers require verification.
- User deployed the service at lastpocket.quietbytehq.uk before any public hostname request. Scripted live submission appeared and was removed through private admin. A separate actual game-code test submitted a simulated completed tournament: public score, champion badge and stored complete-run category were confirmed, then removed. Board confirmed empty afterwards. Keys were not printed; no other player entries were removed.
- Some Dummy-audio/headless exits emit ObjectDB/resource reference warnings without assertion failures. Normal playback/mute checks passed previously; original audio is unchanged.
- The trophy handover was revised twice after user review. The selected final art has the hero supporting the trophy base instead of holding the left handle.
- Source/original generated art: Apache-2.0. Fonts/engine/music retain NOTICE terms. The selected app icon is unchanged.

## Limits

Scores and World Champion claims are self-reported, not verified. Open source and a public submission endpoint allow made-up scores and name impersonation. Validation, rate limiting and moderation deter junk, not determined cheating. No extra play-time or completion-versus-score check was introduced. Manual saves stay local; the global service gets only chosen name, points, category and game version, after explicit confirmation.

The new local Snap is assembled with snap pack using the existing installed 0.6.1 runtime/support files and the freshly tested 0.7.0 game, updated metadata and network plug. This session cannot invoke Snapcraft's confined builder; the checked-in canonical recipe remains available via tools/build-snap.sh on a normal Snapcraft/LXD environment. Package/game hashes are compared before installation/publication. Installation and Store publication status are reported separately.

## AI game selection — 0.7.1

All nine competitive modes passed 103 focused assertions: mode startup, Amateur defaults, save/load of introductions and in-flight shots, actual AI plan execution, correct carom cue, rival advancement, legacy 8-ball restoration and exclusion of non-8-ball games from the existing global board. Native mouse playthrough passed 11 checks for the grid and launching 9-ball, snooker and three-cushion; the screen was visually inspected. The full source suite passed 19,731 assertions across 18 suites, with zero failures. These tests do not claim a full manual 48-rival playthrough in each game.

Practice remains solo. Championship saves retain the selected game; old saves default to 8-ball. Local record rows include the game type, while the existing public online board remains 8-ball only. No Worker redeployment is required.

The final 0.7.1 Linux export passed all 55 runtime checks. New 1080p averages: pool 59.69 fps, snooker 60.00 fps and GOAT AI 59.37 fps. The 0.7.1 local Snap is assembled from the installed runtime and this tested export, as described above; installation/publication require normal-terminal Snap commands because this session has NoNewPrivs set.

## Consistent arcade scale — 0.7.2

All 19 source suites passed (19,565 assertions, zero failures). New scale coverage includes all ten game types, matching projected ball diameter and cloth bounds, mesh/collision agreement, real collisions, and old/new save round trips. Old save geometry is carried through AI snapshots and subsequent saves; new frames use the common arcade dimensions. The snooker triangle and pink spot were repositioned to keep the enlarged balls clear.

The compiled Linux export passed 81 runtime checks at 1920×1080 on Mesa Intel RPL-P, Performance preset, full render scale, with real offscreen GPU draws. Average pool 59.89 fps, snooker 59.80 fps, carom 60.00 fps, GOAT AI 59.81 fps. Some individual frames exceed 16.67 ms; these averages are not a guarantee for other hardware. Four pocketless tier plates were generated with built-in image_gen; prompts and licence are recorded in docs/carom-art-prompts.json and NOTICE. Rendered snooker and carom screens were visually inspected. No Worker changes or deployment are required.

The Linux build is updated locally. Snap installation and Store upload require normal-terminal commands because this agent process cannot acquire the privileges required by Snap/sudo. The new Snap uses the installed runtime/support files and the tested 0.7.2 executable, with metadata updated from the canonical recipe.

## Windows x86-64 release — 21 November 2026

The Windows export was built from the same 0.7.2 game source and packaged with audio, controls, font/engine/media licence notices and a Windows player guide. ZIP integrity passed locally. Native GitHub Windows run 44930600642 passed all 19 source suites, verified the published ZIP SHA-256, extracted it and started the actual TheLastPocket.exe in headless mode for 120 iterations with exit code zero and no missing-resource/script errors. This is not a manual Windows GPU, audio-device, gamepad or performance test. The earlier 1080p FPS measurements are Linux measurements. Windows export support and verification workflows are now checked in.

## Browser, labels and staged portrait refresh — 0.8.0

The Global Top 100 button now opens Linux's desktop OpenURI portal asynchronously, including Snap-hosted default browsers, with a native handler fallback. Windows retains its default-browser handler. The load action and picker heading read Load Saved Game throughout. Real Linux frontend clicks passed 15 checks; the actual Brave default-browser process opened the scoreboard URL. Source checks passed 22 suites / 19,873 assertions, including ten browser-routing checks. The rebuilt Linux export passed all 81 GPU/runtime checks at 1080p: pool 59.64, snooker 59.34, carom 60.00 and GOAT AI 59.48 FPS averages on Intel RPL-P, Performance preset.

Twenty-four Amateur/GOAT rivals now have revised facial anatomy plus matching victory and defeat atlases. The Professional/Master refresh and title group picture are unfinished because image generation reached its usage limit. Their existing art remains in use. The new Master introduction candidate is held locally until its matching expressions are available. Designs, prompts and completion status are recorded in docs/rival-face-designs.json and docs/rival-face-refresh-prompts.json.

LAN's native Windows and Linux automated verification is recorded in docs/LAN_VALIDATION.md. Physical two-PC, mixed-OS, office-VLAN, physical-controller and confined-Snap picker/browser checks remain pending. The known nonfatal Godot signal-disconnect teardown warning remains documented. These limitations are not represented as completed tests.

## Portrait card blending — 0.8.1 (local, not yet published)

Introduction and result cards use non-destructive presentation masks plus feathered edges and a soft lower fade. Edge-connected opaque backdrops and enclosed neutral checkerboard gaps are removed while printed ink protects faces, hair, glasses and light clothing. The original portrait PNGs are unchanged. A compressed resource bank contains all 144 expression masks, prepared before export and reused at runtime so mask generation does not run every frame or during normal card changes. Source-image fingerprints and the mask revision invalidate stale masks in development. Both build scripts regenerate the bank when needed.

All 48 introductions and all 96 outcome portraits were rendered in the native gallery for inspection. Targeted tests cover checkerboard removal, white hair with a contour gap, cream clothing, thin cues, cache reuse, unchanged source pixels and the prepared-mask path. See build/lan-validation/portrait-blend-*.log and qa/portrait-blend-*.png locally. Publication is intentionally held for user review. The remaining 24 face redesigns and group-title redraw remain a separate, unfinished artwork task.

## LAN guest aim lock — 0.8.2

In LAN play the joining player's game mirrored the host's locked cue but never cleared that lock when the table passed to the guest, so the guest's cue ignored the mouse and the first click fired at once, before aim or power could be set. The guest now clears the aim lock and spin whenever a new turn becomes theirs, matching what the host already did after every shot.

tests/test_lan_guest_turn.gd plays a host turn followed by guest turns through the real snapshot and mouse-input paths. It failed 9 of 14 checks on 0.8.1 and passes on 0.8.2. The existing two-process LAN checks did not detect this fault. A physical two-PC confirmation of the fix is still pending.
