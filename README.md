# SessionRecap

A running tally of your play session: time, money, experience, quests, loot and gathering. An addon for World of Warcraft: Forever (client 1.60.x).

## What it does

SessionRecap keeps count while you play, so at any point you can see how the session is going:

- time played (time marked away, and time logged out between two logins, isn't counted)
- money in, money out, the difference, and the difference an hour
- what you made an hour: the coins you found plus what your loot is worth, sold or not
- experience gained, experience per hour, and a level bar with how long the rest of the level will take at this pace
- levels gained, quests handed in, deaths
- what you gathered (nodes mined, plants picked, creatures skinned)
- time spent flying, and how many flights
- the items you looted most, with their icons and what they are worth

It also keeps your last ten sessions on each character, to compare against.

## Using it

Type `/session` (or `/recap`), click the pocket-watch button on the minimap, or set a key in Options > Keybindings > AddOns, to open the window. The figures update as you play. Counting starts by itself when you log in, with one line in chat to say so. **New session** in the window asks you to press it twice. The settings are along the bottom of the window (the line in chat at login, the minimap button); SessionRecap is also in Esc > Options > AddOns. The window shrinks to fit a small screen such as the Legion Go, ROG Ally or Steam Deck.

New here? **How to use**, at the top of the window (or `/session how`), is one short page with the few things to know. It shows by itself the first time a new player opens the window.

| Command | What it does |
|---|---|
| `/session` | Open the window |
| `/session report` | Sum the session up in chat |
| `/session today` | Today on all your characters, in chat |
| `/session new` | Start a new session now |
| `/session greet` | The line about your session when you log in, on or off |
| `/session button` | Show or hide the minimap button |
| `/session debug` | The version and what the game has reported this login, to explain a count that stays at zero; paste it in an [issue](https://github.com/bizzal70/SessionRecap/issues) |

## Today, on all your characters

The window's history has two tabs: **Earlier sessions** (this character) and **Today, all characters**: the day's total across every character you've played, then each one, most played first. `/session today` says the same in chat.

## What counts as a session

A session belongs to one character. Logging out and back in, or reloading the interface, within 15 minutes carries on the same session (the minutes logged out aren't counted as play time). After a longer break a new one starts, and you get one line in chat about the last one.

## What you made

**Coins found** is money from creatures, chests and quests. **Loot, worth about** is what everything you looted would bring. **Both, an hour** adds the two up over your play time, so you can compare one place or one evening with another.

- Materials count at the auction price when [AuctionMate](https://www.curseforge.com/wow/addons/auctionmate), JunkMate or Auctionator has a recent one. Without those addons, everything counts at what a vendor pays.
- Gear, recipes, gray items and what is bound to you always count at a vendor's price. So does anything whose auction price is over 30 times that: it's usually one odd listing.
- Loot counts when you loot it. Selling it, taking money out of the mail, or disenchanting it doesn't count again.
- What you spend isn't taken off. **Net an hour**, on the left, does that.

## Good to know

- **Gathering is counted by casts**: each time you mine, pick a herb or skin.
- **Loot is read from the game's own chat lines**, so it counts what you personally received. What you buy, trade for or take from the mail isn't loot and isn't counted.
- **Nothing is sent anywhere.** It is all saved on your own computer.

## Controller

With the game's controller menus on, a line under the window says what each button does right now, with pictures that match your controller (Xbox, PlayStation or Nintendo). This page uses the Xbox names: on a PlayStation controller A is Cross, B is Circle, X is Square and Y is Triangle, and on a Nintendo one A and B, and X and Y, are the other way around.

With a game controller, the **B** button closes the session window, like the X and Escape do. While a window is open, B closes it; once it is closed, B goes back to whatever you have it set to. When a fight starts, B goes straight back to its usual job, even with the window open.

## Found a bug?

If something goes wrong, SessionRecap notes the Lua error and says so in chat once. Type `/session errors` to see what it noted, or `/session errors copy` to open it ready to copy (Ctrl+C), then paste it into a comment on the addon's CurseForge page or an [issue on GitHub](https://github.com/bizzal70/SessionRecap/issues). Read it first: it can name items or characters. `/session errors clear` empties the log.

## More from this author

Other small addons for World of Warcraft: Forever, all free:

- **[Bizzal's Forever Toolkit](https://www.curseforge.com/wow/addons/bizzals-forever-toolkit)** installs all of these at once with the CurseForge app, and shows in one window which you have, what each adds to the others, and when one needs updating.
- **[MailMate Forever](https://www.curseforge.com/wow/addons/mailmate-forever)** gives you a clean mail window: take everything in a press, and send to your own characters in a press.
- **[BagMate](https://www.curseforge.com/wow/addons/bagmate)** gives you a clean bank window and clean bags: move things in a press, put materials in all at once, and see what each of your characters keeps. Gear your SecondOpinion plan wants gets its own group.
- **[GatherLog](https://www.curseforge.com/wow/addons/gatherlog)** remembers ore, herbs, fishing pools, skinning spots, chests and rares across all your characters, and guides you back to the best spots.
- **[MouseTip](https://www.curseforge.com/wow/addons/mousetip)** shows tooltips at your mouse cursor, or in a corner of the screen when you use a controller.
- **[JunkMate](https://www.curseforge.com/wow/addons/junkmate)** sells junk and repairs at vendors, makes room for loot when your bags are full, and tidies your bank.
- **[AltGlance](https://www.curseforge.com/wow/addons/altglance)** shows all your characters at a glance: level, gold, rested and where you left them, with a profession planner that says what to send to whom.
- **[SwiftQuest](https://www.curseforge.com/wow/addons/swiftquest)** accepts quests and hands them in as soon as you talk to the quest giver, without ever choosing a reward for you, and points out which reward is an upgrade.
- **[MacroKit](https://www.curseforge.com/wow/addons/macrokit)** adds ready-made macros for your class and spec, for all nine classes, and never overwrites your own.
- **[ZoomPad](https://www.curseforge.com/wow/addons/zoompad)** puts big + and - buttons on screen that zoom the camera, made for handheld touchscreens like the Legion Go and Steam Deck.
- **[GamepadMacros](https://www.curseforge.com/wow/addons/gamepadmacros)** adds ready-made macros for controller players, on a PC or a handheld like the Legion Go or Steam Deck: heal yourself, use a quest item, eat and drink, save and wear gear, leave a group, emotes.
- **[FDR - Flight Data Recorder](https://www.curseforge.com/wow/addons/fdr-flight-data-recorder)** times every flight-master flight and counts your next one down to landing.
- **[AuctionMate](https://www.curseforge.com/wow/addons/auctionmate)** gives you a clean auction house window: what to price things at, shopping lists, and which of your auctions are undercut. With SecondOpinion, its Upgrades tab shows the gear for sale that your AI picked.
- **[TalentMate](https://www.curseforge.com/wow/addons/talentmate)** picks a leveling talent build for your class and the tree you want, from Forever community guides, and says which talent to take with each new point, and why.
- **[SecondOpinion](https://www.curseforge.com/wow/addons/secondopinion)** records your fights, shows what to fix first with the evidence, and writes a report your own AI (Claude, ChatGPT, any chat) can coach you from. Its plan picks your gear: first at the auction house with AuctionMate, and grouped first in your bags with BagMate.
- **[RangeShade](https://www.curseforge.com/wow/addons/rangeshade)** shades action buttons red when your target is out of range, and flashes them when they're ready again.
- **[CooldownMate](https://www.curseforge.com/wow/addons/cooldownmate)** shows only your abilities on cooldown, in one bar you can drag anywhere, with a countdown, and your missing buffs above it. It works with macros and in fights.

## Installing

Copy this folder into `World of Warcraft\_forever_\Interface\AddOns\` as `SessionRecap`, restart the game, and enable SessionRecap on the character select screen.

## Developing

- `tools\Link-Addon.ps1` links this folder into the game's AddOns folder, so edits are live after `/reload`.
- `python tests/run.py` runs the tests (`pip install lupa` once). They run the addon in real Lua 5.1 against a fake of the game's API.
- `tools\Publish.ps1 -Message "..."` runs the tests and pushes to GitHub. GitHub runs the tests again on every push.

## Releasing

`tools\Publish.ps1 -Message "Release x.y.z" -Tag vx.y.z` publishes and tags. The tag makes GitHub package the addon and attach the zip to a GitHub release.

To also upload to CurseForge and Wago, two things are needed once:

1. Create the project on each site, then add its ID to `SessionRecap.toc`:
   `## X-Curse-Project-ID: 123456` and `## X-Wago-ID: abc123`.
2. Create an upload token on each site and add it to this repository's secrets (Settings, Secrets and variables, Actions) as `CF_API_KEY` and `WAGO_API_TOKEN`.

Before each release: raise `## Version:` in `SessionRecap.toc` and add the version to `CHANGELOG.md`.

## License

MIT. See `LICENSE`.
