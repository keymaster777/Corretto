## Notes
Corretto records sessions: a background logger (`corretto_logger.sh`) samples the battery, power draw, CPU, temperature and memory, and keeps running after you quit Corretto. Open Corretto again later to see what it collected. The first launch starts a session; after that, start one with New Session in the sidebar.

In the sidebar:
- Probe every: how often the logger takes a sample, 3 to 60 seconds (15 by default).
- Session length: 30 minutes to 8 hours (1 hour by default), or until the device powers off.
- Viewing session: which saved session the pages show, named by when it started. While it shows the session being recorded, the time it has left is shown above it.
- Page: Overview, Battery, Power, CPU, Thermal or Memory.
- New Session / Stop Session: starts a session, or ends the one being recorded.
- Quit: closes Corretto (the session keeps recording).

Changing the probe interval or length also applies to the session being recorded. Corretto keeps the last 5 sessions; starting another replaces the oldest. Time Corretto itself is open is shown on the graphs but left out of the averages.

## Controls
| Button | Action |
|--|--|
|D-pad / stick up / down|Move through the sidebar|
|D-pad / stick left / right|Change the selected option|
|A / Start|Press the selected button|
|L1 / R1 (or L2 / R2)|Change page (as the Page option does)|
|Select + Start|Quit (gptokeyb hotkey)|
