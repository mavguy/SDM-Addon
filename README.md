# SDM: the Sonic Death Monkey guild addon

A custom guild addon for Sonic Death Monkey on World of Warcraft: Forever ([sdmguild.com](https://www.sdmguild.com)).

SDM only works for characters in **<Sonic Death Monkey>**. On a character in another guild, or in none, it stays
switched off: nothing is tracked, shared or shown, and `/sdm` says why.

**New in 1.0.0** · [Monkey Coin raid bidding](#monkey-coin-raids) is live. Open **Monkey Coins → Raid bidding** or type `/sdm dkp` to practice, browse loot and bid in guild raids.

## Install

SDM is two addon folders, and the game needs both:

| Folder | What it is |
|---|---|
| `SDM` | The Sonic Death Monkey addon |
| `LibGuildSync` | The sync library SDM runs on (MIT, by Nedyar, unchanged) |

### CurseForge

**https://www.curseforge.com/wow/addons/sdm-sonic-death-monkey**

SDM is unlisted on CurseForge, so it doesn't come up in a search there: use the link.

1. Click **Download** and unzip the file.
2. Copy the **`SDM`** and **`LibGuildSync`** folders from it into
   `World of Warcraft\_forever_\Interface\AddOns\` (make the `AddOns` folder if it isn't there).
3. Carry on from step 3 under "By hand" below.

### By hand

1. On this page, click **Code → Download ZIP**, then unzip it.
2. Open the unzipped folder (`SDM-Addon-main`). Copy the **`SDM`** and **`LibGuildSync`** folders into
   `World of Warcraft\_forever_\Interface\AddOns\` (make the `AddOns` folder if it isn't there).
3. Check the folders landed in the right place: you should have
   `...\AddOns\SDM\SDM.toc` and `...\AddOns\LibGuildSync\LibGuildSync.toc`,
   not `...\AddOns\SDM-Addon-main\SDM\...`.
4. Start the game. At character select, open **AddOns** and make sure **SDM** and **LibGuildSync** are ticked.
5. In game, type **`/sdm`** or click the tabard on the minimap.

### With PowerShell

This downloads the latest version and copies both folders into the game. If the game is installed
somewhere else, change the `$wow` line.

```powershell
$wow = "C:\Program Files (x86)\World of Warcraft\_forever_\Interface\AddOns"
$zip = "$env:TEMP\SDM-Addon.zip"
Invoke-WebRequest "https://github.com/mavguy/SDM-Addon/archive/refs/heads/main.zip" -OutFile $zip
Expand-Archive $zip "$env:TEMP\SDM-Addon" -Force
New-Item -ItemType Directory -Force $wow | Out-Null
foreach ($f in "SDM", "LibGuildSync") {
    Remove-Item "$wow\$f" -Recurse -Force -ErrorAction SilentlyContinue
    Copy-Item "$env:TEMP\SDM-Addon\SDM-Addon-main\$f" "$wow\$f" -Recurse
}
Get-ChildItem $wow -Directory | Where-Object Name -in "SDM", "LibGuildSync"
```

### Updating

Do the same again, replacing both folders, then `/reload` in game (or restart it). Your settings and
the guild's data are kept: they live in the game's `WTF` folder, not in the addon folders.
What changed in each version is in [CHANGELOG.md](CHANGELOG.md).

SDM checks versions shared by the guild. When an officer or at least two members report a newer
release, you get one chat line per session and an **Update available** button. Use `/sdm update`
for the download link. Officers can check **Roster → SDM out of date**.

Local previews report the last published version to the guild. Use `/sdm status` to see the build
you're running and, during a preview, the version your guild sees.

### Trouble?

- **SDM doesn't show in the AddOns list**: the folders are one level too deep (see step 3).
- **"Out of date" in the AddOns list**: tick **Load out of date AddOns**.
- **The rest of the guild doesn't show**: each member shares their own data, so guildmates appear as they
  install SDM and log in. `/sdm status` shows what has synced.
- **"SDM has been blocked from an action only available to the Blizzard UI"**: type `/reload` to clear it, then `/sdm blocked`. It shows what the game stopped and what led to it, in a box to copy: paste that on the guild Discord or to an officer.
- **Yell at Bezine**: when in doubt, yell at the flea bag.

## What's in it

| Tab | What it does |
|---|---|
| News | **Since last visit** shows what happened while you were away. See [Catching up](#catching-up). Guild news feed: officers' posts for everyone (pinned ones stay on top), their polls, level milestones (every 10th level: 10, 20, 30...), deaths, epics, the first time a member clears a dungeon or raid (the kill of its last boss, not every boss on the way), profession milestones and new members. Each member picks how each kind shows up for them (pop-up, chat line, feed only, hidden) and whether their own are shared. By default officers' posts pop up as a card, level milestones are a chat line, epics are feed only, and deaths aren't shared. Officers' posts can be made quiet but not hidden. Click a post to read it. Members' names in the feed, including whoever invited a new member, are links: click one to open their Roster profile. |
| Officer Board | **Officers only**: the last tab, shown to Officer+ ranks. Officers post here, and each post says who sees it: **Officers only** (on this board; new and edited posts pop up for officers) or **Everyone** (the post also goes to Guild News, where every member with SDM sees it in the News tab and gets it as a pop-up card or a chat line, their choice in Options; a member who was offline gets it at their next login). Officers also review the **Initiates**: each one's level, Age in days, who invited them and when they were last seen, sortable, for promotion. Posts for officers only aren't shown to Members, and no post is sent to the website, though, like all SDM data, they travel in the guild's hidden addon messages. |
| Roster | Every member with level, spec, guild rank and Age (days in the guild), sortable by column and filterable by name or note, rank, class, SDM installed or not, and online. Mains and alts are linked. Each profile shows talent points in each tree and the spec (Auto, or picked by tree name; druids pick Feral DPS or Feral Tank), professions, Notes and Monkey Coins, and a Gear view laid out like the character sheet (quality borders, and their 3D model while they're nearby). **Set as main** marks the character you're on as your main; the button then becomes **Link alts**, where you type an alt's name and the guild roster's matches drop down as you type (click one, or press Tab or Enter), like the mail window. A character in the Alt rank can't be a main: there the button reads **Pick main**, to say whose alt it is. Officers can link alts to anyone's main, and set the main of an Alt-rank character from its profile. |
| Events | Raids, dungeons and guild events with tank, healer and DPS slots, a waitlist that moves up on its own, attendance and reminders. The list, sign-up window and lineup show your position for your role. An event reminder tells you when you move off the waitlist while online. Creators and officers can use **Copy to next week** to make a fresh event. **Sign up** opens a small window: pick your role and Will attend or Maybe (your last role is remembered); after that the button reads **Change sign-up**, which can also remove it. **Edit** is for the event's creator and officers, and holds **Remove event**. A new event goes into the game's calendar by itself (one that missed it goes in the next time its creator saves it), and the creator's edits follow there. Removing an event deletes its calendar copy when your rank may delete guild events; otherwise the game won't allow it, and the copy is retitled "Cancelled: ..." instead (the game cuts calendar titles at 31 characters). If SDM cannot identify a calendar copy safely, it leaves it alone and shows **Check calendar**. Answers there and in SDM stay in step, and members without SDM who answer in the calendar show in the lineup. "Link in chat" posts a clickable event link. |
| Polls | The officers ask, the guild answers. Each poll has a question, two to seven answers and a closing time. Click an answer to vote; click it again to take your vote back, or another to change it, while the poll is open. Bars show how it stands, and hovering an answer shows who picked it (unless the poll is **totals only**). The tab counts the polls still waiting for your vote, and a new poll reaches you as a pop-up card or a chat line, your choice in Options. Officers get **New poll**, **Close now**, **Remove** and two guild chat buttons. See [Polls](#polls). |
| Crafters | What SDM can make: pick a crafting profession to see its recipes, or search (gathering professions show on profiles only). Each recipe's name is in its item's quality colour, with the level needed to use the item. The quality filter keeps only **Rare**, **Epic** or **Legendary** items, and **Usable** keeps only what the character you're on can use (its level, and the armour and weapons its class can wear and wield). Pick a recipe to see, on the right, what it takes (its materials, each with its tooltip) and who can make it, with their skill. Set **Qty** and click **Ask** to draft a request, or use the chat icon for a blank whisper. |
| Fresh Monkeys | Meet the Initiates who joined in the last two weeks and see who brought them in. Alts stay off this board. New members get shortcuts to their profile, events and crafters. Officers can track welcomes and week-one check-ins. Below the board are recruiter stats and a monthly Top 5. |
| Monkey Coins | Main and alt balances, officer adjustments, automatic raid earnings, private loot bids, reservations and searchable receipts. |
| Monkeying Around | Solve **Monkey Word**, merge fruit in **Going Bananas**, duel in **Keg Wars** or race the guild in **Monkey Punching**. See [Monkeying Around](#monkeying-around). |
| Options | Your own choices for news, times (server time or your own), the map, pop-ups and the website export. |

In the game's own guild window:
- **SDM button** under Blizzard's side tabs: opens the SDM window, like `/sdm`. It shares the tab list Guild Professions & Recipes uses, so their buttons stack instead of overlapping.
- **Roster columns** in the expanded roster: SDM installed (tick or cross), spec, Age and Monkey Coins.
- **SDM profile** docked beside the member card: spec and talents, gear, Notes, Age and Monkey Coins.

Elsewhere in the game:
- **Item tooltips** show which SDM members can craft the item.
- **Event links** in guild, party, raid and whisper chat open the event in SDM when clicked (members without SDM see plain text).

Also:
- **Run scout**: after a pug or a dungeon run, Members+ get a card of the unguilded players from the group, with Invite and Whisper buttons. WoW: Forever only takes a guild invite you type yourself, so Invite gives you the line to copy (`/ginvite Name`).
- **Inviter greeting** lets the person who invited a new member welcome them in guild chat with a click.
- **Notes** are the guild's own public notes: editing them in SDM changes the note in the game's guild window, and the other way round. The game allows 31 characters and needs the rank permission "Edit Public Note".
- **Age** comes from the guild event log and guild chat. Officers' addons share the join dates they know, so members who log in later see them too. Anyone whose join SDM never saw shows "-" until an officer sets the date by hand: on the member's Roster profile, click **[set date]** on the "Join date unknown" line (on the Officer Board, clicking an Initiate opens their profile). The profile line stays short ("Online · In SDM 30 days"): hover it for the date and who set it, and any officer can click it to change or clear the date. A date set by hand only fills in an unknown one: it changes Age, never recruit rewards.
- **Monkey dots**: guildmates on the world map and minimap as class-coloured dots (the same dots OpenMap uses for guild members), drawn with HereBeDragons so they also show on OpenMap and other map addons. Members without SDM show as zone badges. SDM leaves your party and raid members to the game's markers on both maps and skips them in zone counts. Their rally points stay visible. Alt+click the world map to set a rally point.

### Catching up

- **News.** After at least five minutes away, **Since last visit** lists new posts you can read, open polls, new or changed upcoming events, new Initiates and other activity in your feed. Click a category to open it. **Updates** filters the feed and **Done** hides the summary. Quick reloads and character changes keep the same summary. SDM needs one previous logout to know when you left.
- **Profession specializations** appear under each character's profession in their Roster profile and beside their skill in Crafters. SDM recognizes Dragonscale, Elemental and Tribal Leatherworking, Gnomish and Goblin Engineering, and Armorsmiths, Weaponsmiths and master weapon branches. Each character shares their own learned spells when they log in with this update. Earlier versions still share skill levels and recipes.
- **Crafters.** Pick a recipe, enter 1 to 999 items and click **Ask** next to an online crafter. You can edit the whisper before pressing Enter or cancel it with Escape. The materials list is for one craft.
- **Events.** A full role gets a numbered waitlist. The first person in line moves up when a spot opens. Turn on event reminders to hear when you get a spot while online. To repeat a run, its creator or an officer who can create events can click **Copy to next week**. Review the date, time, roles and details, then click **Create**. Everyone signs up again. Attendance and calendar replies stay with the original.
- **Fresh Monkeys.** New Initiates can start with **My profile**, **Find an event** or **Find a crafter**. Use **Welcome** or **Check in** to draft a personal whisper for an online recruit, even if they haven't installed SDM.
- **Officer follow-ups.** Click **Follow-ups** to see outstanding greetings. Click **Done** after making contact or **Undo** to put someone back on your list. After seven days a separate check-in becomes due. The checklist is private to your account. SDM stores completion times only and leaves sending the whisper to you.

### Polls

Officers post polls from the Polls tab: a question, two to seven answers, how long it stays open (a day to two weeks), whether members pick one answer or as many as they like, and whether everyone sees who voted for what or only the totals.

- **One vote each.** A main and its alts count once: vote from any of your characters, and the newest vote is the one that counts. You can change your vote or take it back until the poll closes.
- **It closes by itself** at its closing time. Any officer can close it early (the results stay) or remove it. A closed poll stays readable for 30 days unless removed. Each author can keep eight polls, including closed results. At the limit, choose which poll to remove before posting another.
- **Members without SDM can vote too.** The poll's author clicks **Announce in chat**: SDM says the question and its numbered answers in guild chat, and anyone can whisper the author `!vote 2` (or `!vote 1 3` where several answers are allowed). The whisper counts while the author is online; nothing is whispered back. **Results in chat** says how a poll stands or ended.
- **Totals only** keeps the names off the screen. It isn't a secret ballot: votes travel between addons like everything else SDM shares.
- Polls need SDM 0.5.6 or newer. Members on an older version don't see them, and aren't counted in "members have polls".
- A poll with seven answers needs SDM 0.5.9 or newer. Members on 0.5.6 to 0.5.8 don't see that poll (the others still work for them), and can vote in it by whisper.

### Monkeying Around

Open `/sdm games` and choose **Monkey Word**, **Going Bananas**, **Keg Wars** or **Monkey Punching**.

#### Monkey Word

Switch between **Daily**, **Weekly** and **Monthly** without losing your current guess.

- **The same word for everyone.** Each day the whole guild gets the same five-letter word. It changes at the realm's midnight.
- **Six tries.** Click the board or the gold field below it to type, or use the on-screen keyboard. Enter five letters and press Enter or click **Guess**. Green means the right spot, gold means the letter belongs elsewhere and grey means absent or already accounted for. Any five letters count.
- **One game per realm day.** You can type during the guild check at login. When **Guess** lights up, submit your first guess to start. Switch characters on that account to resume. A win or six misses ends the game for the day.
- **Playing on multiple accounts?** Link your alts in **Roster** and run SDM 0.6.0 or later on each account. Once a start or finish reaches the other account, it cannot start a second game that day. Unlinked characters, older clients and accounts that never receive the update can still play independently.
- **Daily** ranks winners by fewest tries. An earlier win breaks a tie.
- **Weekly** starts on Monday at midnight realm time. **Monthly** starts on the first of the month at midnight realm time. The dates above the scores show the current period through today.
- **Scoring** combines a main and its linked alts under the main's name on all three boards. If two accounts played before syncing, the first completed game counts, even if it was a loss. The weekly and monthly boards rank players by wins, then fewest total tries, then who finished their last winning puzzle first.
- Monkey Word works with SDM 0.5.9. The weekly and monthly views need 0.5.10. They use the results members still have, so the first month after upgrading may be incomplete.

#### Going Bananas

Open **Monkeying Around → Going Bananas**, `/sdm fruit` or `/sdm bananas`. Move the mouse to aim and left-click to drop. Play until the basket fills. Try again as often as you like.

- **Merge** matching pairs. Windblossom Berries grow into Shiny Red Apples, Tel'Abim Bananas, Heaven Peaches, Goldenbark Apples, Moon Harvest Pumpkins and Snapvine Watermelons. Each extra merge in a chain adds 10 points before the multiplier.
- Click **Shake** to toss the pile. Merge two banana bunches to earn one charge. Hold up to two.
- **Harvest** a Blessed Sunfruit by merging two Snapvine Watermelons. Only that pair disappears. You earn 250 bonus points at your current multiplier. Each harvest raises it by 1× for every subsequent merge in that run.
- **Watch the rim.** Fruit above the line for two seconds ends the game. Try a match or a Shake during the warning. Combat and leaving the tab pause the action. Characters on the same account can resume the basket.
- **Your best** is the highest score you finished on this account. Restarting discards an unfinished run.
- **High scores** shows one row per main. Play as often as you like on any linked character. Only your highest finished score in each period counts. Ties share a place. Scroll past the first five to see the rest of the guild.
- **Daily**, **Weekly** and **Monthly** use the realm clock. The day you finish counts. Weeks start on Monday and months on the first.

#### Keg Wars

Open `/sdm keg` or `/sdm kegwars`. Choose **Challenge** beside an available guildmate running Keg Wars. They have 30 seconds to accept. **Practice** starts an unranked game against Captain Flint on Deadeye.

- **Take turns.** The first shot is random. Each player has three minutes per turn. The red and blue forts start with 100 HP each.
- **Aim and fire.** Drag from the cannon, drag in the sky or use the angle and power buttons. Check the wind, pick a weapon and click **Fire!** Powder kegs are unlimited. Hover over the other weapons to see what they do.
- **Watch the target.** The bullseye gives bonus damage. Hit a supply crate to repair up to 12 HP. **Skip** jumps to the end of the shot and keeps its result.
- **Win the duel.** Bring the other fort to zero HP. Leaving or timing out cancels an unfinished duel. Practice never counts toward guild standings.
- **Check your record.** Daily, weekly and monthly standings combine wins and losses under your main across linked characters. More wins rank higher, then fewer losses. The boards use realm time. Weeks start on Monday and months start on the first.

#### Monkey Punching

Type `/sdm punch` or pick **Monkey Punching** in Monkeying Around. Every realm day brings the whole guild the same three sentences. Expect Violet's antics, tales of Bezine's tanking and mishaps around Azeroth.

- **Start a run.** Click the story or the gold field and start typing. The first character starts the clock and spends one attempt while SDM checks for earlier starts in the background. Your main and linked alts share **three attempts total** each day.
- **Type the highlighted character.** A dot marks a space. Include punctuation. Capitalization is optional. A miss leaves the cursor in place. Just press the correct key. The last period lands the punch. **Replay punch** shows the animation again for free.
- **Watch the clock.** Escape releases the keyboard. Switching tabs and combat leave the clock running. Finish before realm midnight. Reloading or logging out ends the run and keeps the attempt spent.
- **Beat your best.** Five characters count as one word. Finish all 150 characters in 30 seconds for 60 WPM. Daily, weekly and monthly boards keep your fastest finish in each period under your main's name. Tied speeds share a place. Weeks start on Monday and months on the first.
- **Use more than one account?** Link your characters in Roster and run SDM 1.0.0 or later on each. If starts overlap before the accounts sync, only the first three starts count.

### Monkey Coins

Members+ (any rank that can invite) earn Monkey Coins (they were called Flea Points before 0.5.6). Coins live on each member's main, and alts share their main's coins: anything earned on an alt counts for the main once it's linked. The Monkey Coins board lists mains only.

A character is an alt when an officer links it to a main (this beats everything else), when its main links it (Roster > Link alts), when its public note says "alt of Name", or when it's in a guild rank for alts (Alt, Officer (Alt)). Every other rank (Guild Master, Officer, Veteran, Member, Initiate) can be a main; a character in an alt rank never is, and stays unlinked until it's given a main. An alt that runs SDM agrees before a main's link counts, so nobody can claim someone else's coins: on the same account it agrees by itself, and on another account it's asked once. The Monkey Coins tab tells officers how many characters in an alt rank still need linking. Alts are never Fresh Monkeys: the Fresh Monkey Board is for Initiates.
- **5 Monkey Coins** to the inviter when a recruit is still in SDM after a week. There's no reward for recruiting an alt (yours or anyone's, even if linked later, and anyone in an alt rank), or someone who left SDM less than 90 days before.
- **Officers** add or remove coins for anything else, with a reason everyone can see, and can undo entries.
- Coins are as trustworthy as the guild: every entry shows who wrote it, and the rules are checked by
  each reader, but someone who edits their own addon files could still try to forge entries. Officers
  can see and undo any entry.
- **Raid loot** uses the rules below. A separate bonus for level 50–60 groups with at least 70% SDM remains a future idea.

Officer means the Guild Master, any rank named for officers (Officer, Officer (Alt)), any rank that can read officer chat, and any rank above one that can.
Members+ means every rank that can invite to the guild; Initiates can't.

### Monkey Coin raids

Open **Monkey Coins → Raid bidding** or type `/sdm dkp`. Try **Solo practice** with 65 simulated coins. You can practice out of combat even while add-on messages are paused. Your officer can also choose **Group practice** in the start window to rehearse with the raid. Neither practice mode changes your real balance.

**Raiders** get a movable card when bidding opens. Enter your maximum and choose **Main spec** or **Off spec**. You can change it or **Pass** until the timer ends. Look for **Accepted** to confirm the host received it. If you minimize the card, click the countdown to bring it back.

- Main spec has priority. The highest maximum in the winning group wins. The price is one coin above the next bid in that group, capped at the winner’s maximum. A lone bidder pays the minimum. A tie goes to a visible roll-off. The winner pays the tied amount.
- Your linked characters share one bid and one balance. The character that won takes the loot. The main pays when bidding closes. The host receives maximums privately, so run auctions with a trusted officer.
- The default awards are **1** for the first pull, paid upon a successful kill, **2** for each boss, and **1** for finishing after participating in at least half the kills. Dead raiders qualify. Officers review uncertain attendance. Completed encounters can fund the next bid immediately.
- Open **Wishlist** to find items before a raid. Search part of a name, pick a raid and boss, or check **Drops** or **Bags**. Use **+** or **–** on each result to save changes as you browse. You can also select one item and choose **Add** or **Remove**. Your list stays private. Wanted items stand out when queued.
- The built-in index covers Barrow Deeps, Hyjal Summit and Onyxia’s Lair. It includes raid trash and selects the Head of Onyxia for your faction. No extra add-on is needed. Hover a result, queue entry or bid card item for its WoW tooltip. Icon borders show quality.
- The raid window includes recent sale prices and searchable history. Each bidder needs the raid-enabled build. Older clients can earn from attendance and see posted coins.

**Officers** start one live raid, check the roster and rates, and optionally link an event. Signups alone do not earn coins. Checked standby is optional and starts off. Regular raids, dungeons, wipes and trash give no automatic rewards.

1. Open **Queue item**. Use the same search, pick a wish, drag an item or paste a link. **Drops** keeps the last loot window during the run. Choose a copy count and minimum bid. For **Reserve**, an officer or master looter picks a guild character currently in the raid and gives a reason. Solo practice lists only you. A reserve costs no coins.
2. Choose **Start bidding**. The host commits their own choice first. Defaults are 30 seconds and a minimum of 1. Combat pauses the auction.
3. Give out the item in WoW, then **Mark delivered**. For a mistake, **Undo charge** with a reason. Requeue the copy to run a fresh auction.
4. Resolve attendance under **Review**. Use **End raid** to check each main’s totals and post remaining earnings. Winner credits and charges post together at checkout. The ledger records officer corrections.

Keep the same officer as host. If the host reloads, check the recovered raid before resuming. Another connected officer can hold a read-only attendance copy. Check ledger space before starting and reconcile any missing receipts before continuing.

## How it works

The game doesn't share other players' data, so each member's addon shares their own. Each member
owns one record (profile, news, posts, events, sign-ups, invites), and LibGuildSync keeps everyone's
copy the same over hidden guild messages. These messages pause during boss fights and PvP matches.
Monkey Coins travel on a channel of their own. Entries are only ever added, and they only count
when their rules check out for the reader. Polls
and votes travel on a third. A fourth channel carries Monkey Word starts and results, plus daily, weekly and monthly high scores for Going Bananas. Guesses and baskets stay on your account. A fifth channel carries Keg Wars invitations, turns and results. Only daily win and loss totals go into the shared duel record. A sixth channel shares each character's profession specializations. A seventh shares Monkey Punching starts, elapsed times and error counts. Keystrokes stay private. Leaving Sonic Death Monkey stops sharing and clears queued messages and map pins.

Large Monkey Coins histories that exceed the normal message limit travel in parts between clients on 0.5.10 or newer. The receiving client applies the complete record only after all parts arrive. Use `/sdm status` to check pending and failed sends for this session. `/sdm sync` retries an unsent local ledger.

Members without the addon still appear wherever the game's roster allows.

What the addon can't do: read combat data, talk to websites directly, see or interact with files/data on your PC, or show someone's exact position without
their addon.

## Website (optional, comingsoon)
TBD feature that will be 100000% optional, and mainly used by Bezine to sync in-game addon data on our website. By default this is OFF, and this wont work without a seperate EXE file that I do not expect anyone to use this without eager willingness.

## Commands

`/sdm`, `/sdm news | board | roster | events | polls | crafters | monkeys | coins | dkp | games | fruit | keg | punch | options`, `/sdm scout`,
`/sdm sync`, `/sdm status`, `/sdm perf`, `/sdm update` (your version and the download link), `/sdm scan` (with a profession window open: read its recipes again and say what was found), `/sdm blocked` (what the game stopped and blamed on SDM), `/sdm debug`.

For local timing measurements, enter `/sdm perf on`, open the tabs you want to measure, then use `/sdm perf` to see call counts, average time and worst time in milliseconds. `/sdm perf reset` clears the samples and `/sdm perf off` stops measuring. Timing is off at login. Samples stay on your computer for this session.

## License

MIT (see `LICENSE`). Bundled libraries keep their own licenses; see `CREDITS.md`.
