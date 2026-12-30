# Changelog

**English** · [日本語](CHANGELOG.ja.md)

Versions follow [Semantic Versioning](https://semver.org): the last number for
fixes, the middle one for new features, the first for changes that break how
the app is used. The version is set once, in `project.yml`
(`MARKETING_VERSION`), and each release is tagged `vX.Y.Z` with its `.ipa`
files attached on GitHub.

## [1.13.35] — 2026-12-30

### Fixed
- The arrow beside the one-handed keyboard pointed at the keys; it points the
  way the keyboard opens back out, as the stock one does.

## [1.13.34] — 2026-12-30

### Changed
- A flick takes a clearer drag to fire (22pt, was 14pt), so a finger that only
  rolls on a key types the key itself.

## [1.13.33] — 2026-12-27

### Changed
- Landscape, 천지인 and its ABC and #123 pages: laid out as the stock ten-key
  is, the function column at the left, the keys at the right, the candidates
  in a list between them. No bar over the keys.
- The keyboard is 3pt lower upright, which is where the stock ten-key stands.

### Fixed
- Landscape was never noticed, so the keyboard kept its upright height there
  and covered more of the screen than it should. It is now 195pt high lying
  down, in every layout.

## [1.13.32] — 2026-12-27

### Fixed
- Keys still went missing at high speed. The system drops touches that land
  on a keyboard's see-through pixels, so the gaps between the keys were dead
  whatever the keys' own touch areas said: a fill too faint to see makes them
  count. The system's edge swipes no longer hold back or take away touches on
  the outer keys, and a typed key asks the host app about half as much.

### Added
- Diagnostic, to be removed: flicking ^_^ down types a record of the last 150
  touches (down, up, cancelled, missed, time per key). Nothing is recorded in
  password fields, and the record is cleared whenever the keyboard goes away.

## [1.13.31] — 2026-12-27

### Changed
- Slide typing knows more words with tense consonants (딱, 꼭, 빨리, 깨끗이,
  쓰레기, 오른쪽 …; a tense consonant is slid over its plain key), and every
  word typed before is a candidate, not only the five used most.

## [1.13.30] — 2026-12-27

### Fixed
- Very fast typing still lost keys. A key is now typed the moment the next
  one goes down, as on the stock keyboard, instead of when its finger lifts;
  a second finger landing on a key that is still held (two thumbs on space,
  a doubled letter) is a new press instead of being ignored; with slide
  typing on, two thumbs on two keys are no longer taken for one slide; and a
  quick tap the system takes away still counts.

### Changed
- The experimental wider touch area for likely letters also takes the gap
  above and below the key.

## [1.13.29] — 2026-12-27

### Added
- 두벌식: the keys the word being typed could go on with take a little of
  their neighbours' touch area (experimental, off by default; Settings →
  keyboard). Only touches at a border between two keys change hands.

### Fixed
- Fast typing felt stiff and could lose keys. Suggestions are now looked up
  when the typing pauses instead of after every key; on 천지인 a touch in the
  gap between two keys goes to the nearer key instead of nowhere; keys at the
  screen's edge no longer wait for the system's edge swipe.

## [1.13.28] — 2026-12-27

### Changed
- One-handed keyboard: the switch is now the ^_^ key flicked left or right,
  in every layout, instead of the clipboard key. ( and ) leave the ^_^ key
  for the #123 page.
- A flick towards the keyboard's edge, where a bubble has no room, shows what
  it picked on the key itself.

## [1.13.27] — 2026-12-26

### Added
- One-handed keyboard: flick the clipboard key left or right and the keys
  move to that side; the arrow in the gap brings them back. The system's own
  switch (held globe key) only reaches Apple's keyboards. Portrait only.

## [1.13.26] — 2026-12-26

### Added
- Slide typing (experimental): a streak follows the finger across the keys,
  widest at the finger and thinning behind it.

## [1.13.25] — 2026-12-26

### Added
- Keyboard, experimental and off by default: slide across the 두벌식 keys to
  write a word (Settings → Keyboard). Words are matched by the shape of the
  path against a short list of everyday words, the hanja dictionary's nouns
  and words picked before; there is no frequency dictionary yet, so
  neighbouring words can be confused. The other matches are in the bar.

