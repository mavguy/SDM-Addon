# SDM changelog

What changed in each version of SDM, the Sonic Death Monkey guild addon, newest first.
`/sdm status` shows the version you're running. To update, see "Updating" in the README.

## 1.0.2 (2026-12-23)

- Monkey Word awards points for every solved puzzle: 6 for one try down to 1 for six tries. Monthly standings show points and wins.

## 1.0.1 (2026-12-23)

**Monkeying Around**

- Every game now has one monthly scoreboard. The daily and weekly boards are gone. Monkey Word, Going Bananas and Monkey Punching show each player's best score of the month. Keg Wars shows the month's wins and losses.
- Monkey Word ranks your best puzzle: fewest tries first, and ties share a place.
- Monkey Punching no longer drops past races when the game loads before the realm clock is ready.
- **Replay punch** stays after your third Monkey Punching attempt, even if you reload.

**Monkey Coins**

- Rejects officer adjustments forged in non-officers' ledgers.
- Entries can be undone for 28 days. After that, officers add or remove coins instead.
- The bid card and its countdown always open in front of SDM's other windows.

## 1.0.0 (2026-12-21)

**Monkey Coin raid bidding**

Earn Monkey Coins for showing up, taking down bosses and finishing a guild raid. Spend them on loot with a private bid. Open **Monkey Coins → Raid bidding** or type `/sdm dkp` to try it.

- **Earn as you raid.** In an officer-led Monkey Coin run, the default rewards are 1 coin for being there at the first pull, 2 per credited boss kill and 1 for finishing after at least half the kills. The first-pull bonus pays on your first credited kill.
- **Bid your maximum.** Choose Main spec, Off spec or Pass. Main spec wins priority. If you bid 30 and the next main-spec bid is 18, you pay 19. A lone bidder pays the minimum. Ties go to a roll-off.
- **Share one wallet.** Your main and linked alts share a bid and balance. The winning character gets the item and the main pays when bidding closes.
- **Plan your drops.** Browse 406 raid items by boss, name or slot. Build a private wishlist and queue items from it, your bags or recent drops. Hover for tooltips and look for quality borders and class-colored names.
- **Run the loot table.** Officers and master looters can reserve a copy for a guildmate in the raid at no charge. Officers can review attendance, search receipts and undo a charge with a reason.

Update to 1.0.0 to bid. **Solo practice** and **Group practice** let you try a raid without spending real coins.

**Also in 1.0.0**

- Type `/sdm punch` for **Monkey Punching**. Race through three guild-themed sentences and send a monkey flying at Violet. Your main and alts share three daily attempts. Your best WPM counts on the daily, weekly and monthly boards.
- Guild map dots now hide players already marked by your party or raid.
- Crafter profiles show detected profession specializations.

## 0.8.0 (2026-12-19)

**Keg Wars**
- Open **Monkeying Around** or type `/sdm keg`. Challenge an online guildmate who has Keg Wars. They have 30 seconds to accept.
- Take turns firing across the canyon. Watch the wind, aim for the bullseye and hit a supply crate to repair your fort.
- Shots tear holes in the walls. Roofs break away, debris flies and damaged forts can catch fire. A smaller banner shows whose turn it is.
- Daily, weekly and monthly standings combine wins and losses across your main and linked alts. Only finished guild duels count.
- Practice against Captain Flint on Deadeye as often as you like. Practice never changes the standings.

**Monkey Word**
- Daily Word is now **Monkey Word**, with a Horde-themed board, a new banner and the same scoreboard layout as Going Bananas.
- Click the board or gold field to type, or use the on-screen keyboard. You can start typing during the guild check. Submit when **Guess** lights up.
- Your puzzle progress and scores carry over. The six guesses and one game per realm day stay the same.

## 0.7.0 (2026-12-18)

**Going Bananas**
- Open **Monkeying Around** or type `/sdm fruit`. Drop and merge fruit in an endless basket. Fruit rolls and spins on contact.
- Merge two banana bunches to earn a Shake. Merge two Snapvine Watermelons for a Blessed Sunfruit and a higher multiplier.
- Move the mouse to aim. Left-click to drop and click **Shake** to toss the pile. Play until the basket fills.
- Compare daily, weekly and monthly high scores. Each main gets one place per board for the best finished run across all linked characters.
- Resume the saved game after combat or switching tabs.
- Daily Word keeps its own daily play and full month of standings.

## 0.6.0 (2026-12-15)

**Daily Word**
- Daily, Weekly and Monthly combine linked characters under the main's name. The first completed game per realm day counts, including a loss. Long names have their own space above the score.
- One game per realm day across linked accounts running 0.6.0. The first guess reserves the game through guild sync. A win or six misses closes it. Other characters on the same account can resume. Guesses stay private.
- The limit depends on receiving the guild update. Older clients and disconnected or unlinked accounts can still start separate attempts.

