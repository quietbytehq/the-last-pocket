# LAN preview verification

This is a LAN expansion preview for two-computer and office VLAN acceptance
testing. Real two-computer, Linux-to-Windows and routed-VLAN verification remain
pending. Automated local processes are not described as a physical LAN test.

Implemented: twelve built-in player avatars, custom-picture processing and
persistent profiles; host/join/discovery/manual IP; two-player lobby with host
selection, guest suggestions, readiness revisions; existing host-authoritative
physics/rules in all nine competitive modes; input validation and guest visual
interpolation; shared pause/resume voting and one-minute guest reconnection;
separate LAN results; default-browser global-board link and error feedback.

Initial checks passed 116 independent-peer assertions across all nine modes and
21 independent-process connection assertions. Mode scenarios execute real host
and guest shots, observe ball motion, replicate turn/foul information, and use
controlled host referee fixtures for final winning conditions. They do not
claim nine full manually played frames. The connection tests cover incompatible
versions, malformed profiles, a third player, guest lobby departure, a reserved
seat, timeout feedback, cleanup and an unchanged pre-existing tournament save.
Reconnection expiry is tested by advancing the host test deadline; it is not a
claim of repeatedly waiting a full minute in every test. Successful reconnection
is exercised with the real temporary credential.

The native Linux frontend playthrough passed 11 checks for first-profile entry,
twelve portrait choices, selecting a new hijab portrait, saving and restoring,
cancelling edits, the LAN entry screen, browser URL/error dispatch and retained
local gameplay. Rendered screens were visually inspected. The automated browser
check injects the opener callback; it does not prove a visible Windows browser
opened. Custom photo validation is exercised through the real image-processing
code; choosing a file through each operating system's native portal/dialog still
requires manual testing, especially inside the strict Snap.

Existing Linux 1080p FPS measurements belong to version 0.7.2. New packaged
performance and export checks are recorded below after they finish. Some
headless test exits retain the previously documented ObjectDB/audio references;
these warnings are kept in logs and are not counted as clean resource teardown.

Before stable publication, test two actual computers on the same LAN, then a
Linux/Windows pairing, both hosting directions, native photo selection, audio,
controllers, pause during a moving shot and reconnection. In the office test
manual IP across routed VLANs with appropriate UDP ACLs; discovery is expected
to remain within broadcast domains unless the network explicitly forwards it.

## Final local results

The final source run passed all 21 suites: 19,863 assertions, zero failures. The
independent-peer run passed 116 assertions across all nine competitive modes.
The connection edge-case run passed 21 assertions after fixing a stale delayed
disconnect and clamping the displayed reconnect timer to its 60-second maximum.
The exported Linux executable passed 12 additional independent-process checks,
including host/guest shots and matching final authoritative positions and turn.
Some exported LAN-test exits emit a Godot tree-exited signal cleanup warning;
processes exit successfully and socket cleanup/port-reuse tests pass. This is
recorded as a remaining engine teardown warning, not a clean-log claim.

The 0.8.0 Linux export passed all 81 embedded runtime checks at 1920 × 1080
on Mesa Intel RPL-P, Performance preset, full render scale. Average pool
59.67 FPS, snooker 59.23 FPS, carom 60.04 FPS and GOAT AI 59.40 FPS. These
are Linux offscreen real-GPU measurements, not Windows or physical LAN FPS
claims. Individual frames exceed 16.67 ms; other hardware still needs testing.
The final native frontend playthrough again passed all 11 checks.

## Native Windows verification

GitHub Windows run 46089537372 passed the same 21 source suites (19,863
assertions), checksum verification and startup of the downloaded Windows ZIP,
12 LAN assertions using two instances of that actual Windows executable,
116 independent-peer assertions across all nine modes, and 21 connection
edge assertions. Linux GitHub runs 46089450345 and 46089437551 also passed.
These are independent-process tests on each operating system, not a physical
Linux-to-Windows network pairing or a routed-VLAN test.

Windows results: https://github.com/quietbytehq/the-last-pocket/actions/runs/46089537372
Linux results: https://github.com/quietbytehq/the-last-pocket/actions/runs/46089450345
The 0.8.0 RC1 prerelease is available on its separate feature branch; main and
the stable 0.7.2 release/Snap remain unchanged pending hardware acceptance.