### Changed
- 두벌식: the ^_^ key moved beside a narrower return key, and the space bar
  is as wide as stock's again.
- 천지인: ( and ) are back on the ^_^ key's left and right flicks; the ㆍ key
  has no flicks. ~ is on the #123 page.

## [1.13.24] — 2026-12-26

### Added
- A second clipboard shortcut in Settings, for when the first one asks to
  allow sharing on every run. It opens Island Tray, which reads the clipboard
  itself, so Shortcuts has nothing to ask about.

## [1.13.23] — 2026-12-26

### Changed
- Keyboard clipboard screen: the clipboard button now opens Island Tray to add
  what the phone has copied (text, a picture or a file) to the clipboard
  board, hand the board to the keyboard again and sync with iCloud. It used
  to type the copied text; tap the new card for that.
- Its results ("Copied", "Deleted") show large over the cards for a moment
  instead of staying in the small line at the bottom.

## [1.13.22] — 2026-12-26

### Added
- 휙 한글 keyboard: a two-set (두벌식) layout like the stock Korean keyboard,
  with its number and symbol pages. Hold 한글 or the ^_^ key to switch to it,
  and hold ^_^ again to come back; the layout last used is remembered.
  Flicking a key up types its shifted letter (or, on the number page, the
  symbol in its place on the #+= page).
- Caps Lock on the two-set and English layouts: tap Shift twice, or hold it.
- Keyboard settings: switches for the vowel flicks on ㅣ ㅡ, consonant flicks,
  making tense consonants from the bottom-left key only, the flick-up shift,
  and both ways into Caps Lock — and a field to try the keyboard in.

### Changed
- On the 천지인 layout the brackets ( ) are now the left and right flicks of
  the ㆍ key, with ~ below it.

## [1.13.21] — 2026-12-25

### Security
- The clean-up of copied HTML from 1.13.19 could be got around with a style
  or script left open. It now keeps only a short list of plain structural
  tags and drops everything else.

## [1.13.20] — 2026-12-25

### Fixed
- Something added to the clipboard, by a shortcut above all, did not show
  on the keyboard until its sync button was pressed. The keyboard's list is
  now made anew on every change instead of being written over.

## [1.13.19] — 2026-12-25

### Security
- Reading the words out of copied HTML could ask a server for the pictures
  and stylesheets the HTML named. Scripts, styles and every tag's attributes
  are now removed before it is read, so nothing is fetched.

## [1.13.18] — 2026-12-25

### Changed
- The keyboard's sync button now does what turning the keyboard switch off
  and on does: the keyboard's whole copy of the clipboard is thrown away and
  written anew, which brings back a list that had stopped updating.

### Added
- The keyboard settings show when the keyboard's copy was last written, how
  many cards of how many clipboard items went over, and how many read back.

## [1.13.17] — 2026-12-25

### Fixed
- Text copied from Safari, Notes or Mail and saved by a shortcut is stored
  as HTML, and the keyboard was never handed HTML items: they did not show
  up on the keyboard at all, even after the sync button. They now go over as
  their plain words.
- Korean in such HTML could be read with the wrong character set and come
  out garbled when copied or dragged out of Island Tray.

## [1.13.16] — 2026-12-25

### Fixed
- The keyboard's clipboard screen now follows Island Tray's clipboard while
  it is open, within a second, instead of showing what was there when it
  was opened.
- Leaving Island Tray right after adding or removing something no longer
  leaves the keyboard's copy unwritten until the app is opened again.

## [1.13.15] — 2026-12-25

### Fixed
- More cases where a keyboard that was already open could keep or write
  back typing history after it was cleared: it now checks for a pending
  clear before remembering a pick and before saving on dismissal.

## [1.13.14] — 2026-12-25

### Added
- A sync button in the keyboard's clipboard screen. It opens Island Tray,
  which hands its clipboard to the keyboard again, removes what was erased
  on the keyboard and syncs with iCloud right away. Back in the other app,
  the open clipboard screen shows the result.

### Changed
- Island Tray syncs with iCloud the moment it comes to the front, instead of
  up to 15 seconds later.

## [1.13.13] — 2026-12-25

### Fixed
- Clearing the keyboard's typing history could be undone by a keyboard still
  open in another app, which wrote its own copy back. Every open keyboard
  now drops its copy.

## [1.13.12] — 2026-12-25

### Added
- Holding a card in the keyboard's clipboard screen shows a red erase button.
  The card leaves the keyboard at once, and Island Tray's clipboard the next
  time the app is opened.

## [1.13.11] — 2026-12-25

### Added
- The keyboard's settings can clear what it learned: everything, only the
  word predictions, or only the hanja picks. Each asks first, and takes
  effect the next time the keyboard opens.

### Changed
- The keyboard's word predictions remember only the words picked from the
  candidates, no longer every word typed.

## [1.13.10] — 2026-12-25

### Changed
- Flicking up on the keyboard's clipboard key shows a gear, not the word for
  settings.

## [1.13.9] — 2026-12-25

### Fixed
- Closing the keyboard's candidate list no longer shows its second row over
  the keys for a moment: the rows fade out before the keys come back, and
  the keys leave before the rows appear when it opens.

## [1.13.8] — 2026-12-25

### Added
- **Haptic strength and key sound volume.** Two sliders in the keyboard's
  settings, off and four steps each. Step 3, the default, is the keyboard as
  it was; step 4 is beyond it: the heaviest tap, and the key sound amplified.
- **Paste in the keyboard's clipboard screen.** A button beside the keyboard
  button types the text the phone itself has copied, without adding it to
  Island Tray first.
- **Flick the clipboard key up for the keyboard's settings.** It opens Island
  Tray on a screen of just those settings, with a button back to the rest.

### Changed
- The keyboard's settings travel with its clipboard list instead of on a
  pasteboard of their own, and the keyboard remembers the last ones it read.
- The keyboard's copy of the clipboard is handed over again every time
  Island Tray comes to the front, not only when it starts.

## [1.13.7] — 2026-12-25

### Changed
- **The keyboard's candidate list rolls open and shut.** Tapping the chevron
  unrolls every candidate down over the keys and rolls it back up, with the
  chevron turning, where it used to swap in an instant. Picking a candidate
  or typing still closes it at once.

### Fixed
- The first row of the opened candidate list was blurred on iOS 26.

## [1.13.6] — 2026-12-25

### Fixed
- **Turning off "Space after a picked word" now takes effect.** The keyboard
  read the switch only when it came up, and a keyboard left on screen while
  the switch was changed never came up again, so it went on adding the space.
  It now asks at each pick.

## [1.13.5] — 2026-12-25

### Changed
- **PNG is now a clipboard setting, not a keyboard one.** A photo added to the
  clipboard board is stored as a PNG (long side up to 4096 px), so copying it,
  dragging it out and picking it in the keyboard all hand over the same PNG.
  Settings → Keep what you copy → Keep photos as PNG, on by default; it
  replaces the Labs switch from 1.13.4. Photos already on the board stay in
  the format they have, and GIFs stay GIFs.

### Fixed
- **A new clipboard item reaches the keyboard right away.** The clipboard
  shortcut now waits until the keyboard has the item instead of leaving it to
  finish in the background, and a card's picture is made once rather than
  again for every card on each change.

## [1.13.4] — 2026-12-25

### Added
- **Photos paste as PNG from the keyboard.** A photo picked from the
  keyboard's clipboard cards is now handed over as a PNG, which text fields
  accept where they refuse HEIC or WebP. A photo whose PNG would be too large
  goes over smaller (4096, 2048 or 1280 px on the long side). GIFs stay GIFs.
  Settings → Labs → Paste photos as PNG, on by default.
- **Space after a picked word.** Picking a completion in the keyboard adds a
  space and shows what usually follows. Settings → Labs → Space after a
  picked word, on by default; hanja picks are unchanged. The keyboard reads
  the switch the next time it comes up.

### Changed
- The keyboard's space key reads 띄어쓰기 instead of 스페이스.

## [1.13.3] — 2026-12-25

### Fixed
- **“Open in SideStore” failed with a bundle ID mismatch.** SideStore takes
  the file name of a linked .ipa as its bundle ID, so the link now points at
  a copy named `com.pikare.islandtray.ipa`. Installing over the app you have
  keeps your tray; there is no need to delete it first.
- Turning the Korean Flick Input switch off while a photo was being handed
  to the keyboard could leave that one copy behind.

## [1.13.2] — 2026-12-25

### Added
- Holding the keyboard's clipboard key opens IslandTray on its clipboard
  board. A tap still shows the cards in the keyboard.
- Picking a candidate in the keyboard now clicks and taps like a key.
- The settings opened from the App Drawer page have a back button to the
  main settings.

### Fixed
- Photos did not reach the keyboard's clipboard cards on a real device: every
  original was handed over in one piece, which was too much at once. The
  keyboard now gets a small list, and each original separately. Open
  IslandTray once after updating so it hands the board over again.

## [1.13.1] — 2026-12-25

### Fixed
- Turning the Korean Flick Input switch off right after the clipboard board
  changed could leave the keyboard's copy behind; it is now always erased.
- The keyboard no longer remembers words typed into address, number or
  sign-in fields.

### Changed
- The Labs footer now says that, while the switch is on, other apps installed
  under the same signing account as IslandTray could read the keyboard's copy
  of the clipboard board.

## [1.13.0] — 2026-12-25

### Added
- **Korean flick keyboard (Labs, off by default).** IslandTray now carries a
  keyboard, “휙 한글”: a 10-key Korean layout where every key is a flick instead
  of a multi-tap, with hanja conversion, word completion and next-word
  suggestions, a space-bar trackpad, and the stock number and English layouts.
  Turn it on in Settings → Labs → Korean Flick Input, then add it in iOS
  Settings → General → Keyboard → Keyboards and allow Full Access.
- **The clipboard board inside the keyboard.** The keyboard's clipboard key
  swaps the keys for the app's clipboard board as a row of cards (the newest
  20 texts and images). Tapping a text card types it; tapping an image card
  puts the image on the system clipboard, ready to paste. It works on a free
  re-sign too: the board reaches the keyboard without an App Group. Turning
  the Labs switch off erases what was handed to the keyboard.

