# SessionRecap

## 0.12.0

- **New: what you made an hour, loot included.** Under Most looted, the window now adds up the coins you found and what your loot is worth, whether you've sold it yet or not. Good for comparing two places to farm: your earlier sessions show it too, from now on.
- **Each of your most looted items shows what it's worth.** Materials count at the auction price when AuctionMate, JunkMate or Auctionator has one, and at what a vendor pays without them. Gear, recipes and gray items always count at a vendor's price.
- Nothing counts twice: selling your loot, taking money from the mail or disenchanting what you looted adds nothing. An auction price over 30 times what a vendor pays is left out, so one silly listing can't bend the figure.
- **Fixed: things you buy no longer count as looted.** Arrows, thread and vials from a vendor, and items from the mail, were in Most looted.
- "Money an hour" is now called **Net an hour**: it's what your purse gained, with what you spent taken off.

## 0.11.1

- **With a controller, the cursor starts on the open tab** (Earlier sessions or Today), not on New session.
- **Easier to find in the game's addon list:** it now sits under one heading with the other addons, Bizzal's Forever Toolkit.

## 0.11.0

- **New: How to use.** One short page with pictures: what SessionRecap counts, what happens when you take a break, starting over, and seeing all your characters together. New players see it once, the first time they open the window. Everyone can open it with **How to use** at the top of the window, or `/session how`.
- **Your controller's own button names everywhere:** PlayStation and Nintendo controllers get their own button names in SessionRecap's texts.
- New file: needs a full restart of the game (not just /reload).

## 0.10.0

- **With a controller, a line under the window says what each button does right now,** and changes as you move. The pictures match your controller: Cross and Circle on PlayStation, A and B on Xbox, Nintendo's own letters. They only show while the game's controller cursor is on the window.
- New file: needs a full restart of the game (not just /reload).

## 0.9.4

- **B, A, X and Y no longer stop working after you close a window by touching the screen.** Back on the controller, the closed window still held them.

## 0.9.3

- The time to your next level has its own line. With rested experience the two ran into each other.

## 0.9.2

- The minimap button's tooltip goes away when you press the button, so it no longer covers the window it opens (seen with a controller).

## 0.9.1

- New icon in the AddOns list and on the minimap button: a scroll, so it no longer shares CooldownMate's pocket watch.
- With a controller, B closes the loot window again while one of SessionRecap's windows is open (it used to close SessionRecap's window and leave the loot up).
- Under the hood: the shared controller files (PadClose.lua, DPad.lua) are now the same in every addon of the suite.
- Under the hood: README's "More from this author" list refreshed (handhelds like the Legion Go, current descriptions).
- Under the hood: when something inside the addon goes wrong, the error log keeps every answer the code was giving back (a function returning a gap, like 1, nil, 3, lost the 3).

## 0.9.0

- **Gathering says what it counts:** "12 ore" was twelve veins mined, not twelve pieces of ore. It now reads "12 nodes mined", "8 plants picked" and "3 creatures skinned" (the items themselves are under Most looted). Today's line says "gathered 12 times".
- **The history tabs look like tabs:** Earlier sessions and Today, all characters each have a box and an edge, light up under the pointer, and the open one is filled in and underlined.
- **Today no longer drops characters silently:** past the fourth character, a line says "+3 more: type /session today to see everyone."
- **Lighter with the window open:** each second only the clock, the hourly rates, flying time, level pace and today's play time are redrawn; the loot list and earlier sessions are redrawn only when something is counted. A closed window does nothing.

## 0.8.4

- **Its page in the game's Options > AddOns is back:** the game refused to place the page's button (an error at every login), so the page wasn't listed. Fixed.

## 0.8.3

- **The controller cursor does less in the background:** it only looks the window over while a controller is in use, and once a second (not four times) while it stays on one button.
- **The shared controller fixes the other addons got on 4 Dec:** the game's yellow pointer is put away if it stays on screen after a window closes.

## 0.8.2

- **Lighter with the window open:** it's redrawn only when something was counted, not for every spell cast by anyone nearby or other people's loot (in a busy town or a group fight that was dozens of redraws a second). The game now sends it only your own casts. A count that goes wrong is noted in `/session errors` instead of being skipped silently. Errors from other addons cost less.