**Member experience**
- **Since last visit** on News highlights new posts, polls, upcoming event changes, new Initiates and other activity. Choose a category to catch up or click **Done** to dismiss it.
- **Ask** in Crafters opens an editable whisper with the recipe and quantity. Press Enter to send it.
- Events show numbered waitlists by role. With reminders enabled, SDM tells you when a spot opens for you while online.
- **Copy to next week** gives event creators and officers an editable draft. Sign-ups, attendance and calendar replies stay with the original event.
- Fresh Monkeys adds profile, event and crafting shortcuts for Initiates. **Welcome** and **Check in** open editable whispers. Officers get a private checklist for greetings and week-one follow-ups.

## 0.5.10 (2026-12-14)

**Daily Word**
- Switch between Daily, Weekly and Monthly on the Monkeying Around tab. Weeks start Monday and months start on the first, using realm time.
- Each main and its linked alts get one win per day. Weekly and monthly rankings use wins, then fewest total tries, then earliest finish. Older results that were already cleared cannot be recovered.

**Fixes and performance**
- Leaving Sonic Death Monkey clears queued messages and map markers and stops all four sync channels. New map watchers share the same position update.
- New events and polls keep distinct IDs after removal. Officer cancellations survive later edits, and postponed runs use the new date for cleanup.
- Calendar edits and removals check the event ID, creator and start time when available. If two entries could match, SDM leaves the calendar alone.
- Posting at the eight-poll limit asks you to remove a poll first. Rapid votes and whispered changes made before closing count correctly.
- Crafters shows every matching recipe, clears filtered-out selections and builds the index in batches. Unrelated profile changes no longer rebuild the index.
- Events counts sign-ups in one pass and sorts the selected lineup. Your role and waitlist position stay visible above the scrolling roster. Opening a tab does one refresh.
- Large Monkey Coins records can sync in parts between 0.5.10 clients. `/sdm status` shows pending and failed sends. `/sdm sync` can retry a failed broadcast.
- `/sdm perf on` starts optional local timings. Use `/sdm perf` to see them and `/sdm perf off` to stop.

**Removed**
- Removed the welcome kit, editor, preview and `/sdm welcome`. Inviters can still greet new members in guild chat.

## 0.5.9 (2026-12-06)

**New**
- **Monkeying Around.** A new tab for mini-games, with a guild leaderboard. The first game is **Daily Word**: the whole guild gets the same five-letter word each day and six tries at it. Type five letters and press Enter: green is the right letter in the right place, gold is in the word but somewhere else, grey isn't in the word. The leaderboard shows who got today's word and in how many tries. One go a day (your alts share it). `/sdm games` opens it.
- **Polls can have seven answers.** Members still on SDM 0.5.6 to 0.5.8 don't see a seven-answer poll until they update; everything else keeps working for them, and they can vote in it by whisper.

**Changed**
- **Fewer words.** Lines that explained what you can see for yourself are gone or shorter, all over the addon: under the Guild News, Events, Crafters and Officer Board titles, in the Link alts, note, join date, invite and update windows, in Options, on Run scout and on the welcome kit. What a click does is in tooltips: hover a link to copy for how to copy it, and an Initiate on the Officer Board for what a click opens.
- A member's SDM version on their Roster profile now shows to officers only.

**Fixed**
- **The X on SDM's pop-ups did nothing in a fight.** On They joined!, Run scout and the welcome kit, the X now closes the pop-up in combat too.
- A pop-up now opens in front of SDM's other pop-ups instead of possibly behind one (the window with the invite line to copy could open behind Run scout).

## 0.5.8 (2026-12-06)

**Changed**
- **Fewer words in the Polls tab.** The line of instructions under a poll is gone: hover an answer to see who picked it and what a click does. A poll shows who posted it and when it closes on one line, with "pick several" or "totals only" when they apply. Under the answers there is just "3 voted · 12 members have polls".
- Shorter confirmations ("Say this poll in guild chat?"), a shorter card for a new poll, and "No polls right now."

## 0.5.7 (2026-12-06)

**Fixed**
- **Polls tab: "No polls right now" ran over the tab buttons on the left.** The line a list shows when it has nothing in it now wraps inside its own list.
- **Options: "First dungeon and raid clears" was cut off.** The row is now called "Dungeon and raid clears".

## 0.5.6 (2026-12-06)