## [1.12.0] — 2026-10-04

### Added
- **The App Drawer syncs through iCloud Drive too.** With sync on, the
  drawer's shortcuts, their custom icons and the background image go through
  the same sync folder as the tray, with no extra setup. The drawer is one
  list, so the device that edited it last wins; the Sync Details log shows
  when it was uploaded or taken from another device.

### Fixed
- On iPad, the app can now be resized freely in Split View, Slide Over and
  Stage Manager instead of being held at a fixed window size.

## [1.11.0] — 2026-10-03

### Changed
- **App Drawer widgets** are now a grid of square tiles filled from the top
  left with as many apps as the drawer has — up to nine (small: 3×3, medium:
  5×2, Lock Screen rectangle: one row of four), names hidden.
- Long-press the widget and choose *Edit Widget* to set how many icons it
  shows (1–9).
- Every tile opens its app. Medium tiles open the target directly; on the
  small widget and the Lock Screen rectangle, where iOS allows only one link
  per widget, a tap goes through IslandTray for a moment and then opens the
  target.
- The island itself still shows the first six drawer apps; the seventh to
  ninth ride along for the widgets. Right after updating, those three may
  show plain symbols until the island has drawn the drawer once.

## [1.10.0] — 2026-10-03

### Added
- **App Drawer widgets.** The island's app drawer is now available as a Home
  Screen widget (small: four icons, tap for the drawer; medium: six tiles,
  each launching directly) and as a Lock Screen widget (rectangular and
  circular, tap for the drawer). Works on the AltStore / SideStore build too:
  the widget shows whatever the island last drew, so it fills in the first
  time the island is refreshed after the drawer is turned on.

