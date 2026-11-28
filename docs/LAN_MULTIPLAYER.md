# LAN multiplayer

The LAN expansion uses the existing table, physics and club rules. Two computers
play without an internet connection, account or dedicated server. One player
hosts; the other joins. Use the same game version on both computers.

## Profiles

On first entry, choose a nickname of 1–18 visible characters and a portrait.
Twelve original portraits are included: seven men and five women. The additional
portraits include two women wearing hijabs and two men in Muslim attire.
Edit Profile changes the saved nickname or portrait later. For same-PC play,
player two chooses a match name and a built-in portrait without creating a
separate saved profile.

Upload Custom Picture accepts PNG and JPEG files up to 5 MB and 4096 × 4096.
The game crops a square copy and reduces it to 256 × 256, with compressed image
data capped at 64 KiB. The original image is unchanged. Switching to a built-in
portrait retains the processed photo so Use My Photo can select it again.

Profiles are kept under `user://profile/`, separately from settings, scores and
manual tournament saves. Hosting advertises the host nickname and a small
portrait preview to nearby LAN players. Connected players exchange processed
portrait bytes or a built-in portrait ID, never original paths or photographs'
metadata. Profiles and pictures are not sent to the global scoreboard.

## Host and join

1. Choose Play On LAN. Set a session name and choose Host Game.
2. On the second computer, choose Play On LAN and select the discovered table.
   Join IP connects to the selected address; double-clicking a discovered table
   also connects. Refresh repeats discovery.
3. If discovery is unavailable, type the host's local IPv4 address and game port.
   The host screen lists local addresses. Select the LAN address reachable from
   the other computer, not a VPN or container address.
4. The host selects one of the nine competitive games. The guest may choose a
   proposal and press Suggest Game; only the host can accept it.
5. Both players select Ready. The host starts the match. Changing the game
   resets both ready states; readiness messages also carry a selection revision
   so old confirmations cannot apply after the host changes away and back.

Practice remains solo. Local Versus and the AI championship are independent of
LAN. There is no LAN contribution to championship points, local Top Ten or the
AI championship global board, and no automatic LAN game saves.

## Playing and pausing

Use the existing mouse, keyboard or mapped-gamepad controls. Only the active
player can place the cue ball, call a ball/pocket, nominate a colour or shoot.
The inactive player sees the active player's aim, power, spin and placement
preview. The host validates commands and runs the original simulation/referee.

Either player can pause both computers. Both must confirm Resume. Music, sound
and graphics controls remain local to each computer. A finished frame displays
both profiles and its winner. Both players can agree to return to the lobby for
another match.

If the guest disconnects, the host freezes the exact frame in memory for one
minute and can end the session sooner. The original guest can reconnect using
Reconnect while its game process retains the temporary session credential.
Both players confirm Resume after reconnection. Closing and restarting the guest
application discards that credential; there is no disk-based LAN recovery or
host migration. Losing the host stops guest gameplay and returns to LAN entry.
After an intentional host exit, use Back to return to the main menu.

## Ports and firewall

Defaults, both configurable and remembered locally:

| Purpose | Protocol | Default destination port |
| --- | --- | --- |
| ENet match connection | UDP | 28772 |
| Discovery queries and advertisements | UDP | 28773 |

The host listens for the match and discovery. Clients use ephemeral local UDP
ports for connections and discovery replies. Stateful firewalls must permit
return traffic. Changing ports on one side requires matching them on the other.
Discovery failure does not prevent manual IP connection.

On Windows, allow the game on the appropriate trusted Private/Domain network in
Windows Firewall. On Linux, permit the configured UDP ports from the relevant
LAN subnets. For example, an administrator using UFW could allow only their
actual LAN CIDR rather than opening the game to every source:

```sh
sudo ufw allow from YOUR_LAN_CIDR to any port 28772 proto udp
sudo ufw allow from YOUR_LAN_CIDR to any port 28773 proto udp
```

These are examples; substitute the actual CIDR and chosen ports. The game does
not change firewall rules or router configuration. No port forwarding is needed
for ordinary LAN play. Snap packaging declares `network` and `network-bind`;
the latter permits host/listening sockets.

## VLANs and network interfaces

Automatic discovery uses bounded UDP queries/broadcasts and unicast replies.
Clients also send queries from available IPv4 interfaces, up to eight, to avoid
relying solely on a default route when a VPN or multiple adapters are present.
Sessions expire from the list after a few seconds without a reply.

Broadcasts normally stay within their broadcast domain. Across routed VLANs,
use manual IPv4 and the host's configured game port. Network routing and ACLs
must allow the ENet UDP flow and return traffic. Discovery forwarding is not
required and no relay service is used. Wi-Fi client isolation can block even
same-subnet peers; guest networks may need administrator changes.

A timeout cannot establish whether the cause is an offline host, full session,
wrong address/port, routing policy or firewall. The UI lists those checks rather
than claiming a specific cause it cannot detect. Incompatible builds, an
occupied seat and invalid profiles have explicit rejection messages when the
host can be reached.

## Architecture

- `scripts/player_profile.gd`: nickname/image validation, processed photos,
  local persistence and self-contained profile payloads.
- `scripts/profile_ui.gd`: creation/editing and native FileDialog selection.
- `scripts/lan/discovery.gd`: bounded discovery packets and portrait previews.
- `scripts/lan/session.gd`: ENet lifetime, one admitted guest, handshake, lobby,
  readiness revisions, commands, pause votes and reconnect reservation.
- `scripts/lan/commands.gd`: host-only input adapter to existing rules/physics.
- `scripts/lan/sync.gd`: validated full states, compact rolling packets and
  guest visual interpolation.
- `scripts/lan/ui.gd`: club-style entry, lobby, pause and result screens.

The host retains the existing 120 Hz game tick and 240 Hz collision substeps.
The guest never independently resolves physics, fouls or scores. Reliable state
messages establish the initial frame, shot start/end, turns, pauses and results.
Rolling updates run at 20 Hz with float32 positions, velocities, rotations and
spin. Even the 22-ball snooker update fits within 1200 bytes. Guest display
interpolates approximately 100 ms behind incoming states, snapping authoritative
placement, pot and respot transitions instead of inventing collisions.

Reliable input includes a frame epoch, turn revision and monotonically
increasing action number. Old frames, stale turns, inactive players, duplicate
commands, invalid values and illegal placements/calls are rejected. High-level
object decoding and peer-to-peer server relaying are disabled. Keepalives use
reliable delivery separate from frequent view and ball updates. A temporary
transport slot permits a clear Full response, but never admits a third player.

The host is trusted: this is not cheat-proof against a modified hosting game.
LAN play is intended for a trusted local network and is not an internet service.

## Global board

Global Top 100 opens exactly `https://lastpocket.quietbytehq.uk` through the
system default browser using `OS.shell_open()`. Failure displays the address for
manual opening. The local Top Ten remains inside the game. Existing optional
AI-score submission and local-only consent are preserved.

## Verification commands

```sh
tools/test.sh
GODOT=godot python3 tools/test-lan.py
GODOT=godot python3 tools/test-lan-connections.py
```

The networking scripts launch independent processes using loopback sockets.
They do not substitute for real two-computer, cross-platform or VLAN testing.
See `LAN_VALIDATION.md` for the measured scope and outstanding checks.
