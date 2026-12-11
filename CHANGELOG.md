# Changelog

All notable changes to this project are documented here.

## Unreleased

## 0.2.0 - 2026-12-11

- Linux: the installer now also sets up the Discord report relay and the website stats export as services (`crisp-reports@NAME`, `crisp-stats@NAME`) that start with the server and restart on their own. New option `--stats-repo OWNER/NAME` publishes stats.json to GitHub; secrets go in `/etc/crisp-jailbreak/`.
- Linux: plugins now compile on x86_64 servers too (no box64 needed there).

## 0.1.1 - 2026-12-07

- When the server is still running, the installer now says to stop it with `server\stop-server.cmd` (closing the window no longer stops it for good once srcds-arm's watchdog runs).

## 0.1.0 - 2026-12-06

- First version as its own repository. Crisp Jailbreak used to live inside srcds-arm as its jailbreak example; it is now an add-on you install on top of a srcds-arm server (`install.ps1` on Windows, `install.sh` on Linux). Your reports, CT bans, stats and settings stay where they are.
- SM_Hosties v2.2.0, jailbreak server settings and a map cycle built from the maps actually on the server.
- Warden (`!w`) with an entrance (gold screen flash, thunder, "NEW WARDEN" title), a gold glow above their head, a gold floor light and a gold tint. Admins can set or remove the warden (`sm_sw`, `sm_rw`). Other plugins can ask who the warden is (`JB_GetWarden`, `JB_OnWardenSet`).
- Warden laser that everyone sees: a white-hot beam inside a colored glow that glides smoothly (hold E; updated every server tick), three styles (Energy, Lightning, Plasma), a glowing impact with sparks that lights up the surface it hits, and an energy hum, bright painted lines that fade out smoothly 4 seconds after they are drawn (circles too) or stay with "Keep drawings", undo and clear that take effect within a second, a short menu, colored circles to send prisoners to, 10 colors including a smooth rainbow, and a deputy pointer. Drawings do not flicker: in a load test with 150 kept pieces, 10 circles and the pointer, 0 pieces went dark, with no measurable change in server CPU or frame rate.
- Map vote: near the end of each map, players pick the next one from up to 10 choices (nominations, random maps, "Extend this map") with a live vote count on the right of the screen. `!nominate`, `!revote`, and admin commands to start or cancel it.
- Rock the vote: `!rtv` (or `rtv` in chat) asks for a new map. Once more than half of the players asked, the map vote opens right away (without "Extend") and the winning map loads at the end of the round, so nobody loses a round halfway. A box on the right shows how many asked. It opens 2 minutes into a map, passes once per map, and goes straight to the next map if the end-of-map vote already picked one. Tested live with bots: refused during the first 2 minutes, a repeat `!rtv` did not count twice, 2 of 5 did not pass, and when 2 players who had not asked left it passed (2 of 3), the vote had no "Extend", and the map changed 4 seconds after the round ended (or after the time cap when the round did not end).
- Reports: `!report` points players to Discord first, then takes three key presses (who, why, done). Players who just hurt or killed you are listed first, and players who left in the last 10 minutes can still be reported. Each report gets evidence automatically: map, round, both players' teams, alive and rebel status, and the last 30 seconds of damage and kills between them, with rebel status at the moment of each hit. One report per player every 2 minutes, no repeat reports of the same player in a round.
- Admins get a chat alert and a beep, and `!reports` to Slay, CT ban, Kick, Ban (also players who already left) or Dismiss. The reporter is told what was done.
- Reports and admin actions are posted to a Discord channel through a webhook, by a small relay that starts with the server. The webhook link stays in a file on your PC, is never shown or logged, and player text cannot ping anyone. Nothing is lost while Discord is down and nothing is posted twice.
- CT bans: `sm_ctban`, `sm_unctban`, `sm_ctbans` and `!ctbanned`. Banned players are moved to the prisoners, also when they rejoin, and bans survive restarts.
- Last guard rule: when only one guard is left alive, every prisoner becomes a rebel and the last guard gets a small boost (25 extra health up to 125, 8% more speed), with a red flash, an alarm and a "LAST GUARD" title. Once per round, only in rounds that had at least 2 guards and with at least 2 prisoners alive. Tested with bots: it started on exactly the death that left one guard, marked 4 of 4 prisoners as rebels, and the boost was gone the next round.
- Adrenaline rush for the last guard: 12 seconds at 20% more speed that eases back to the 8% boost, a heartbeat only they hear (100 beats a minute slowing to 60), a red screen pulse on every beat, a "ADRENALINE" title, and heavy breathing when it wears off. Stock game sounds, nothing to download. Measured live: speed 1.20 for the first 9 seconds, 1.15 and 1.11 while easing, 1.08 from 12 seconds; 15 heartbeats in 12 seconds; the rush stops at once if the guard dies, and speed is back to normal the next round. Played by a person on 2 maps (5 triggers).
- Stats: hours played, rounds, rounds as warden, rebels killed as a guard, guards killed as a prisoner, last requests won, and guard and prisoner wins per map. Only counted with at least 2 players on the teams, never for bots. `!stats` shows your own, `!hidestats` takes you off the public leaderboard. Tested with bots: a rebel kill counted, a kill of a prisoner who was not rebelling did not, and a round with too few players was not counted.
- `tools/stats_export.py` writes a `stats.json` for a server website (live status, five top-10 leaderboards, wins per map, totals) from the stats database, read-only. It can also publish the file to a GitHub Pages repository through the GitHub API (when the stats changed, at most every 10 minutes, and at least every 15 minutes), with the token kept in a file and never shown. `-StatsRepo` on the Windows installer turns publishing on.
- The map cycle lists 18 jailbreak maps; the installer keeps only the ones on your server and leaves stock maps like de_dust2 out. All 18, each one loaded on a real server (all 18 loaded, 2 seconds per map change).
- Tests: 36 for the Discord relay and the stats export, runnable on any OS.