### Fixed
- A file or folder that was still in iCloud Drive, not yet on the device, is
  now downloaded before it is taken into the tray — from a drop, the share
  sheet, a shortcut or the Files inbox. It used to arrive as an empty
  placeholder, and because of that the "same file is already in the tray"
  check never recognised it either.
- While a drop is still being taken in, the tray says so.

## [1.9.6] — 2026-09-30

### Fixed
- On the AltStore / SideStore build, the Lock Screen app-drawer icons could
  revert to plain SF Symbol link glyphs a short while after they appeared,
  whenever the tray held an item. Those builds carry the drawer icons inside
  the Live Activity content state as an atlas, and the combined tray+drawer
  atlas was a JPEG — at that byte cost it overran ActivityKit’s 4096-byte
  state limit as soon as a tray item was present, so `withDrawer` shed every
  drawer icon to its symbol. The combined atlas is now WebP, like the
  empty-tray drawer atlas already was (about half the bytes), so the icons fit
  and stay.

## [1.9.5] — 2026-09-30

### Fixed
- “Can’t read the tray: items.json … you don’t have permission”: the tray’s
  files were written under a protection class that could leave them
  unreadable while the device is locked, so the Live Activity’s background
  refresh failed to read them. They are now written so they stay readable
  once the device has been unlocked once since boot.
