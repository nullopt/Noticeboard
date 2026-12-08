![Noticeboard: post your boss group, requirements checked for you](listing/banner.png)

# Noticeboard - Grouping Reimagined

A RuneScape 3 plugin for forming boss groups. A host pins a notice with the requirements they want,
other players see at a glance whether they qualify, and a party forms.

> **Status: design stage.** There is no plugin code in this repository yet, so there is nothing to
> install.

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
| Gear | Shown to the host, who judges it by eye |

A check is made by the applicant's plugin, so it is a strong hint, not proof.

## What it does not do

- **No actions in game.** It never invites, hops world, joins a friends chat or readies anyone. You do
  those yourself.
- **No typed text between players.** Preset messages only.
- **No ratings or reports about other players.**
- **Nothing during a fight** beyond its ordinary alerts.

## Your data

Noticeboard talks to its own server so that notices and applications can be shared between players.
Stats and gear are sent only when you apply to a group, and only the kinds you have agreed to share.
The plugin shows its sharing screen and waits for you to accept before it sends anything.

---

Noticeboard is a fan-made plugin. It is not affiliated with or endorsed by Jagex.