**New**
- **Polls.** A new Polls tab. Officers post a poll: a question, two to six answers, how long it stays open (a day to two weeks), one answer each or as many as you like, and names shown or totals only. Click an answer to vote; click it again to take your vote back, or another to change it, until the poll closes. One vote each: a main and its alts count once. A new poll reaches you as a pop-up card or a chat line (Options > News > Polls), shows in Guild News, and the tab counts the polls still waiting for your vote.
- **Votes from members without SDM.** A poll's author can say it in guild chat with one click. Anyone can then whisper them `!vote 2` and it counts, while the author is online. Officers can say how a poll stands, or how it ended, in guild chat too.
- **Officer (Alt) is an officer rank and an alt rank.** Characters in it can do in SDM what officers can, and they count as alts: they can't be a main, they share their main's coins, and they pick their main like any alt.

**Changed**
- **Flea Points are now Monkey Coins.** The tab, the window, the guild roster column ("Coins") and every message use the new name. Balances and history are unchanged. `/sdm coins` opens the tab; `/sdm fleas` still works.
- **Fresh Monkeys are Initiates only.** The Fresh Monkey Board lists the Initiates who joined in the last two weeks. Alts are never on it (a character in an alt rank, or one linked to a main), and neither is anyone already promoted. "Fresh Monkey!" on the map follows the same rule.
- A rank with the word "alt" in its name is an alt rank (Alt, Officer (Alt)). A rank with "officer" in its name is an officer rank, as well as the ranks that can read officer chat.

**Good to know**
- Polls need SDM 0.5.6. Members on an older version don't see them and can't vote in the addon (a whispered `!vote` still works for them).
- What an Officer (Alt) character does as an officer counts for members on 0.5.6. Older versions count it only if that rank can read officer chat.

## 0.5.5 (2026-12-04)

**New**
- **Crafters shows what a recipe takes.** Pick a recipe and the right-hand side lists its materials, with how many of each, above who can make it. Hover a material for its tooltip.
- **/sdm blocked.** If the game ever shows "SDM has been blocked from an action only available to the Blizzard UI", SDM now keeps what was stopped, what led to it, and what carried an addon's mark at that moment. Type `/reload`, then `/sdm blocked`, and copy what it shows to the guild Discord or an officer.

**Changed**
- **Guild News reports first clears, not every boss.** A line appears the first time a member clears a dungeon or raid: the kill of its last boss. Kills on the way are no longer noted, and the ones older versions still send are hidden. Wings count on their own (Scarlet Monastery, Dire Maul, Blackrock Spire). Options calls the choice "First dungeon and raid clears".
- **Map dots are plain class-coloured dots**, the same ones OpenMap uses for guild members, in place of the monkey face. The tooltip still says who is a Fresh Monkey.
- **The Roster profile's status line is short**: "Online · In SDM 30 days". The join date and who set it are in the line's tooltip. Officers still click the line to set or change a date.
- **SDM's dropdowns are its own.** They no longer use the game's dropdown and menu frames.
- **"Invite to SDM" is gone from the game's right-click menus.** SDM no longer adds anything to them. The scout card's Invite button now gives the line to copy (`/ginvite Name`): WoW: Forever only takes a guild invite you type yourself, and stops one an addon sends.

**Fixed**
- A note the game refuses to let an addon edit no longer looks saved.
- "In SDM 1 days" reads "1 day".

**Being looked into**
- **Target markers.** One report on 0.5.4: placing a target marker from the right-click menu failed with "SDM has been blocked from an action only available to the Blizzard UI". It couldn't be made to happen again, on 0.5.4 or on 0.5.5, so the cause isn't known. As a precaution SDM now stays out of the game's menus (the two changes above) and keeps what the game stops. If you see that message, type `/reload`, then `/sdm blocked`, and send what it shows.

## 0.5.4 (2026-12-04)

**New**
- **Officer posts in Guild News.** A post on the Officer Board now says who sees it: officers only, or everyone. A post for everyone shows in the News tab, with pinned posts on top, and reaches each member as a pop-up card or a chat line with a link. Members who were offline get it at their next login. Click a post in News to read it.
- **Options > News > Officer posts**: Pop-up card, Chat line or Feed only. Officer posts can be made quiet, but not hidden. The old Officer Board pop-up tick now covers posts for officers only.
- **Crafters quality filter**: All qualities, Rare, Epic or Legendary.
- **Pick main** for a character in the Alt rank, to say whose alt it is. Officers get **Set main** on the profile of an Alt-rank character that isn't linked yet.

**Changed**
- **Level news only at 10, 20, 30...** Levels in between are no longer noted, and the ones older versions still send are hidden. The "Ding pop-ups" option is gone.
- **Every rank except Alt can be a main**: Guild Master, Officer, Veteran, Member and Initiate. A character in the Alt rank never counts as one.
- Whisper buttons in the Crafters and Initiates lists are the game's whisper icon, with the name in its tooltip.
- An officer's Remove in Link alts takes back every officer's link to that character, not only their own.

**Fixed**
- Link alts: clicking a suggested name did nothing; only Tab or Enter linked it.
- Link alts: Backspace couldn't delete a typed letter once a name had been filled in.
- Crafters: a crafter's skill (174/225) wrapped onto two lines.
- A post card that wasn't dismissed could come back, with its sound, each time guild data synced. It now shows once per login, and waits until you're out of a dungeon or raid.

