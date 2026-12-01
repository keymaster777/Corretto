## Notes
Corretto records sessions: a background logger (`corretto_logger.sh`) samples the battery, power draw, CPU, GPU, temperature and memory, and keeps running after you quit Corretto. Open Corretto again later to see what it collected. Nothing records until you start a session with New Session in the sidebar.

In the sidebar:
- Probe every: how often the logger takes a sample, 3 to 60 seconds (15 by default). Press it to step to the next choice.
- Session length: 30 minutes to 8 hours (1 hour by default), or until the device powers off. Press it to step to the next choice.
- Current page (on a session's pages): Battery, Power, CPU, GPU (where the device reports it), Thermal or Memory. Press it to step to the next page, or use L1 / R1.
- New Session / Stop Session: starts a session (you name it first), or ends the one being recorded.
- Quit: closes Corretto (the session keeps recording).

Home shows live readings and the saved sessions, with a blinking red light on the one being recorded: Show one to view its pages, or Delete it (press twice). A session's pages have a header naming it, with how long it ran and whether it's recording. B on a session's pages goes back Home, to view another.

Select on a session's pages opens Compare with: pick up to two other sessions to draw their graphs over this one's (the first in white, the second in pink), or Save Report. Sessions are kept until you delete them.

Save Report writes the viewed session's pages, stacked into one image, to `reports/`. While comparing, each compared session's stats follow.

Changing the probe interval or length also applies to the session being recorded. Time Corretto itself is open is shown on the graphs but left out of the averages.

## Controls
| Button | Action |
|--|--|
|D-pad / stick|Move between buttons|
|A / Start|Press the selected button|
|B|Close the keyboard or session list, or go back Home from a session's pages|
|L1 / R1 (or L2 / R2)|Change page (on a session's pages)|
|Select|Compare with another session, or save a report (on a session's pages)|
|Select + Start|Quit|
