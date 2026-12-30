# Travel timers and Polestar

## Boat map coverage

Enable **Boat docks and shipping routes** on the Maps & Routes settings page.
Zone pins show where to board. Azeroth overview lines are schematic.

- Powderfuse Port, Riverglades (79.45, 52.71) <-> Steamwheedle Port, Tanaris (67.60, 23.15). The dock is on the coast, outside Gadgetzan.
- Stormwind Harbor <-> Auberdine and Auberdine <-> Rut'theran Village.
- Auberdine -> Menethil Harbor -> Southshore -> Auberdine (one loop).
- Menethil Harbor <-> Theramore, Ratchet <-> Booty Bay, and the Forgotten Coast <-> Feathermoon Stronghold.

The installed Polestar transport data lists the Steamwheedle/Powderfuse boat in
both directions. Polestar supplies the live countdown when available. Forever
QOL displays static dock and route markers. Zeppelin, airship and tram stops are
handled by Polestar and are outside the boat overlay. Map isolation mode disables
the Forever QOL overlays. Dock placement and live alerts need an in-game check.

## Flight timers

ForeverQOL 0.1.96 adds a compact flight countdown and progress bar. Exact learned
routes and reversed-route estimates use the character's existing flight records.
An unrecorded route uses Polestar Maps.FlightSeconds, resolved through its
TaxiNodeByName helper. Results are cached only while the taxi map is open.
If Polestar has no estimate, the panel shows elapsed time with "time unavailable".
Actual durations are recorded silently on landing; a time estimate
running out says "Landing soon" instead of showing a negative countdown.
There are no "learning" labels or learned-route chat announcements.
Drag the ForeverQOL panel to save a position. /fqol timers shows help.

With Polestar installed:
- Polestar continues to supply live boat/zeppelin/tram alerts, timing, sounds and
  all its own settings. ForeverQOL does not implement a second boat scheduler.
- A visible PolestarFlightTimer takes display priority; ForeverQOL continues to
  learn flight durations silently. Hiding/disabling Polestar's flight display
  allows ForeverQOL's flight panel to appear for the current recorded flight.
- Our route panel temporarily stacks below PolestarAlert, or PolestarFlightTimer.
  Our flight panel follows our route panel if both are visible. When the other
  panel goes away, each panel returns to its own original anchor.
- Integration only observes the two named, addon-owned frames and moves our own
  panels. It does not replace Polestar functions, access private schedule data,
  change saved settings, move Polestar frames, or suppress its alert sounds.
  If Polestar changes these frame names, automatic coordination needs updating.

The flight driver runs only between choosing a flight and landing/timeout.
Layout checks run at most four times a second, only while our travel panels are
visible. No route, map-pin, LFG, aura or transport-table scans are added.

Reference inspected: installed Polestar Maps/FlightTimer.lua and Nav/Alerts.lua.
Implementation here is independently authored; no Polestar code or schedule data
is bundled. Lua 5.1 mock checks cover countdown, unknown/late routes, display
handoff, learning, driver sleep, stacked anchors, restoration and dragging.
Actual flight/boat timing and screen layout still need an in-game check.

0.1.95: flight panel is 220 x 32 with separate single-line destination and
right-aligned clock, plus a 2px progress line. Town name is shortened before the
first comma; hover shows the full name and timing details. Known routes show
~M:SS remaining; an overrun shows Landing, and unknown routes show +M:SS elapsed.

0.1.96: larger 14px white labels and 12px padding. Settings > Flight offers
11-18px font sizes and a live preview; the bar scales from 230x33 to 300x40.
A display switch hides our bar while retaining silent calibration.