## 0.5.3 (2026-12-03)

**New**
- Members' names in the News tab are links: click one to open their Roster profile. That includes whoever invited a new member. People who have left the guild stay plain text.

**Changed**
- Inviters' names in News are class-coloured, like everyone else's.

## 0.5.2 (2026-12-03)

**New**
- Officers can set the join date of a member whose join SDM never saw: Roster profile > "Join date unknown" > [set date]. The profile shows who set it, and any officer can change or clear it. A date set by hand changes Age only; it never earns a recruit reward.

**Changed**
- Join dates show their year.
- An event that never reached the game's calendar (made in combat, or by an older SDM) goes in the next time its creator saves it.

**Fixed**
- Events: the creator's automatic "Confirmed" in the game's calendar was listed as an extra answer.
- Events: when the game won't let your rank delete a calendar event, the chat line quotes the calendar copy's real title, and a long "Cancelled: ..." title is cut cleanly.

## 0.5.1 (2026-12-03)

**Changed**
- **Sonic Death Monkey only.** On a character in another guild, or in none, SDM stays switched off: nothing is tracked, shared or shown, and `/sdm` says why.
- The minimap button is named `SDM`.
- The Spec column in the Roster is wider.

**Fixed**
- Events: any member's new event goes into the game's calendar. It wrongly asked for a rank permission.
- Events: edits reach the calendar copy.
- Events: when your rank can't delete a calendar event, the copy is retitled "Cancelled: ..." instead.
- Events: the creator's own answer is no longer taken from the calendar.

## 0.5.0 (2026-12-03)

**New**
- **Update notice.** When an officer, or two or more members, run a newer SDM than yours, you get one chat line per session, an "Update available" button in the SDM window, and `/sdm update` with the download link to copy.
- Officers: Roster > "SDM out of date" lists who is behind.

**Changed**
- Much faster lists in big guilds: Roster, Crafters and Flea Points.

## 0.4.3 (2026-12-03)

**Fixed**
- Layout fixes from in-game screenshots: the name on the Roster profile, the Fresh Monkeys line, the empty Officer Board pane, names in Link alts, the crafter skill column and the welcome card.

## 0.4.2 (2026-12-03)

**New**
- `/sdm scan`: with a profession window open, says what SDM read from it.

**Changed**
- Crafters lists crafting professions only. Herbalism, Mining, Skinning and Fishing show on profiles.

**Fixed**
- Leatherworking recipes weren't read: the profession window lists it under a different ID than the character does.

## 0.4.1 (2026-12-03)

**Fixed**
- "Last seen" showed a raw number instead of a time.

## 0.4.0 (2026-12-03)

**New**
- **Sign-up window** for events: pick your role and Will attend or Maybe. Your last role is remembered, and Change sign-up can also remove it.
- **Edit** for an event's creator and for officers, with Remove event.
- **Set as main**, then **Link alts**: type an alt's name and the roster's matches drop down, like the mail window.
- **Crafters by profession**: recipe names in item quality colours, the level needed to use the item, and **Usable** (only what your character can use).
- The website and Discord links in the welcome kit can be copied.
- **Initiates** list on the Officer Board: level, days in SDM, inviter and last seen, for promotion reviews.

**Changed**
- "Gigs" are now **Events**.
- The Officer Board is for officers only, and is the last tab.

## 0.3.0 (2026-12-03)

**New**
- In the game's guild window: an SDM button, roster columns (SDM installed, spec, Age, Flea Points) and the SDM profile beside the member card.
- Events also go into the game's calendar as guild sign-up events.
- **Link in chat**: a clickable event link for guild, party, raid and whisper chat.
- Item tooltips show which SDM members can craft the item.
- **Gear view** on profiles, laid out like the character sheet.
- Officers can link alts to anyone's main. A guild rank named Alt counts as an alt.

**Changed**
- The Flea Points board lists mains only. Alts share their main's points.

**Fixed**
- An epic in News could show as an item number instead of its name.

## 0.2.0 (2026-12-03)

**New**
- Roster: guild rank and Age (days in the guild), sortable columns, and filters.
- Events: a calendar to pick the day, and times on a 12-hour clock in server time.
- Flea Points: sorting, filtering, and undoing an entry with a reason.
- A character's spec can be picked by tree name.

**Changed**
- Notes are the guild's own public notes: editing one in SDM changes it in the game's guild window. They replace the profile's bio and play times.
- News defaults: level-ups are a chat line, epics show in the feed only, and deaths aren't shared unless you choose to.
- Colours follow sdmguild.com.
- The demo mode is gone.

## Before 0.2.0

The first build (2026-12-03).
