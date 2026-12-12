<img src="media/logo.png" alt="Hic Sunt Dracones logo" width="160" align="right">

# Hic Sunt Dracones

*Here be dragons.* Hic Sunt Dracones adds a toggleable grid to the world map in WoW Forever that shows the level of
the mobs in each part of a zone, colored by how dangerous they are for you.

![Hic Sunt Dracones on the Azshara map](media/preview.png)

## Features

- **Mob level grid:** every square on a zone or dungeon map shows the level range of the hostile mobs that spawn or
  patrol there. A `+` after the level marks elites.
- **Colored for you:** red (5+ levels above you), orange (+3, +4), yellow (within 2 levels), green (easy, still
  gives XP) and gray (no XP, drawn faint). Colors follow you as you level up. A square takes the color of most of
  its mobs (by spawn count), and rares don't count, so one tough mob doesn't paint a whole area red.
- **Tooltips:** hover a square to see the mobs in it, highest level first, with their levels, Elite / Rare / Boss
  tags and how many spawn there.
- Pans and zooms with the map, sits below the map's icons, and never blocks clicks.
- Dragon button in the bottom-left corner of the map: left-click shows or hides the grid, right-click changes its
  size.

## Requirements

[Questie](https://www.curseforge.com/wow/addons/questie) (with QuestieDB). Hic Sunt Dracones reads Questie's NPC
spawn data and starts once Questie has finished loading. It takes a few seconds after login to read every mob;
the button's tooltip shows the progress.

## Commands

| Command | What it does |
|---|---|
| `/hsd` | Show or hide the grid |
| `/hsd size <n>` | Squares across the map (6-60, default 24) |
| `/hsd alpha <0-1>` | Opacity of the squares |
| `/hsd labels` | Show or hide the level text |
| `/hsd rebuild` | Read the mob data again |

## License

MIT. See [LICENSE](LICENSE).
