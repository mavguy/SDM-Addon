# Credits

SDM's own code is MIT-licensed. It builds on, and in places adapts, these open-source projects:

| Project | Author | License | Used for |
|---|---|---|---|
| [LibGuildSync](https://github.com/Nedyar/LibGuildSync) 0.3.0 | Nedyar | MIT | Shipped unchanged as its own addon folder: guild sync, roster, saved records. |
| [Guild Professions & Recipes](https://github.com/Nedyar/GuildProfessionsRecipes) | Nedyar | MIT | Adapted: the recipe scanner in `Crafters.lua` (its Scanner.lua), the SDM button in the game's guild window (`UI/GuildWindow.lua`, from its GuildTab.lua, sharing its `GuildWindowAddonPanels` list) and the columns in the game's roster (`UI/RosterColumns.lua`, from its RosterColumn.lua). |
| [Guild Together Forever](https://github.com/Vaderstrom/GuildTogetherForever) | Vaderstrom | MIT | How `Calendar.lua` makes guild sign-up events and reads them (realm time, the calendar switch on Forever, changes only from a click). |
| [Guildon](https://github.com/WoW-Forever-Addons/guildon) | WoW-Forever-Addons | MIT | The design of sending map positions only while someone is watching. |
| [HereBeDragons](https://github.com/Nevcairiel/HereBeDragons) 2.18 | Nevcairiel | BSD (per its TOC) | Map and minimap pins (`SDM/Libs/HereBeDragons`, unchanged). |
| [Ace3](https://github.com/WoWUIDev/Ace3): LibStub, CallbackHandler-1.0 | Ace3 Development Team | BSD | Library loading for HereBeDragons (`SDM/Libs`, unchanged; see `SDM/Libs/LICENSE-Ace3.txt`). |
| [OpenMap](https://github.com/openmap-world/openmap) | OpenMap contributors | MIT | Not bundled: SDM uses its public `OpenMapAPI` when it's installed. Adapted: how a guild member's dot is drawn on the map (`Map.lua`, from its Map/Friends.lua and Map/Stitch.lua), and WoW: Forever's dungeon, raid and encounter names in `Dungeons.lua` (from its Data/Forever/Places.lua). |

Ideas, not code, came from GuildHub (GPL) and GuildDB (no license stated; the sign-up window and
officer event edits), Boogies Guild Suite (no license stated; the character-sheet gear view and the
profile docked beside the member card), and The Gooner Journeys (with Boogies: the update reminder).

Polls (`Polls.lua`) were written for SDM after reading how other WoW: Forever guild addons do them. The
ideas, not the code: Guild Together Forever (MIT; a closing time, totals only, one vote per player with
alts counted as their main, and `!vote` by whisper for members without the addon), GuildDB and Guild
Hall (no license stated; a question with a handful of answers, officers close and remove, results
kept), Z-Guild Manager (changing or taking back a vote before the poll closes), GuildOS (MIT) and
TheGuild (its own license; a chat line for a new poll).

Artwork: the guild mascot are Sonic Death Monkey's own, from sdmguild.com. Inspired by the Monkey King (Sun Wukong) from the stage production Monkey: Journey to the West, designed by Jamie Hewlett. 

Going Bananas uses a Horde emblem supplied by the guild and a transparent adaptation of the supplied shield artwork. Its canyon scene was generated for SDM. The fruit, basket frame and game logic were created for the addon.

The Monkey Word board and Keg Wars illustrations were created for SDM with the help of image generation. The Keg Wars banners use the Horde emblem supplied by the guild. The game logic and duel system were written for SDM.

The Monkey Punching ring, banner and character poses were generated for SDM. The guild supplied the character reference for Violet Sorrengail. The stories, typing game and animation were written for SDM.

### Monkey Coin loot browser

SDM’s built-in raid index uses WoW item IDs, names, quality, equipment types and drop locations from the raid tables in ExehnTV’s [DungeonJournal 3.0.14](https://www.curseforge.com/wow/addons/dungeonjournal/files/10479924). [WoW Forever KB](https://github.com/gBlaku/wow-forever-kb) provided an independent name and quality check where its item list overlapped. The generator in `Tools/build-raid-index.py` organizes those game facts into SDM’s own index. DungeonJournal code, guide text and artwork are excluded. WoW provides the icons and tooltips.

[AtlasLootForever](https://www.curseforge.com/wow/addons/atlaslootforever) informed the raid and boss filters. [Core Loot Manager](https://www.curseforge.com/wow/addons/classic-loot-manager/files/4718992) informed drag-and-drop item selection.