## 0.8.1

- **The button on the game's Settings page closes that window cleanly.** It now presses the Settings window's own Close button, as you would, instead of closing it from the addon. Closing it from an addon could leave the controller stuck afterwards.

## 0.8.0

- **The controller's D-pad moves through the window:** A presses, B closes, and the cursor goes where you look: Up and Down keep to the same column, Left and Right to the same row, and back the way you came returns you.

## 0.7.1

- **Every failure goes in the error log:** when a part of SessionRecap runs into trouble and carries on (the ones it used to catch quietly), that's now noted in the error log too, with which part it was, as well as Lua errors. `/session errors` shows them; with your saved data shared, they can be read from either device.

## 0.7.0

- **Found a bug? Copy it:** when SessionRecap hits a Lua error it now notes it (the last 25, repeats counted rather than repeated) and says so in chat once. `/session errors` lists them, `/session errors copy` opens them ready to copy into a comment on CurseForge or an issue on GitHub, and `/session errors clear` empties the log. The game's own error handling is unchanged.

## 0.6.1

- Works on non-English game clients too: mining, herb gathering and skinning are now counted when the game calls them by another name (German "Bergbau", "Kräutersammeln", "Kürschnerei" and so on). Nothing changes on an English client.

## 0.6.0

- **New: time spent flying.** Time on flight paths is counted, with how many flights: a **Flying** row in the window ("12 min (3 flights)"), a line in `/session report`, and in the Today tab and `/session today`. It needs no other addon (FDR, if you have it, times each route as before).
- Today's play time no longer counts a long gap (the computer asleep, the game frozen) as playing.

## 0.5.0

- **New: today on all your characters.** The window's history has a second tab, **Today, all characters**: the day's total across every character you've played (time, money, experience, levels, quests, gathering), then each character, most played first. `/session today` says it in chat.
- Kept for the last week, account-wide. Time away doesn't count, as in the session figures. It starts counting with this version, so earlier days aren't included.

## 0.4.0

- **Fixed: time away no longer counts as play time.** While the game has you marked away (/afk, or by itself after a few idle minutes), and the minutes logged out between two logins of the same session, are kept apart. The window shows them beside the time played, and the hourly figures use only the time played.
- **Fixed: a level-up can no longer be counted twice.** When the game showed the new level's experience a moment before the new level number, the next update could add a whole extra level's worth of experience.
- **New: money an hour,** in the window and in `/session report`.
- **New Session asks you to press it twice,** so a stray click doesn't end the session.
- **Settings in the window, no typing needed:** the line in chat when you log in, and the minimap button.
- The window shrinks to fit a small screen.
- SessionRecap is listed in Esc > Options > AddOns, and has a key binding to open the window (Options > Keybindings > AddOns).
- `/session debug` now starts with the version and the time away, for bug reports.

## 0.3.5

- **Controller:** when a fight starts, B goes straight back to its usual job, even with a SessionRecap window open (it used to stay on closing the window until the fight ended). It closes the window again once the fight is over.

## 0.3.4

- **Controller:** the B button now closes SessionRecap's window, like the X and Escape. While one is open, B closes it; once it is closed, B does whatever you have it set to again.

## 0.3.3

- Fixed: the minimap button could keep following the mouse after a drag, and then move together with another addon's button sitting on top of it. It now stops the moment you let go.

## 0.3.2

- First release on CurseForge. No changes to how the addon works.

## 0.3.1

- Every figure still at zero is dimmed, not just money, so the ones that have moved stand out.

## 0.3.0

- Money shows with gold, silver and copper coins, as the game does: money in green, money out red, and figures still at zero dimmed.
- A level bar: experience in purple over rested in blue, with how far through the level you are and how long the rest will take at this session's pace.
- Most looted shows each item's icon, with its name in its quality color.
- The window fits what it holds, growing as earlier sessions fill in, instead of leaving empty space.

## 0.2.0

- A minimap button opens the window. Drag it around the minimap; `/session button` hides it.
- Every login now says one line in chat: that counting has started, that the session is carrying on, or a summary of the last one.
- `/session debug` lists the money and loot events the game has sent this login, to explain a figure that stays at zero.

## 0.1.0

- First version.