- Photo thumbnails were blank on the Lock Screen for the same reason (other
  items were fine because they draw an icon that needs no file). Thumbnails
  and drawer icons now stay readable while locked too.
- The fix is re-applied to files earlier builds already wrote, so it takes
  effect on the next launch without waiting for anything to change.

## [1.9.4] — 2026-09-30

### Labs — App Drawer
- The half island (the small circle when the Dynamic Island is shared with
  another app) now shows the weekday under the date — “9/30” over “목” —
  matching the way weather mode stacks the temperature under its icon.
- The island date now follows the language the app is shown in when the
  language setting is “System”: a Korean device gets “9/30 목” (Korean
  weekday) instead of the English “SEP 30 THU”.

## [1.9.3] — 2026-09-30

### Fixed
- The app had no launch screen, so on device iOS drew it in a scaled-up
  legacy canvas — everything looked oversized and low-resolution. It now
  renders at the device’s native resolution.

## [1.9.2] — 2026-09-30

### Localization
- New: a full Korean (한국어) localization. Pick it under Settings →
  Language, or leave the language on “System” and it follows a Korean
  device automatically.

## [1.9.1] — 2026-09-29

### Labs — App Drawer
- Fixed: the half island (the small circle when the Dynamic Island is shared
  with another app) showed a bare day-of-month such as “30”; it now shows the
  month too, “9/30”.
- Fixed: in weather mode the half island showed only the weather icon; the
  temperature now sits under the icon, matching the compact face.

## [1.9.0] — 2026-09-28

### Live Activity
- New setting to hide the Live Activity on the Lock Screen entirely. The Dynamic
  Island keeps working; only the Lock Screen presentation is removed.

### Labs — App Drawer
- Fixed: when the Dynamic Island is shared with another app, IslandTray's half
  (the small circle) showed the tray count “0” instead of the date or weather
  while the tray was empty. It now shows the empty-state face.
- New setting to choose whether that half island shows the date or the weather.
  Default: date.

## [1.8.4] — 2026-09-25

### Labs — App Drawer
- Fixed: opening the drawer from the Dynamic Island / Live Activity now reliably
  starts with the chrome hidden. An incidental redraw (such as the update prompt
  appearing) could bring it straight back.
- Fixed: tapping an empty spot now reliably brings the chrome back. The tap was
  not registering on the grid’s empty area at all.

## [1.8.3] — 2026-09-25

### Labs — App Drawer
- The “App Drawer” title is back, and now hides and reappears together with the
  rest of the chrome.
- Opening the drawer from the Dynamic Island / Live Activity now starts with the
  chrome already hidden, for a cleaner full-screen view. Opening it from the tab
  bar still shows the chrome briefly before it fades.

## [1.8.2] — 2026-09-25

### Labs — App Drawer
- The App Drawer page now reads like a home screen: its title is gone, and the
  top-bar buttons and the tab bar fade away after a few seconds. Tap an empty
  spot to bring them back.

## [1.8.1] — 2026-09-25

### Weather
- Changing the weather location (pinning a new spot, or switching between
  current location and a pin) now refreshes the Dynamic Island right away. It
  used to keep showing the old location's temperature for up to half an hour.

## [1.8.0] — 2026-09-25

### Labs — App Drawer
- The background image can now be framed with a pan-and-zoom crop when you pick
  it, the same as custom icons.
