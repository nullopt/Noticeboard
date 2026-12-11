![Noticeboard: host a boss group, every applicant checked for you](listing/banner.png)

# Noticeboard - Grouping Reimagined

A RuneScape 3 plugin for forming boss groups. A host pins a notice with the requirements they want,
other players see at a glance whether they qualify, and a party forms.

## Install

Noticeboard needs the PrettyUI plugin for its windows. Install both from the plugin browser in the
RuneScape client, then open Noticeboard from its ribbon icon. The first time, it shows what it reads and
sends and waits for you to accept.

## How it works

1. **A host pins a notice.** Boss, mode, purpose, group size, roles, world, start time, loot rule and
   requirements, all picked from lists.
2. **Players browse the board.** Each notice shows "You qualify" or what is missing, checked against the
   player's own character by their own plugin.
3. **Anyone can apply.** Requirements advise, they never block. The host sees what each applicant
   meets and misses, and by how much.
4. **The host accepts a party.** Members coordinate with one-click preset messages ("Ready", "Hop to
   world 84", "Join my friends chat"), then meet up in game.

## What it checks

| Requirement | Example |
|---|---|
| Level | Necromancy at least 99 |
| Kill count | Amascut kills at least 25 |
| Best time | Under 6:00 |
| Combat achievement points | At least 1,500 |

A check is made by the applicant's plugin, so it is a strong hint, not proof. What an applicant is wearing
and carrying is not checked: if they choose to share it, the host sees it and judges it by eye.

## What it does not do

- **No actions in game.** It never invites, hops world, joins a friends chat or readies anyone. You do
  those yourself.
- **No typed text between players.** Preset messages only.
- **No ratings or reports about other players.**
- **Nothing during a fight** beyond its ordinary alerts.

## Your data

Noticeboard finds groups through its own server, noticeboard.nullopt.com, which is in the UK and is reached
through Cloudflare (USA). The plugin shows a sharing screen first and sends nothing until you accept. The full
privacy notice is at noticeboard.nullopt.com/privacy (type it into a browser; the plugin cannot open one).

**Read from your game:** your display name and skill levels; your kill count and best kill time at each boss
and your combat achievement points; what you are wearing and carrying, at the moment you apply to a group; and
the world you are on, to fill in the form when you post a notice and to show your group. It never reads
anything about another player from the game.

**Sent to the server:**

- Your display name, so hosts and group members can see who you are.
- A notice you post is public: anyone, with or without the plugin, can see it with your name and world.
- The world you are on, while you host a notice or are in a group, so the group can see who has hopped.
- The notices you post and the preset messages you send.
- When you apply to a group: the levels that notice asks for, and what you leave ticked on the sharing
  screen. A kill count, a best time or your points go only when that notice asks for them.

Your levels are also checked against the public hiscores. A host you apply to sees what you sent. The server
keeps an ended notice, application or group for 15 minutes, then removes it.

**Kept on your computer:** the key and player ID the server gave you, your settings, which version of the sharing
screen you accepted, and your display name, which tells your characters' records apart. The plugin also keeps a log
of its own errors (at most 200 lines) in the client's plugin database. The log is never sent anywhere.

**Control:** you can change what is shared in the plugin's settings. "Delete everything stored about me" there
removes your notice, applications and group from the server and everything listed above from your computer.
It deletes on the server whenever the plugin has your key.

**When data leaves:** only while the main window is open, apart from that delete, which can be sent from
Settings when the window is closed. Closing the window cancels any request still waiting, and its answer is ignored.

## Development

The plugin is the `src/` folder. Tests run on Lua 5.1 from the repository root:

    lua tests/run.lua
    lua tests/run.lua test_check

The second form runs one test file. `tests/` holds the tests. `tools/` holds the scripts that make the plugin's
assets and data:

- `make-boss-icons.py` and `make-board-art.py` make the pictures in `src/resources/`.
- `make-achievements.py` writes `src/data/achievements.lua` from the rows the plugin in `tools/cheevo-probe/`
  saves on the Beta client; that probe is a developer tool and not part of the plugin.
- `read-report.py` prints a report a plugin saved to the client's plugin database.
- `export-data.lua` writes the plugin's fixed lists as JSON for the server.

## Credits

- The boss pictures are cut from the boss renders on the RuneScape Wiki (https://runescape.wiki/w/Bosses).
- The world list comes from the RuneScape Wiki's list of world servers (https://runescape.wiki/w/Server),
  with the Beta client's worlds 203 to 205 added from its own list.

---

Noticeboard is a fan-made plugin. It is not affiliated with or endorsed by Jagex.