- The background colour palette now includes black (the default) and remembers
  your recent colours, with a “Default” button that resets to black.
- Picking a background colour now clears any background image, so the colour
  shows instead of the photo staying on top.
- Background changes apply immediately instead of after a short delay.

### Weather
- Switching between °C and °F now converts the temperature at once; it used to
  keep the old number until the next refresh.
- Pick the weather location on a map with a pin instead of typing a city name.
- The Dynamic Island temperature refreshes roughly hourly on its own, without
  opening the app. (iOS decides the exact timing; a pinned location always
  updates, auto-location may not in the background.)

## [1.7.0] — 2026-09-24

### Labs
- **App Drawer** is a new Labs toggle (off by default; on, nothing else
  changes about the tray or clipboard). Turn it on and a full-screen drawer of
  shortcuts sits under the tray. Add an entry for an installed app, a
  Shortcuts shortcut, a URL scheme, or a web link — picking an installed app
  is TrollStore-only, the other three kinds work on the free build too. Each
  entry can carry its own custom icon, and the drawer can have a background
  image.
- When the drawer is empty it shows the date and current weather, from
  [Open-Meteo](https://open-meteo.com/) for your location if you allow it, or
  a region you pick by hand instead.
- The drawer is its own tab now, first in the bar (App Drawer · Tray ·
  Clipboard · Search), shown while the Labs toggle is on. Labs moved to its own
  page in Settings, just above the import log.
- The gear on the drawer page now opens that Labs page directly, so every
  drawer option — names, weather, Lock Screen, background colour and image —
  lives in one place instead of a separate background-only sheet.
- Tapping a drawer icon runs it; long-press to edit. Picking a custom icon
  opens a square crop you can pan and zoom.
- Fixed: turning the drawer on put an unknown folder into the tray, and after
  deleting it nothing added to the drawer reached the Dynamic Island. The
  drawer's data no longer lives in the Files-app folder.
- Island: no stray arrow on an empty tray. With items, the left arrow on the
  first page opens the drawer and the right arrow comes back. The compact
  date and weekday are centred.
- Fixed: tapping a shortcut in the expanded island only opened IslandTray.
  A Live Activity link always opens its own app, so the app now passes the
  shortcut's URL on.
- The left arrow into the drawer now always shows on the tray's first page
  while the drawer is on — before, it vanished when the tray's thumbnails
  left no room for the drawer's data, or the drawer had no shortcuts yet.
- The drawer arrow switches the island at once (it no longer waits on a
  weather refresh).
- Sharper drawer icons in the island. On the TrollStore build (shared App
  Group) the icons are written as full-resolution files the island reads
  directly, free of the 4 KB content limit. On the AltStore build they
  travel inside that limit as the sharpest JPEG that fits. (Nightly 4/5
  sent HEIC, which the device drew as grey placeholders.)
- Fixed (Nightly 4): the whole island and Lock Screen showed grey
  placeholders. The widget decoded the icon strip again for every tile; it
  now decodes it once per render.
- Turning app names off in the drawer settings now hides them in the island
  too, and the icons get bigger.
- Drawer: long-press an icon and drag it to rearrange; ↑↓ sorts by name,
  oldest or newest added.
- The island's drawer has no "…" tile any more: tap its empty space to open
  the drawer tab (on the tray face, the tray tab).
- Tapping a tray thumbnail in the island (or on the Lock Screen) opens that
  item's preview in the app.
- New toggle: *Always show drawer on Lock Screen* — the Lock Screen activity
  shows the drawer's first six icons whatever the tray holds.

### Toolbar
- In a narrow window (iPad Slide Over) the toolbar buttons that do not fit
  appear in the overflow menu with their names.

### Updates
- Turning on *Keep reminding about important updates* now also sends a
  one-time system notification the first time an important update is found,
  in addition to the launch alert. Off is unchanged: told once, no
  notification.

## [1.6.2] — 2026-09-24

### iCloud Sync
- Another device's changes show up faster. While the app is open it now looks
  at the folder every 15 seconds instead of 30, and the moment it has asked
  iCloud for a new entry it checks again in a few seconds rather than waiting a
  whole cycle to read it — so a new item no longer sits behind two full
  intervals before it appears.

## [1.6.1] — 2026-09-24

### Settings
- The setup guide reads more clearly. The note on why the automation is needed
  now leads the steps it explains, instead of standing alone under its own
  header, and that section is titled for what it does — *Keeping the Dynamic
  Island always on* — rather than a bare *Setup steps*.
- Status now sits right after Appearance.

## [1.6.0] — 2026-09-24

### iCloud Sync
- **iCloud Sync** is now a regular feature, at the top of Settings (it was
  under Labs in 1.6.0 Nightly 1). Still off by default: off, the tray and
  clipboard stay on this device; on, choose the same folder in iCloud Drive on
  each device and both lists are shared through it. Works on a free account.
- An item from another device shows a cloud and downloads when tapped; a bar
  under the board shows sync progress, with the details one tap away.
- Deleting an item deletes it on every device. Turning sync off, disconnecting
  or changing the folder deletes nothing.

### Settings
- New order: iCloud Sync, Updates, Behaviour, Appearance, Setup, Status,
  Import log.
- Each one-click shortcut install now sits in the section of the guide it
  sets up (share sheet, clipboard).
- Updates has an *Open the Releases Page* link that is always there, up to date
  or not, for release notes and older builds.

## [1.6.0-nightly.1] — 2026-09-23 · Nightly

A preview build, published as a pre-release. The app's update check only
follows stable releases, so it will not offer this build or move anyone onto
it.

### Labs
- New *Labs* section in Settings, with **iCloud Sync** (off by default). Off,
  the tray and clipboard stay on this device, exactly as before. On, choose the
  same folder in iCloud Drive on each device and both lists are shared through
  it. Works on a free account; no iCloud entitlement is needed.
- An item from another device shows a cloud next to its name and downloads
  when tapped. A bar under the board shows a sync or download in progress; tap
  it for the details (folder, last sync, uploads waiting, activity log).
- Deleting an item deletes it on every device. Turning sync off, disconnecting
  or changing the folder deletes nothing.

## [1.5.0] — 2026-09-23

### Updates
- New setting *Keep reminding about important updates* (on by default). Turn
  it off and an important update is offered once, with "Don't Show Again",
  like any other.

### Clipboard
- Dragging an item out of the clipboard board no longer removes it, whatever
  the export settings say: it is a clipboard, so it stays to be pasted again.
  Only the tray moves items.

## [1.4.0] — 2026-09-23

### Shortcuts
- Adding through ShareToTray or ClipboardToTray no longer ends in an "Added"
  dialog: the Dynamic Island expands for a moment with a green check (and the
  alert's sound/haptic) instead. A dialog appears only when something could
  not be added or there is no island to show it on.
- Every action in the two shortcuts now carries a fixed identity, so the
  "Always Allow" you tap on the sharing question is remembered. It was asked
  again for each new item because the permission is kept against the identity
  of the action that asked, and the actions had none.
- On iOS 27, the clipboard shortcut carries a screenshot automation: turn it
  on once and every screenshot you copy lands on the clipboard board by
  itself. Settings explains the two switches. (Signing on macOS 26 strips the
  automation out of the shipped file; the build says so when it does.)

### Search
- Search by contents too: what a text item says, and the words recognised in
  images (OCR). Choose *All*, *Names* or *Contents* at the top left of the
  search screen.

### Updates
- An important update — an urgent fix, or a version that changes how the app
  works — says so and keeps saying so until the app is updated. Ordinary
  updates are still offered once and can be dismissed for good.

## [1.3.1] — 2026-09-22

### Fixed
- Folders: the copy out of Files is a coordinated read, so the Files app
  materialises the folder's contents for it, and a folder whose provider only
  hands over its URL is taken in too. A drop that still fails says why in
  Settings → diagnostics.

### Share sheet
- The share-sheet shortcut accepts folders.

## [1.3.0] — 2026-09-22

### Tray
- Folders can be put in the tray and taken out again as folders: drag one in
  from Files, or save it to *On My iPhone → IslandTray*. A folder is one item
  with a folder icon, its own group and filter, and the total size of what is
  inside; dragging it out hands over the whole folder.

## [1.2.0] — 2026-09-21

### Clipboard
- Tap an item's name to copy it back to the system clipboard; swipe a row
  right for Copy, or all the way to copy at once; in the grid, Copy is in the
  long-press menu. Works for images and files as well as text.
- The clipboard shortcut says “Added to the clipboard”, not “to the tray”.

### Fixed
- Adding through the share-sheet shortcut updates the Dynamic Island at once,
  instead of the next time the app is opened.

## [1.1.5] — 2026-09-21

### Fixed
- 1.1.4 was built without the two shortcuts, so the install buttons in
  Settings did nothing. They are back.

## [1.1.4] — 2026-09-21

### Changed
- *Remove from the tray once taken* and *Also delete the original file* are
  now two separate settings, both off by default. Deleting the original no
  longer requires removing the item from the tray.

### Fixed
- Dragging an item out is always offered as a copy, so the Files app shows
  the "+" instead of treating the drop as a move.

## [1.1.3] — 2026-09-21

### Changed
- The install page moved to GitHub Pages
  (<https://pikare02.github.io/IslandTray/>); the update popup opens it there.

## [1.1.2] — 2026-09-21

### Fixed
- Files of a type iOS does not know (an `.ipa`, for example) can be dragged
  into the Files app again; they were offered under a temporary type that
  Files refused, so the "+" never appeared.

## [1.1.1] — 2026-09-21

### App
- The update popup on launch gains *Don’t Show Again for This Version*; a
  later release is still offered.

## [1.1.0] — 2026-09-21

### App
- Checks GitHub for a newer release on launch and offers the install page;
  turn it off in Settings → Updates, or check by hand there.

### Changed
- *Remove from the tray once taken* is now off by default (copy, not cut).
  An existing choice is kept.

## [1.0.0] — 2026-09-21

The first release.

### Tray
- Drag files, photos, videos and text in from any app; items are copied into
  the app, so they outlive their source.
- Drag them out again, several at once by tapping more cards with a second
  finger.
- Grid or list, switched from the toolbar; sort by name, date or size, group by
  kind, filter by kind and age, and search across both boards.
- Select several to share or delete; swipe a row left to delete it, or swipe
  all the way to delete at once.
- Optionally remove an item once another app has taken it (cut instead of
  copy), and delete the original too when it really was moved.
- Asks before taking in a file the tray already has.

### Dynamic Island
- A Live Activity showing the count, thumbnails and filenames, with buttons to
  page through the items.
- Kept up past iOS's eight-hour limit by a Shortcuts automation; optionally
  shown even when the tray is empty.
- Follows a shortcut's additions immediately, even with another app in front.

### Getting things in
- Share extension (paid accounts) and a ready-made share-sheet shortcut (free
  accounts), both installable from inside the app.
- *Save to Files → On My iPhone → IslandTray* is taken in the next time the app
  opens.
- A clipboard board, fed by a ready-made shortcut for the Action button or a
  back tap. Formatted text keeps its formatting for apps that support it and
  pastes as plain text elsewhere.

### App
- English and Japanese, light/dark theme, and a highlight colour of your own.
- Unsigned `.ipa` builds for TrollStore (`Release`) and AltStore / SideStore
  (`Free-Release`).

[1.3.1]: https://github.com/Pikare02/IslandTray/releases/tag/v1.3.1
[1.3.0]: https://github.com/Pikare02/IslandTray/releases/tag/v1.3.0
[1.2.0]: https://github.com/Pikare02/IslandTray/releases/tag/v1.2.0
[1.1.5]: https://github.com/Pikare02/IslandTray/releases/tag/v1.1.5
[1.1.4]: https://github.com/Pikare02/IslandTray/releases/tag/v1.1.4
[1.1.3]: https://github.com/Pikare02/IslandTray/releases/tag/v1.1.3
[1.1.2]: https://github.com/Pikare02/IslandTray/releases/tag/v1.1.2
[1.1.1]: https://github.com/Pikare02/IslandTray/releases/tag/v1.1.1
[1.1.0]: https://github.com/Pikare02/IslandTray/releases/tag/v1.1.0
[1.0.0]: https://github.com/Pikare02/IslandTray/releases/tag/v1.0.0
