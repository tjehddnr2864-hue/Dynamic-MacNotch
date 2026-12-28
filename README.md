# Dynamic MacNotch

**Turn your MacBook's notch into a Dynamic Island.**
Live activities, media controls, HUDs, alerts, a file tray and more — all animated in and around the notch.

[한국어 설명은 아래에 있습니다 ↓](#한국어)

---

## Requirements

| | |
|---|---|
| **Mac** | Apple Silicon (M1 or later: M1 · M2 · M3 · M4 and their Pro/Max/Ultra variants) |
| **macOS** | macOS 14 Sonoma or later (Sonoma 14, Sequoia 15, Tahoe 26 and newer) |
| **Display** | Best on MacBooks with a notch (14"/16" MacBook Pro 2021+, MacBook Air 2022+). Macs without a notch (M1 MacBook Air/Pro 13", iMac, Mac mini, Mac Studio, external displays) get a virtual notch centered in the menu bar. |
| **Intel Macs** | Not supported (the build is arm64 only). |

## Installation

1. Download `Dynamic-MacNotch-x.y.z.zip` from [Releases](https://github.com/tjehddnr2864-hue/Dynamic-MacNotch/releases) and unzip it.
2. Move **Dynamic MacNotch.app** to your **Applications** folder.
3. The app is ad-hoc signed and not notarized by Apple, so macOS blocks it the first time:
   - Open it once, then go to **System Settings → Privacy & Security** and click **Open Anyway**, **or**
   - run `xattr -dr com.apple.quarantine "/Applications/Dynamic MacNotch.app"` in Terminal.
4. On first launch the **Welcome / Permissions** window opens. Allow the permissions for the features you want (see below).

To verify the download, compare it with the `.sha256` file attached to the release: `shasum -a 256 Dynamic-MacNotch-x.y.z.zip`.

### Updating
After an update, click the document icon on the "Updated" alert to see what changed. From 1.0.1 the app **updates itself**: it checks GitHub once a day, verifies the download (SHA-256, code signature, bundle ID, newer version; from 1.5.9 also an Ed25519 update signature made with the developer's key), replaces itself and relaunches. Check manually from **right-click the notch → Check for Updates…**, or turn it off in Settings → General.
To update by hand, quit the app, replace it in Applications, and open it again.
If the control permission (see below) or Input Monitoring stops working after an update, remove Dynamic MacNotch from that list in System Settings (−) and allow it again.

## Permissions

The permission that lets the app control your Mac has a different name in each macOS version:

| macOS | Name in System Settings → Privacy & Security |
|---|---|
| 27.3 and later | **System & App Protection Override** |
| 27.0 – 27.2 | **Device Control and Data Access** |
| 26 and earlier | **Accessibility** |

On macOS 27.3 and later, add Dynamic MacNotch with the **+** button and turn on **Control Your Entire Mac and All Apps**. If you allow only some apps, the volume/brightness HUD may not work, and calls and YouTube work only for the apps you chose. Permissions you allowed before updating macOS stay in effect.

Every permission is optional — without one, only the matching feature turns off. Manage them anytime from **right-click the notch → Permissions…**.

| Permission | Used for |
|---|---|
| System & App Protection Override (formerly Accessibility) | Replacing the volume/brightness HUD, stopping screen recordings, detecting file drags, answering/ending calls, recognizing YouTube in a browser |
| Input Monitoring | Intercepting the brightness and volume keys |
| Screen & System Audio Recording | Detecting that the screen is being recorded |
| Camera | The camera mirror on the Home screen (off until you click it) |
| Calendars (Full Access) | Today's events and upcoming-event alerts |
| Bluetooth | Accessory connections and battery levels |
| Location Services | Showing the connected Wi-Fi name (macOS requires this for SSIDs) |
| Automation (Music, Spotify) | Media control, favorites, lyrics |
| Focus Status | Showing when a Focus turns on/off |
| Full Disk Access | Showing the Focus *name and icon* (Work, Sleep, …) |
| Files & Folders | Watching Downloads, saving screenshots to Desktop |
| Open at Login | Starting automatically when you log in |

## How it works & how to use it

### The notch
The notch has four states and morphs between them with spring animations:

- **Idle** — looks like the normal notch (it grows slightly on hover, optional).
- **Compact** — widens left and right: an icon on the left, a value on the right (e.g. 🔋 `82%`).
- **Detail** — a larger card under the notch with a title and subtitle, used for important alerts.
- **Expanded** — the Home screen or a full popup (music, timer, download…).

When two compact alerts follow each other, the notch briefly tucks in and comes back out with the new one.

### Gestures
| Action | Result |
|---|---|
| **Long-press** the notch (default 0.35 s) | Opens Home, or the popup of the activity currently shown (e.g. the music player) |
| **Force click** (Force Touch trackpad) | Opens immediately |
| **Click** a compact activity | Opens its app or page (battery → Battery settings, timer → timer, …) |
| **Two-finger swipe left/right** while open | Switches Home pages (or click the dots under the notch) |
| **Two-finger swipe up** while open | Closes |
| **Two-finger swipe up / down** on a compact live activity | Hides / shows live activities |
| **Two-finger swipe left / right** while music shows | Next / previous track (does nothing if the app or video has no next/previous) |
| **Right-click** the notch | Menu: Open Home, Hide Content (same as swiping up with two fingers; Show Content brings it back), Settings, Permissions, Preview alerts, Restart, Quit |
| **Hover** | Optional: grow slightly, or open on hover (Settings → Notch Controls) |

### Home (9 pages)
Reorder the pages or turn features off in **Settings → Home Features**. A feature that's off disappears from the notch and stops running in the background. AirDrop & Tray can also be hidden from Home while dragging files to the notch still works.

1. **Camera** — a mirror using your FaceTime camera. It stays off until you click it; when it turns on, the notch grows for a bigger picture, and it shrinks back when you turn it off, close the notch or change pages. Choose the camera (built-in, a connected camera, or a nearby iPhone through Continuity Camera) in Settings → Home Features, or with the switch button at the top left of the camera view.
2. **Timer** — set hours : minutes : seconds by **clicking a field and typing** (Tab/Enter moves on, Esc cancels; clicking the background confirms, an empty field becomes 00) or by **two-finger scrolling** over a field. While running, a ring shows progress; it pauses/resumes/cancels from the notch and alerts with a sound when done.
3. **AI Usage** — 5-hour and weekly limits for **Claude, ChatGPT (Codex) and Gemini**, with reset times. Sign in to each website once in Settings → Live Monitoring; sign-in data stays in the app's own web storage. For each service, choose what the left and right sides show: any limit your plan has (5-hour, weekly, or a model's own limit such as Claude's Fable weekly limit) or the service mark; an item picked on one side can't be picked on the other. Automatic shows 5-hour on the left and weekly on the right, and plans with a single limit (for example Claude Ultra, weekly only) show the service mark on the left. Optionally **keep it in the notch**: 5-hour on the left, weekly on the right, as text or rings. Services with a single limit (e.g. ChatGPT Free's 30-day limit) show one bar, and the notch shows that limit with the time to reset. If AI usage is the only live activity, long-pressing it opens Home on this page (swipe or use the dots for the other Home pages); with other live activities it opens in the live-activity popup. Choose how often it refreshes (1, 2, 5 or 10 min). When it isn't kept in the notch, nothing runs in the background: it refreshes only when you open the page. While a higher-priority live activity covers it, refreshing pauses and resumes once it's visible again. It also pauses once you've hidden the live activities (two-finger swipe up) for a full refresh interval, and resumes when you bring them back. Each refresh runs in a short-lived helper process, so the web memory is released right after.
4. **System Monitoring** — CPU, GPU, memory and network, read on this Mac and sent nowhere. Its Home page and long-press popup show graphs for CPU, GPU and network, and memory split into app, compressed and wired, with swap. Values are read only while they are visible.
   - **Live Monitoring** (Settings → Live Monitoring): keep AI usage, System Monitoring or both in the notch. For System Monitoring, pick what the left and right sides show; with Both, each side can show an AI limit or a resource. Each display can show a different one, and choosing Both combines them. Resource refresh: 1, 2, 5 or 10 seconds.
5. **Memo** — a simple text memo: a fixed title on top and a scrolling body below. Click the title or body to type (it continues where you clicked); ⌘A, ⌘C, ⌘V, ⌘X and ⌘Z work. It saves automatically as you type and when you leave, and reopens where you left off. The list icon (top right) slides the memo over and shows your memos on the right third; click one to open it, right-click to delete. Memos are kept on disk, not in memory: a few seconds after the notch closes they're unloaded, and they're read again only when you open the memo page.
6. **Today** — your remaining events today; click one to open it in Calendar. Optional alert N minutes before an event starts. Optionally keep the next event in the notch (its start time, or its end time while it's on).
7. **AirDrop · Tray**
   - **Click** the AirDrop or Tray box to choose files; **or drag files** onto the notch — while dragging, the boxes only act as drop zones. If AI Chat is on too, see item 8 for switching screens.
   - Dragging a file toward the top of the screen opens the notch *before* you reach the edge, so Mission Control doesn't trigger.
   - Tray files: click / ⌘-click / ⇧-click to select, drag across empty space to select with a rectangle, or use the arrow keys (⇧ extends, ⌘ adds the next file, ⇧⌘ extends to the end, ⌘A selects all), double-click to open, **drag them out** to attach anywhere (they leave the tray), right-click for Open / Show in Finder / AirDrop / Remove. `+` adds more, the trash button clears.
   - Options: keep copies in the tray, auto-clean after 5, 10 or 30 minutes, 1 hour, 1 day or 7 days.
8. **AI Chat** (off by default; turn it on in Settings → AI Chat) — ask **Claude, GPT or Gemini** from the notch with **your own API key**. Meant for quick, light questions, not as a replacement for a full chat app. Usage is billed to your key by each company, separately from any subscription. Answers support Markdown, clickable links and LaTeX; you can copy them. Web search is used only when a question needs it. Chats are named and saved like memos, and you can write your own answer instructions. Attach **images (up to 4), a PDF (10 MB, 30 pages), text files (200 KB) or Word files** with the paperclip, ⌘V or drag and drop. Attachments are saved with the chat; on a follow-up a file is sent again only when your question points at it or the AI asks to read it, and each send uses tokens. Word files keep only their text. Answers are shaped for the notch: the conclusion comes first, tables are used only when you ask (up to 3 columns), and wider ones appear as lists. Dragging a file to the notch opens the screen chosen in Settings → General; with both AirDrop · Tray and AI Chat on, move the cursor to the vertical bar beside the notch while holding the file to switch between them.
9. **Translate** (off by default, macOS 15 or later; turn it on in Settings → Translate) — translates on your Mac with **macOS's built-in translation**: no API key, no cost, and your text isn't sent anywhere. Type on the left and press **Translate (⌘↩)** to see the result on the right, where you can select and copy part of it but not edit it. Each box has a copy button. Choose languages at the top (the input side has **Detect Language**); the ⇄ button swaps only the two languages, not the text. If what you typed looks like a different language than the one you chose, **Change input to …** appears below. Up to 5,000 characters. A language must be downloaded once in System Settings → General → Language & Region → Translation Languages; **Download** in the notch opens it. Saving works like memos: by default **+ New Translation** saves the current one to the list (or discards it, if you choose), **Auto-save** saves every translation, and **Auto-delete** never saves and clears the screen right when the notch closes or 1–30 minutes later. Settings → Translate also chooses whether the page reopens on the last translation or a new one, and deletes all saved translations. Translation runs in a small helper process that starts when you open the page and quits 30 seconds after you leave it.

### Music
- Works with **all apps** (Safari/YouTube, Chrome, Spotify, Apple Music, …) or only Apple Music / Spotify (Settings → Media).
- **Compact**: album art on the left, an animated waveform tinted by the artwork on the right.
- **Song change**: a short card with the new song (optional; by default only for Apple Music and Spotify).
- **Player** (long-press while music shows):
  - Scrolling title, artist, waveform; click the artwork to open the source app.
  - Progress bar: drag to seek. Hovering makes it slightly thicker; while you hold it, it grows and the times slide outward.
  - Previous / Play-Pause / Next — the artwork flips to the new song (opposite directions for next/previous).
  - ⭐ **Favorite** — synced with Apple Music's Favorite.
  - **Output** icon (MacBook speakers, headphones, AirPods, display, AirPlay…): **click** to pick an output (paired Bluetooth headphones that aren't connected are listed too and get connected); **long-press** to show a volume bar under the controls.
- Hides N seconds after pausing (optional).
- When two apps play at the same time, the one that **started first stays** in the notch; when it pauses or stops, the notch switches to the other one. Settings → Media → **Source** chooses what shows: **All Media**, or any of Apple Music, Spotify and YouTube (all of youtube.com, or music.youtube.com only). macOS doesn't say which site a browser is playing, so for YouTube the app reads the browser's window and tab titles ("… - YouTube", "… | YouTube Music") with the control permission (see [Permissions](#permissions)); nothing is stored. Sources you didn't turn on never replace what's showing.

### Phone calls
Calls from your iPhone (Continuity) and FaceTime audio calls appear in the notch.
- **Incoming** — the notch expands with the caller (saved contact name, otherwise the number; long numbers scroll) and red **Decline** / green **Accept** buttons. **Swipe up with two fingers** to tuck the card away without declining — a small ringing indicator stays; click it to bring the card back.
- **On a call** — call time on the left, a voice waveform on the right.
- **Long-press** — the caller's avatar and name, **Mute** and **End** buttons. While muted the waveform stops, like paused music.
- Uses the control permission to read macOS's call banner and press its buttons (the system call service is reserved for Apple apps). Turn it off in Settings → Calls.

### System HUD replacement
Volume, display brightness and keyboard brightness keys show a notch HUD instead of the macOS one: icon on the left, value on the right as a number, bar or ring. Display brightness can instead show nits (a small "nit" above the number) on the built-in display. On macOS 26 and later, the **Liquid** design shows volume and brightness in a Liquid Glass pill below the notch instead: the notch tucks its content in, a drop hangs from the notch and falls into the pill, and it flows back in reverse while the notch content returns; it shows a 16-segment bar or a number, with adjustable brightness (black to white) and transparency (from a fully blurred inside to a clear one, keeping the Liquid Glass rim). The volume HUD can show the output device icon. Changes made in Control Center can be shown too.

### Alerts
- **Network** — Wi-Fi on/off, connected/disconnected (with network name), **VPN** connected/disconnected (system VPNs and app VPNs like NordVPN/WireGuard; can keep showing the icon and the connected country while connected), personal hotspot (can stay pinned), and a card when every network is lost.
- **Bluetooth** — accessory connected with a device-specific icon (AirPods models, headphones, mice, keyboards, game controllers) and battery (AirPods: L/R/case). Battery shown as percent, ring or both; under 15% turns red. iPhone/iPad are ignored.
- **Focus** — the mode's own icon and color when it turns on; the same icon, translucent, when it turns off. Can stay pinned while on.
- **Battery** — charger connected (level + ⚡ and time to full), fully charged, low battery warning (threshold configurable). While actually charging, the notch can keep showing the battery % on the left and the time to full (from macOS) on the right. It isn't shown when fully charged, or when charging is paused and the Mac runs on the adapter (charge limit / Optimized Battery Charging).
- **Downloads** — progress for Safari, Chrome and Firefox downloads in your downloads folder (Downloads by default; change it in Settings → Downloads, plus extra folders); a **Show in Finder** button when done.
- **AirDrop** — sending progress and result; an alert when files arrive.
- **Screenshots** — after ⌘⇧3 / ⌘⇧4 / ⌘⇧5 (to clipboard or file) a preview card appears: **Copy**, **Save** (as `Screenshot_YYYY_MM_DD_HH_MM_SS`, PNG or JPEG, Desktop or a folder you choose), **Delete**, **AirDrop** or **Tray**, or drag the thumbnail into another app. Choose AirDrop or File Tray for that button in Settings → Screenshots → Send button. A clipboard screenshot sent to the tray is kept as a PNG, and goes to the Trash when it leaves the tray.
- **Screen recording** (⌘⇧5, QuickTime) — choose in Settings → Screen Recording: a **brief alert** when recording starts, or **keep showing** a red dot on the left and the recording time on the right. **Click the red dot** (left side) to stop and save (macOS saves the file as usual); long-press opens the recording page, where the stop icon does the same and then shows **Recording Saved** with a **Show in Finder** button. Set the folder it opens (Desktop by default) in the same page to match where macOS saves your recordings.

Every alert can be **compact or detailed**, and durations are configurable. **Long-press a compact alert** to see its detailed card; detailed alerts only respond to a click.

### Live activity priority
When several activities run at once (screen recording, timer, AirDrop, download, music, hotspot, Focus), the one highest in **Settings → Priority** is shown. Reorder with the arrows. Long-press it to open its popup, then use the dots or a two-finger swipe to page through the other live activities (on the music player, the swipe skips songs; use the dots instead). When it closes, the notch again shows the highest-priority one.

### Coding agents (Claude Code · Codex · Antigravity)
When a Claude Code, Codex or Antigravity task finishes, the notch shows **Done**; click it to bring up the app it ran in (Terminal, VS Code, Claude, Codex…). No alert appears if you're already looking at that app. Choose Compact (icon and Done) or Detailed ("Claude Code · project" plus the finished task, i.e. your last request). Turn it on in Settings → Coding Agents with **Connect**: this adds a Stop hook to `~/.claude/settings.json` (Claude Code) or `~/.gemini/config/hooks.json` (Antigravity, keeping your other hooks), and sets `notify` in `~/.codex/config.toml`. If Codex already had a `notify` command, that command still runs, and Disconnect restores it. A backup (`.dynamicmacnotch.bak`) is kept before the first change.

**Live activity.** While an agent works, the notch shows its icon on the left and **Thinking** or **Working** on the right (Settings → Coding Agents → Live Activity; its place follows **Agent Activity** in Live Activity priority). Long-press it to see each session's current step, the agent's own description of what it's doing (or the command or file), and the steps just before; click it to open the app. In Claude Code these hooks run asynchronously, so the agent never waits.

**Answer questions from the notch.** When an agent stops to ask you something, **Question** (or **Allow?**) stays in the notch. Click it to jump to the app and answer there, or long-press it to pick an option, or type your own answer in the last field and send it; the answer goes straight back to the agent. Nothing shows while you're already looking at that app, and after 10 minutes the question goes back to the agent's own screen. Claude Code: multiple-choice questions (AskUserQuestion) and permission prompts. Codex: permission prompts only (it has no hook for answering questions); trust the hook once with `/hooks` in Codex. Antigravity: questions are shown, and you answer in Antigravity. Connecting adds PreToolUse and PermissionRequest hooks for Claude Code, `~/.codex/hooks.json` for Codex, and question hooks to Antigravity's hooks file; an earlier connection shows **Reconnect** to add them. Questions are passed through a private folder on this Mac only. Approvals the Claude app asks for in its own card, such as computer use, can't be answered in the notch: it shows **Approve**, and clicking opens the app.

**Next steps after a task.** When the Claude app suggests next steps as a task finishes, the finished alert says **Long-press for options**. Long-press it, pick one, and Claude carries on. The pick is passed on by a hook, which Claude doesn't treat as approval, so it may still ask before steps that need it; **Open Claude** takes you to the app instead. With no suggestions you just get the usual alert. If you connected Claude Code earlier, press **Reconnect** once.

### Multiple displays
The notch stays on one display until you choose otherwise. **Settings → Displays** lists every connected display plus **All Displays**. Once two displays are connected, the same page gains per-display options:

- **Live Activity by display:** all Live Activities, one chosen item, **Notch Only**, **No Notch**, or the same as the main display. A display set to No Notch is left out completely, including alerts and interactions.
- **When the chosen item is inactive:** show the main display's Live Activity instead (on by default), or just the plain notch.
- **Alerts:** on the main display only (default) or on all displays with a notch. **Important alerts** (calls, timer done, event alerts, low battery, screen recording) reach every display with a notch unless you turn them off, and you can edit that list.

A long press opens the expanded notch only on that display, and only one can be open at a time. Music, tray files, hidden Live Activities and the last Home page are shared, so a file added on one display is there on the other. If the chosen display is disconnected, the notch moves to another one and returns when it reconnects. While locked, only the main display shows the lock notch.

### Mission Control
The notch shrinks away while Mission Control is open so it doesn't cover the Spaces bar, and comes back when it closes. Alerts that arrive meanwhile keep their full time. App Exposé and Show Desktop don't hide it.

### Lock screen
- Locking shows a padlock in the notch; unlocking swings the shackle open.
- While music plays, a **media widget** appears above your profile picture and password field. Click the artwork for a full-screen player with the album art, controls and **lyrics** (Apple Music; time-synced lyrics from LRCLIB are opt-in). Drag the progress and volume bars to seek or change volume, and click the output icon to switch speakers or headphones. Song info can be hidden. The widget is hidden while the screen saver runs.

### Preview
**Settings → Preview** previews every feature in the notch — network, Bluetooth, Focus, HUDs, battery, downloads, AirDrop, screenshots, screen recording, timer, events, phone calls and the lock screen — without touching your real settings, files or calls. Alerts that can be compact or detailed have a Compact/Detailed switch; the rest are grouped as Compact Only or Detailed Only.
- **Media playback test** plays a test song you can control from the player. Stop it with **Stop Test**; it also stops by itself after 30 seconds without interaction.
- **Stop All Previews** ends everything at once. Each preview fully cleans up after itself (timers, fake items), so nothing keeps running.

### Settings window
The sidebar groups the pages by what you want to do: **App** (General, Displays, Permissions), **Notch** (Notch Controls, Home Features, Priority), **Connections** (Network, Bluetooth, Calls, AirDrop & Tray), **Media & Capture** (Media, Screenshots, Screen Recording, Downloads), **System** (Battery, Focus, HUD, Lock Screen, Calendar), **AI** (Live Monitoring, AI Chat, Translate, Coding Agents) and **More** (Preview, About). Click a group name to fold it.

- **Search** at the top of the sidebar finds any setting in Korean or English, including similar words (volume finds 음량) and Korean initials (ㅇㄹ). Click a result, or press Return for the first one, to jump to that row; it's highlighted for a moment.
- Each page starts with a header card, and each row has a short name with a one-line description below. Longer explanations open with **Details**, and a section you can't change yet says what to turn on.
- Feature pages use the same order: Show → Live Activity → Appearance → Details → Preview.
- The window follows Light and Dark mode and reopens on the page you last viewed. **Show in Dock while open** (Settings → General, off by default) puts the app in the Dock and ⌘Tab while the window is open. Its blur and transparency are set in Settings → General; with Reduce Transparency turned on in macOS, it stays opaque.

### Language
Korean and English. Settings → General → Language (System default / 한국어 / English), then **Restart Now**.

## Privacy

- No analytics, no accounts, no tracking. Settings and tray items stay on your Mac.
- Network access only happens for:
  - **Update checks** (once a day, can be turned off): GitHub's releases API.
  - **Live lyrics** (off by default): the song title, artist and album are sent to [LRCLIB](https://lrclib.net).
  - **Spotify artwork**: the cover image URL that Spotify provides (HTTPS only).
  - **VPN country** (only with the VPN live display on, off by default): while a VPN is connected, your public IP goes to [country.is](https://country.is) (or ipinfo.io if that fails) when the network changes and once a minute.
  - **AI Usage** (only for services you sign in to): reads your usage from claude.ai, chatgpt.com and gemini.google.com. Sign-in data stays in the app's own web storage.
  - **System Monitoring** is read from macOS on this Mac and never sent anywhere.
  - **Translate** runs on this Mac with macOS's translation and sends your text nowhere. Language detection also runs on this Mac. Language downloads are handled by macOS in System Settings.
  - **Coding agents** (Claude Code, Codex, Antigravity; only after you press Connect) never use the network from this app. Their hooks run this app briefly on your Mac. Your request, the agent's current step and its questions travel through files in `~/Library/Application Support/Dynamic MacNotch/` (`agent-events`, `agent-ask`) that only your account can read; only an ID goes over the system notification, each file is deleted as soon as it's read, and leftovers are cleared on launch. Passwords and tokens inside commands are masked in the notch.
  - **YouTube as a media source** reads the window and tab titles of the browser that's playing, with the control permission, to tell YouTube from YouTube Music; the playback bar on the page is read the same way when the browser gives no position. Nothing is stored or sent.
  - **AI Chat** (off by default, only when you ask something): your question, recent messages from that chat, your answer instructions and any files you attach go to the company you chose (Anthropic, OpenAI or Google), which handles them under its own policies. The clipboard, screen and files are never sent on their own, only what you attach yourself. Photos are reduced to 1568 pixels and lose location data first. Web search, used only when needed, runs through that company's search tool. Links open only when you click them.
- Data is stored in `~/Library/Preferences/com.dynamicmacnotch.app.plist`, `~/Library/Application Support/Dynamic MacNotch/` (tray, agent hand-off files), `~/Library/Application Support/DynamicMacNotch/` (memos, chats, translations) and `~/Library/Caches/Dynamic MacNotch/` (lyrics, at most 200 songs; removed when you turn lyrics off). For AI Usage sign-ins macOS also keeps `~/Library/WebKit/com.dynamicmacnotch.app`, `~/Library/HTTPStorages/com.dynamicmacnotch.app*` and `~/Library/Caches/com.dynamicmacnotch.app`. See [Removing the app](#removing-the-app). Screenshots you drag or AirDrop from the card are written to a temporary file that's deleted after 10 minutes, or when the app quits.
- **AI Chat data:** API keys are stored in the macOS Keychain. Conversations and attachments are saved **unencrypted** in `~/Library/Application Support/DynamicMacNotch/Chats/`, readable only by your macOS account. Answer instructions are stored with the settings. Settings → AI Chat → **Clear Cache** deletes every saved conversation and attachment at once. While a file is being sent, its request body sits briefly in the app's temporary folder and is deleted right after.
- **Translations** you save are kept **unencrypted** in `~/Library/Application Support/DynamicMacNotch/Translations/` (readable only by your account, at most 200). With Auto-delete on, nothing is written to disk. Settings → Translate → **Delete All** removes them.
- **Keychain limit:** the app has an ad-hoc signature, so another app signed with the same bundle ID could read a saved key. Use a key with a spending limit, and delete it if you stop using AI Chat.

## Removing the app

1. **Coding agents first:** Settings → Coding Agents → **Disconnect** each one. Otherwise the agents' settings files keep calling an app that's gone.
2. Settings → AI Chat: delete any saved API keys. Settings → Live Monitoring: sign out of the AI services.
3. Quit the app and move it to the Trash.
4. To erase its data too, delete these: `~/Library/Preferences/com.dynamicmacnotch.app.plist`, `~/Library/Application Support/Dynamic MacNotch`, `~/Library/Application Support/DynamicMacNotch` (memos, chats, translations), `~/Library/Caches/Dynamic MacNotch`, `~/Library/Caches/com.dynamicmacnotch.app`, `~/Library/WebKit/com.dynamicmacnotch.app`, and everything starting with `com.dynamicmacnotch.app` in `~/Library/HTTPStorages`.

## Memory

- Screenshot thumbnails and PNG/JPEG conversion run in a short-lived helper process, so a full-screen image never inflates the app's memory.
- **Automatic memory cleanup** (Settings → General, on by default): every 5 minutes and after heavy work the app checks its memory. Above the limit you choose (70–150 MB, default 70) it clears its caches, and if that isn't enough it restarts itself quietly while idle (nothing open, playing in the notch or in progress). Music keeps playing in its own app; the notch is back within a second.

## Notes & limitations

- Some features use private macOS APIs (lock screen windows, now-playing info, brightness, keyboard backlight). They are loaded dynamically and fail safely, but may stop working after a macOS update.
- AirPods listening modes (noise cancellation / transparency) can't be read by third-party apps on macOS.
- The app is not sandboxed (it needs system-wide key and window access) and is not notarized.
- Because of the private APIs, the app can't be distributed on the Mac App Store.
- Some features use outside services, each under its own terms: LRCLIB (lyrics), api.country.is and ipinfo.io (VPN country), GitHub (updates), and Anthropic, OpenAI and Google (AI Chat and AI Usage).
- Claude, ChatGPT, Gemini and other product names and marks belong to their owners. They are shown only to identify those services; this project is not affiliated with or endorsed by them.

## Building from source

Requires Xcode Command Line Tools (Swift 5.10+) on an Apple Silicon Mac.

```bash
git clone https://github.com/tjehddnr2864-hue/Dynamic-MacNotch.git
cd Dynamic-MacNotch
scripts/build.sh --run            # build/Dynamic MacNotch.app
scripts/build.sh --zip            # + release zip and SHA-256
scripts/build.sh --install --run  # install to /Applications
```

`--dev` builds a development version that also accepts test commands from `scripts/notchctl` (never ship it).


## License

[MIT](LICENSE)

---

<a id="한국어"></a>
# 한국어

**맥북 노치를 다이내믹 아일랜드처럼.**
라이브 액티비티, 음악 제어, HUD, 알림, 파일 트레이 등이 노치 안팎에서 애니메이션으로 나타납니다.

## 지원 사양

| | |
|---|---|
| **Mac** | Apple Silicon (M1 이상: M1 · M2 · M3 · M4 및 Pro/Max/Ultra) |
| **macOS** | macOS 14 Sonoma 이상 (Sonoma 14, Sequoia 15, Tahoe 26 이후) |
| **화면** | 노치가 있는 맥북(14·16형 MacBook Pro 2021 이후, MacBook Air 2022 이후)에 최적화. 노치가 없는 Mac(M1 MacBook Air/Pro 13형, iMac, Mac mini, Mac Studio, 외장 모니터)에서는 메뉴바 가운데에 가상 노치로 동작합니다. |
| **Intel Mac** | 지원하지 않습니다 (arm64 전용 빌드). |

## 설치

1. [Releases](https://github.com/tjehddnr2864-hue/Dynamic-MacNotch/releases)에서 `Dynamic-MacNotch-x.y.z.zip`을 받아 압축을 풉니다.
2. **Dynamic MacNotch.app**을 **응용 프로그램** 폴더로 옮깁니다.
3. Apple 공증을 받지 않은 애드혹 서명 앱이라 처음에는 macOS가 실행을 막습니다.
   - 한 번 실행한 뒤 **시스템 설정 → 개인정보 보호 및 보안**에서 **그래도 열기**를 누르거나,
   - 터미널에서 `xattr -dr com.apple.quarantine "/Applications/Dynamic MacNotch.app"`을 실행하세요.
4. 처음 실행하면 **환영 / 권한 관리** 창이 열립니다. 쓰려는 기능의 권한을 허용하세요.

받은 파일은 릴리스에 함께 올린 `.sha256` 값과 비교해 확인할 수 있습니다: `shasum -a 256 Dynamic-MacNotch-x.y.z.zip`

### 업데이트
업데이트 후 "업데이트 완료" 알림의 문서 아이콘을 누르면 바뀐 내용을 볼 수 있습니다. 1.0.1부터 **자동 업데이트**됩니다. 하루 한 번 GitHub에서 새 버전을 확인하고, 내려받은 파일을 검증(SHA-256, 코드 서명, 번들 ID, 더 높은 버전, 1.5.9부터는 개발자 키로 만든 Ed25519 업데이트 서명도)한 뒤 스스로 교체하고 다시 실행합니다. **노치 우클릭 → 업데이트 확인…**으로 바로 확인할 수 있고, 설정 → 일반에서 끌 수 있습니다.
직접 업데이트하려면 앱을 종료하고 응용 프로그램 폴더의 앱을 새 버전으로 바꾼 뒤 다시 실행합니다.
업데이트 후 제어 권한(아래 참고)이나 입력 모니터링이 허용돼 있는데도 동작하지 않으면, 시스템 설정의 해당 목록에서 Dynamic MacNotch를 지우고(−) 다시 허용하세요.

## 권한

앱이 Mac을 제어하게 하는 권한은 macOS 버전마다 이름이 다릅니다.

| macOS | 시스템 설정 → 개인정보 보호 및 보안에서의 이름 |
|---|---|
| 27.3 이상 | **시스템 및 앱 보호 기능 오버라이드** |
| 27.0 ~ 27.2 | **기기 제어 및 데이터 접근** |
| 26 이하 | **손쉬운 사용** |

macOS 27.3 이상에서는 **+** 버튼으로 Dynamic MacNotch를 추가하고 **Mac 전체 및 모든 앱 제어**를 켜세요. 일부 앱만 허용하면 음량·밝기 HUD가 동작하지 않을 수 있고, 통화와 YouTube 확인은 고른 앱에서만 됩니다. macOS를 업데이트하기 전에 허용한 권한은 그대로 유지됩니다.

모든 권한은 선택 사항이며, 없으면 해당 기능만 꺼집니다. **노치 우클릭 → 권한 관리…**에서 언제든 바꿀 수 있습니다.

| 권한 | 쓰는 곳 |
|---|---|
| 시스템 및 앱 보호 기능 오버라이드(예전 이름: 손쉬운 사용) | 음량·밝기 HUD 대체, 화면 녹화 정지, 파일 드래그 감지, 전화 받기·끊기, 브라우저의 YouTube 확인 |
| 입력 모니터링 | 밝기·음량 키 가로채기 |
| 화면 및 시스템 오디오 녹음 | 화면 녹화 중인지 감지 |
| 카메라 | 홈 화면의 카메라 거울 (누르기 전까지 꺼져 있음) |
| 캘린더(전체 접근) | 오늘 일정, 일정 시작 전 알림 |
| 블루투스 | 액세서리 연결·배터리 표시 |
| 위치 서비스 | 연결된 Wi-Fi 이름 표시 (macOS가 SSID에 요구) |
| 자동화(Music, Spotify) | 미디어 제어, 즐겨찾기, 가사 |
| 집중 모드 상태 | 집중 모드 켜짐/꺼짐 표시 |
| 전체 디스크 접근 | 집중 모드 *이름·아이콘*(업무, 수면 등) 표시 |
| 파일 및 폴더 | 다운로드 폴더 감시, 데스크탑에 스크린샷 저장 |
| 로그인 시 실행 | 로그인하면 자동 실행 |

## 기능과 사용법

### 노치
노치는 네 가지 상태를 스프링 애니메이션으로 오갑니다.

- **기본** — 평소 노치 모양 (커서를 올리면 살짝 커짐, 선택).
- **컴팩트** — 좌우로 넓어져 왼쪽에 아이콘, 오른쪽에 값을 보여 줍니다 (예: 🔋 `82%`).
- **상세** — 노치 아래로 커진 카드에 제목과 설명. 중요한 알림에 씁니다.
- **확장** — 홈 화면 또는 음악·타이머·다운로드 등의 팝업.

컴팩트 알림이 연달아 오면 노치가 잠깐 들어갔다가 새 알림으로 다시 나옵니다.

### 조작
| 동작 | 결과 |
|---|---|
| 노치를 **길게 누르기** (기본 0.35초) | 홈 화면, 또는 지금 표시 중인 활동의 팝업(예: 음악 플레이어) 열기 |
| **깊게 누르기** (포스터치 트랙패드) | 바로 열기 |
| 컴팩트 활동 **클릭** | 해당 앱·화면 열기 (배터리 → 배터리 설정, 타이머 → 타이머 등) |
| 열린 상태에서 **두 손가락 좌우 쓸기** | 홈 페이지 넘기기 (노치 아래 점을 눌러도 됨) |
| 열린 상태에서 **두 손가락 위로 쓸기** | 닫기 |
| 컴팩트 라이브 활동 위에서 **두 손가락 위 / 아래** | 라이브 활동 숨기기 / 다시 보이기 |
| 음악이 떠 있을 때 **두 손가락 좌 / 우** | 다음 / 이전 곡 (앱·영상에 다음·이전이 없으면 아무 동작 안 함) |
| 노치 **우클릭** | 메뉴: 홈 열기, 콘텐츠 가리기(두 손가락 위로 쓸기와 같음, 콘텐츠 보이기로 되돌림), 설정, 권한 관리, 알림 미리보기, 다시 시작, 종료 |
| **호버** | 선택: 살짝 커지기, 호버만으로 열기 (설정 → 노치 조작) |

### 홈 (9페이지)
**설정 → 홈 기능**에서 페이지 순서를 바꾸거나 기능을 끌 수 있습니다. 끈 기능은 노치에서 사라지고 백그라운드에서도 동작하지 않습니다. 에어드랍·트레이는 홈에서만 가리고 파일을 노치로 끌어오면 동작하게 할 수도 있습니다.

1. **카메라** — FaceTime 카메라로 보는 거울. 누르기 전까지 꺼져 있고, 켜면 노치가 더 커져 화면을 크게 보여 줍니다. 끄거나 노치를 닫거나 다른 페이지로 넘기면 다시 작아집니다. 쓸 카메라(내장, 연결된 카메라, 연속성 카메라로 근처 iPhone)는 설정 → 홈 기능에서, 또는 카메라 화면 왼쪽 위 전환 버튼으로 고릅니다.
2. **타이머** — 시 : 분 : 초를 **칸을 눌러 키보드로 입력**(Tab/Enter 다음 칸, Esc 취소, 배경을 누르면 확정, 빈칸은 00)하거나 칸 위에서 **두 손가락 스크롤**로 맞춥니다. 진행 중에는 원형 게이지로 표시되고, 노치에서 일시정지·재개·취소할 수 있으며 끝나면 소리와 함께 알립니다.
3. **AI 사용량** — **Claude, ChatGPT(Codex), Gemini**의 5시간·주간 한도와 초기화 시각. 설정 → 실시간 모니터링에서 각 웹사이트에 한 번 로그인합니다. 서비스마다 노치 왼쪽·오른쪽에 보일 것을 고릅니다: 요금제에 있는 한도(5시간, 주간, Claude Fable 주간 한도 같은 모델별 한도) 또는 서비스 기호. 한쪽에서 고른 것은 반대쪽에서 고를 수 없습니다. 자동은 왼쪽 5시간, 오른쪽 주간이고, 한도가 하나뿐인 요금제(예: 주간 한도만 있는 Claude Ultra)는 왼쪽에 서비스 기호를 보입니다. 로그인 정보는 앱 전용 웹 저장소에만 남습니다. **노치에 상시 표시**(왼쪽 5시간, 오른쪽 주간 · 텍스트 또는 원형)를 켤 수 있고, 한도가 하나뿐인 서비스(예: ChatGPT 무료 30일 한도)는 바 하나로, 노치에는 그 한도와 초기화까지 남은 시간이 나옵니다. 상시 항목이 AI 사용량뿐이면 길게 눌렀을 때 홈의 이 페이지가 열리고(점·스와이프로 다른 홈 기능), 다른 상시 항목과 함께면 상시 항목 팝업에서 열립니다. 새로고침 빈도(1·2·5·10분)를 고릅니다. 상시 표시를 끄면 백그라운드에서는 아무것도 하지 않고 이 페이지를 열 때만 새로고침합니다. 우선순위가 더 높은 상시 항목에 가려진 동안에는 쉬었다가 다시 보이면 이어서 합니다. 두 손가락으로 상시 항목을 숨긴 지 새로고침 주기 한 번이 지나도 쉬고, 다시 보이면 이어서 합니다. 새로고침은 잠깐 뜨는 도우미 프로세스가 하므로 끝나면 웹 메모리가 바로 반환됩니다.
4. **시스템 모니터링** — CPU, GPU, 메모리, 네트워크. 이 Mac에서만 읽고 어디로도 보내지 않습니다. 홈 페이지와 꾹 눌러 여는 화면에서 CPU·GPU·네트워크 그래프, 앱·압축·와이어드로 나눈 메모리와 스왑을 보입니다. 보이는 동안만 읽습니다.
   - **실시간 모니터링**(설정 → 실시간 모니터링): 노치에 AI 사용량, 시스템 모니터링, 둘 다를 상시 표시합니다. 시스템 모니터링은 왼쪽·오른쪽에 보일 항목을 고르고, 둘 다는 양쪽에 AI 한도나 자원을 섞어 고릅니다. 디스플레이마다 다르게 둘 수 있고, 둘 다를 고르면 합쳐서 보입니다. 자원 새로고침은 1·2·5·10초.
5. **메모** — 텍스트만 쓰는 간단한 메모. 위에 고정된 제목, 아래에 스크롤되는 본문. 제목이나 본문을 누르면 그 자리부터 이어서 씁니다. ⌘A·⌘C·⌘V·⌘X·⌘Z를 쓸 수 있습니다. 쓰는 동안과 나갈 때 자동 저장되고, 다시 열면 마지막으로 쓰던 메모가 그대로 열립니다. 오른쪽 위 목록 아이콘을 누르면 메모가 밀리며 오른쪽 1/3에 메모 목록이 나오고, 눌러서 불러오거나 우클릭으로 지웁니다. 메모는 메모리가 아니라 디스크에 두며, 노치가 닫히고 몇 초 뒤 메모리에서 내리고 메모 페이지를 열 때만 다시 읽습니다.
6. **오늘 일정** — 오늘 남은 일정. 누르면 캘린더에서 열립니다. 일정 시작 N분 전 알림(선택). 다음 일정을 노치에 상시 표시할 수 있습니다(시작 시각, 진행 중이면 끝나는 시각).
7. **에어드랍 · 트레이**
   - 에어드랍·트레이 칸을 **클릭**해 파일을 고르거나, 파일을 노치로 **끌어다 놓습니다**. 끄는 동안에는 칸이 놓는 곳으로만 동작합니다. AI 채팅도 켜져 있으면 8번의 화면 전환을 쓸 수 있습니다.
   - 파일을 들고 화면 위쪽으로 가면 가장자리에 닿기 전에 노치가 먼저 열려 미션 컨트롤이 뜨지 않습니다.
   - 트레이 파일: 클릭·⌘클릭·⇧클릭으로 선택, 빈 곳을 끌어 사각형으로 선택, 화살표 키로 선택(⇧ 범위, ⌘ 옆 파일 추가, ⇧⌘ 끝까지, ⌘A 전체), 더블클릭으로 열기, **끌어내서** 다른 앱에 첨부(트레이에서 빠짐), 우클릭으로 열기 / Finder에서 보기 / 에어드랍 / 빼기. `+`로 추가, 휴지통으로 비우기.
   - 옵션: 트레이에 복사본 보관, 5분·10분·30분·1시간·1일·7일 뒤 자동 정리.
8. **AI 채팅**(기본 꺼짐, 설정 → AI 채팅에서 켭니다) — **내 API 키**로 노치에서 **Claude, GPT, Gemini**에게 묻습니다. **간단한 질문을 가볍게 쓰는 기능이며, 전용 채팅 앱을 대신하지는 않습니다.** 요금은 구독과 별도로 각 회사가 키 주인에게 청구합니다. 답변은 Markdown, 누를 수 있는 링크, LaTeX 수식을 지원하고 복사할 수 있습니다. 웹 검색은 필요한 질문에만 씁니다. 채팅은 메모처럼 이름을 붙여 저장되며, 답변 지침을 직접 적을 수 있습니다. 클립 버튼, ⌘V, 끌어놓기로 **이미지(4장), PDF(10MB·30쪽), 텍스트 파일(200KB), 워드 파일**을 첨부할 수 있습니다. 첨부 파일은 대화와 함께 저장되며, 후속 질문에서는 질문이 파일을 가리키거나 AI가 읽어야 한다고 판단할 때만 다시 보내며, 보낼 때마다 토큰을 씁니다. 워드 파일은 글자만 저장합니다. 답변은 노치에 맞게 결론부터 쓰고, 표는 요청할 때만(3열 이하) 쓰며 더 넓은 표는 목록으로 보여 줍니다. 파일을 노치로 끌어오면 설정 → 일반에서 고른 화면이 열리고, 에어드랍·트레이와 AI 채팅이 모두 켜져 있으면 파일을 든 채 노치 옆 세로 막대로 커서를 옮겨 두 화면을 오갈 수 있습니다.
9. **번역**(기본 꺼짐, macOS 15 이상, 설정 → 번역에서 켭니다) — **macOS 기본 번역 기능**으로 이 Mac 안에서 번역합니다. API 키와 요금이 없고 글을 밖으로 보내지 않습니다. 왼쪽에 쓰고 **번역(⌘↩)**을 누르면 오른쪽에 번역이 나오며, 오른쪽 글은 고칠 수 없고 드래그해 고른 부분만 ⌘C·우클릭으로 복사할 수 있습니다. 칸마다 복사 버튼이 있습니다. 위에서 언어를 고르고(입력 쪽에 **언어 감지**), 가운데 ⇄는 두 언어만 맞바꾸며 글은 그대로 둡니다. 고른 입력 언어와 실제 글의 언어가 다르면 아래에 **입력 언어 바꾸기: ○○**가 뜹니다. 5,000자까지 번역합니다. 처음 쓰는 언어는 시스템 설정 → 일반 → 언어 및 지역 → 번역 언어에서 한 번 내려받으며, 노치의 **언어 내려받기**가 그곳을 엽니다. 저장은 메모처럼 합니다. 기본은 **+새 번역**을 누를 때 지금 번역을 목록에 저장하고(설정에서 버리게 할 수 있음), **자동 저장**은 번역할 때마다 저장하며, **자동 삭제**는 저장하지 않고 노치를 닫은 즉시 또는 1~30분 뒤 화면을 비웁니다. 설정 → 번역에서 다시 열 때 마지막 번역/새 번역을 고르고 저장된 번역을 모두 지울 수 있습니다. 번역은 페이지를 열 때 뜨고 나간 뒤 30초가 지나면 끝나는 작은 도우미 프로세스가 합니다.

### 음악
- **모든 앱**(Safari·유튜브, Chrome, Spotify, Apple Music 등) 또는 Apple Music / Spotify만 (설정 → 미디어).
- **컴팩트**: 왼쪽 앨범아트, 오른쪽에 앨범아트 색의 파형.
- **곡 변경**: 새 곡을 잠깐 크게 보여 줍니다 (선택, 기본은 Apple Music·Spotify에서만).
- **플레이어** (음악 표시 중 길게 누르기):
  - 흐르는 제목, 아티스트, 파형. 앨범아트를 누르면 재생 중인 앱이 열립니다.
  - 재생 바: 끌어서 이동. 커서를 올리면 살짝 굵어지고, 누른 채 조절하면 커지며 양옆 시간이 밀려납니다.
  - 이전 / 재생·일시정지 / 다음 — 앨범아트가 돌아가며 새 곡으로 바뀝니다 (다음·이전은 반대 방향).
  - ⭐ **즐겨찾기** — Apple Music의 즐겨찾기와 연동.
  - **출력 기기** 아이콘(맥북 스피커, 헤드폰, AirPods, 디스플레이, AirPlay 등): **클릭**하면 출력 기기 선택(연결이 끊긴 블루투스 헤드폰도 목록에 나오고 고르면 연결), **길게 누르면** 아래에 음량 바가 펼쳐집니다.
- 일시정지 후 N초 뒤 숨기기 (선택).
- 두 앱이 동시에 재생되면 **먼저 재생한 앱이 계속** 노치에 남고, 그 앱이 멈추거나 일시정지되면 다른 앱으로 넘어갑니다. 설정 → 미디어 → **재생 소스**에서 **모든 미디어** 또는 Apple Music·Spotify·YouTube(youtube.com 전체 또는 music.youtube.com만)를 골라 켭니다. macOS는 브라우저가 어느 사이트를 재생하는지 알려 주지 않아, YouTube는 제어 권한([권한](#권한) 참고)으로 브라우저의 창·탭 제목("… - YouTube", "… | YouTube Music")을 읽어 확인하며, 아무것도 저장하지 않습니다. 켜지 않은 소스는 보이는 재생을 대신하지 않습니다.

### 전화
iPhone 전화(연속성)와 FaceTime 오디오 통화가 노치에 나타납니다.
- **수신** — 노치가 확장되며 상대(저장된 연락처면 이름, 아니면 번호. 긴 번호는 흐름)와 빨간 **거절** / 초록 **받기** 버튼이 뜹니다. **두 손가락으로 위로 올리면** 거절하지 않고 카드만 접히고 작은 수신 표시가 남습니다. 누르면 다시 펼쳐집니다.
- **통화 중** — 왼쪽에 통화 시간, 오른쪽에 음성 파형.
- **길게 누르기** — 상대 아이콘과 이름, **음소거**·**끊기** 버튼. 음소거하면 파형이 일시정지한 음악처럼 멈춥니다.
- macOS 통화 배너를 제어 권한으로 읽고 그 버튼을 눌러 동작합니다(시스템 통화 서비스는 Apple 앱 전용). 설정 → 통화에서 끌 수 있습니다.

### 시스템 HUD 대체
음량·화면 밝기·키보드 밝기 키를 누르면 macOS HUD 대신 노치 HUD가 뜹니다. 왼쪽 아이콘, 오른쪽 숫자·가로 바·원형 중 선택. 화면 밝기는 내장 디스플레이에서 니트(숫자 위에 작은 "nit")로 보이게 할 수 있습니다. macOS 26 이상에서는 **Liquid** 디자인을 고르면 음량·밝기를 노치 아래 Liquid Glass 알약으로 보입니다: 노치의 내용이 들어가고, 노치 끝에 물방울이 매달렸다가 떨어지며 알약으로 커지고, 사라질 때는 거꾸로 들어가며 노치의 내용이 이어서 돌아옵니다. 16칸 가로 바 또는 숫자로 표시하고, 명도(검정~흰색)와 투명도(안쪽이 완전히 흐린 상태부터 배경이 선명한 상태까지, 테두리는 Liquid Glass 유지)를 조절할 수 있습니다. 음량 HUD에 출력 기기 아이콘을 표시할 수 있고, 제어 센터에서 바꾼 값도 표시할 수 있습니다.

### 알림
- **네트워크** — Wi-Fi 켜짐/꺼짐, 연결/해제(네트워크 이름), **VPN** 연결/해제(시스템 VPN과 NordVPN·WireGuard 같은 앱 VPN, 연결 중 아이콘과 연결 국가 상시 표시 가능), 개인용 핫스팟(상시 표시 가능), 모든 네트워크가 끊기면 카드로 알림.
- **블루투스** — 기기별 아이콘(AirPods 모델, 헤드폰, 마우스, 키보드, 게임패드)과 배터리(AirPods: L/R/케이스). 백분율·원형·둘 다 중 선택, 15% 미만은 빨간색. iPhone·iPad는 제외.
- **집중 모드** — 켜지면 모드 고유 아이콘·색, 꺼지면 같은 아이콘을 반투명하게. 켜진 동안 상시 표시 가능.
- **배터리** — 충전기 연결(잔량 + ⚡, 완충까지 남은 시간), 완충, 배터리 부족 경고(기준 조절 가능). 실제로 충전 중일 때는 왼쪽에 배터리 %, 오른쪽에 완충까지 남은 시간(macOS 계산값)을 상시 표시할 수 있습니다. 완충됐거나, 충전 한도·배터리 최적화로 충전이 멈춰 어댑터로만 동작할 때는 표시하지 않습니다.
- **다운로드** — 다운로드 폴더(기본은 다운로드, 설정 → 다운로드에서 바꿀 수 있고 추가 폴더도 지정 가능)의 Safari·Chrome·Firefox 다운로드 진행률, 끝나면 **Finder에서 보기** 버튼.
- **에어드랍** — 보내기 진행률과 결과, 받으면 알림.
- **스크린샷** — ⌘⇧3 / ⌘⇧4 / ⌘⇧5(클립보드·파일 모두) 후 미리보기 카드: **복사**, **저장**(`스크린샷_년_월_일_시_분_초`, PNG·JPEG, 데스크탑 또는 지정 폴더), **삭제**, **에어드랍** 또는 **트레이**, 썸네일을 끌어 다른 앱에 첨부. 그 버튼을 에어드랍으로 할지 파일 트레이로 할지는 설정 → 스크린샷 → 보내기 버튼에서 고릅니다. 트레이로 보낸 클립보드 스크린샷은 PNG 파일로 보관되고, 트레이에서 빠질 때 휴지통으로 갑니다.
- **화면 녹화**(⌘⇧5, QuickTime) — 설정 → 화면 녹화에서 녹화 시작 시 **잠깐 알림**만 띄울지, 노치에 **계속 표시**(왼쪽 빨간 점, 오른쪽 녹화 시간)할지 고릅니다. **왼쪽 빨간 점을 누르면 녹화가 멈추고 저장**됩니다(파일은 macOS가 평소처럼 저장). 길게 눌러 연 녹화 화면의 정지 아이콘도 같고, 누르면 **녹화 완료**와 **Finder에서 보기** 버튼이 나옵니다. 이 버튼이 여는 폴더(기본은 데스크탑)는 macOS 녹화 저장 위치에 맞춰 같은 페이지에서 바꿀 수 있습니다.

모든 알림은 **컴팩트·상세** 중 고를 수 있고 표시 시간도 바꿀 수 있습니다. **컴팩트 알림을 길게 누르면** 상세 카드로 바뀌고, 상세 알림은 클릭에만 반응합니다.

### 라이브 활동 우선순위
여러 활동(화면 녹화, 타이머, 에어드랍, 다운로드, 음악, 핫스팟, 집중 모드)이 동시에 진행되면 **설정 → 우선순위**에서 위에 있는 것이 표시됩니다. 화살표로 순서를 바꿉니다. 길게 눌러 팝업을 열면 아래 점이나 두 손가락 좌우로 다른 상시 항목을 넘겨 볼 수 있습니다(음악 팝업에서는 좌우가 곡 넘기기라 점을 누르세요). 닫으면 다시 우선순위가 가장 높은 항목이 표시됩니다.

### 코딩 에이전트 (Claude Code · Codex · Antigravity)
Claude Code·Codex·Antigravity 작업이 끝나면 노치에 **완료**가 뜨고, 누르면 그 작업이 돌던 앱(터미널·VS Code·Claude·Codex 등)이 열립니다. 그 앱을 보고 있을 때는 알림이 뜨지 않습니다. 컴팩트(아이콘·완료) 또는 상세("Claude Code · 프로젝트"와 끝난 작업 = 마지막으로 보낸 요청)를 고를 수 있습니다. 설정 → 코딩 에이전트에서 **연결**을 누르면 `~/.claude/settings.json`(Claude Code)이나 `~/.gemini/config/hooks.json`(Antigravity, 다른 훅은 그대로)에 작업 완료(Stop) 훅을, `~/.codex/config.toml`의 `notify`에 이 앱을 넣습니다. Codex에 원래 notify가 있었다면 그 명령도 그대로 실행되고, 연결 해제 시 원래대로 돌아갑니다. 처음 바꾸기 전 원본은 `.dynamicmacnotch.bak`으로 남깁니다.

**실시간 작업.** 에이전트가 일하는 동안 노치 왼쪽에 에이전트 아이콘, 오른쪽에 **생각 중**·**작업 중**이 보입니다(설정 → 코딩 에이전트 → 실시간 작업, 순서는 상시 표시 우선순위의 **에이전트 작업**을 따름). 길게 누르면 세션마다 지금 하는 작업의 이름(에이전트가 붙인 설명, 없으면 명령·파일 이름)과 바로 앞 작업들이 보이고, 누르면 그 앱이 열립니다. Claude Code에서는 이 훅이 따로(async) 실행되어 에이전트가 기다리지 않습니다.

**노치에서 질문에 답하기.** 에이전트가 작업 중에 무언가를 물으면 노치에 **질문**(또는 **허락**)이 남습니다. 그냥 누르면 그 앱이 열려 거기서 답하고, 길게 누르면 선택지 중에서 고르거나 맨 아래 칸에 직접 입력해 보낼 수 있으며, 답은 바로 에이전트에 전해집니다. 그 앱을 보고 있을 때는 띄우지 않고, 10분이 지나면 에이전트의 원래 화면에서 묻습니다. Claude Code는 선택 질문(AskUserQuestion)과 실행 허락, Codex는 실행 허락만 답할 수 있고(선택 질문에 답하는 훅이 없음) Codex에서 `/hooks`로 이 훅을 한 번 신뢰해야 합니다. Antigravity는 질문을 알리기만 하고 답은 Antigravity에서 합니다. 연결하면 Claude Code에는 PreToolUse·PermissionRequest 훅을, Codex에는 `~/.codex/hooks.json`을, Antigravity 훅 파일에는 질문 훅을 넣으며, 예전에 연결했다면 **다시 연결**을 누르면 됩니다. 질문은 이 Mac 안의 개인 폴더로만 주고받습니다. 화면 제어처럼 Claude 앱이 자체 카드로 묻는 승인은 노치에서 답할 수 없어 **승인**으로 알리기만 하며, 누르면 앱이 열립니다.

**작업을 마친 뒤 추천 고르기.** Claude 앱이 작업을 마치며 다음 할 일을 추천하면 완료 알림에 **길게 눌러 옵션 보기**가 붙습니다. 길게 눌러 하나를 고르면 Claude가 이어서 작업합니다. 고른 것은 훅으로 전해져 승인으로 치지 않으므로, 승인이 필요한 작업은 Claude가 다시 물어볼 수 있습니다. **Claude에서 열기**를 누르면 앱에서 직접 고를 수 있습니다. 추천이 없으면 기존 완료 알림만 뜹니다. 예전에 Claude Code를 연결했다면 **다시 연결**을 한 번 눌러 주세요.

### 여러 디스플레이
따로 고르기 전까지 노치는 디스플레이 하나에만 뜹니다. **설정 → 디스플레이**에 연결된 디스플레이와 **모든 디스플레이**가 보입니다. 디스플레이가 2개 이상이면 같은 페이지에 디스플레이별 옵션이 나타납니다.

- **디스플레이별 상시 표시:** 모든 상시 표시, 항목 하나, **노치만**, **노치 없음**, 주 디스플레이와 같게 중에서 고릅니다. 노치 없음인 디스플레이는 알림과 상호작용에서도 완전히 빠집니다.
- **선택한 항목이 비활성일 때:** 주 디스플레이의 상시 표시를 대신 보이거나(기본), 기본 노치만 보입니다.
- **알림:** 주 디스플레이만(기본) 또는 노치를 켠 모든 디스플레이에 뜹니다. **중요한 알림**(통화, 타이머 완료, 일정 알림, 배터리 부족, 화면 녹화 중)은 끄지 않는 한 노치를 켠 모든 디스플레이에 뜨고, 목록을 바꿀 수 있습니다.

길게 눌러 여는 확장 화면은 누른 디스플레이에만 뜨고 한 번에 하나만 열립니다. 음악, 트레이 파일, 상시 표시 숨김, 마지막으로 본 홈 페이지는 공유하므로 한 디스플레이에서 넣은 파일을 다른 디스플레이에서 볼 수 있습니다. 선택한 디스플레이의 연결이 끊기면 다른 디스플레이로 옮겨 가고, 다시 연결되면 돌아옵니다. 잠겨 있는 동안 잠금 노치는 주 디스플레이에만 뜹니다.

### Mission Control
Mission Control이 열려 있는 동안 노치가 Spaces 막대를 가리지 않도록 줄어들며 사라졌다가, 닫으면 돌아옵니다. 그 사이에 온 알림은 표시 시간이 줄지 않습니다. 앱 Exposé와 바탕화면 보기에서는 숨지 않습니다.

### 잠금화면
- 잠그면 노치에 자물쇠가, 풀면 고리가 열리는 애니메이션이 나옵니다.
- 음악 재생 중에는 프로필 사진·암호 입력란 위에 **미디어 위젯**이 뜹니다. 앨범아트를 누르면 전체화면 플레이어(앨범아트, 조작 버튼, **가사**: Apple Music, LRCLIB 실시간 가사는 선택)로 커집니다. 진행 바·음량 바를 끌어 이동·조절하고, 출력 아이콘을 눌러 스피커·이어폰을 바꿀 수 있습니다. 곡 정보 숨기기 가능. 화면 보호기가 도는 동안에는 숨겨집니다.

### 미리보기
**설정 → 미리보기**에서 모든 기능(네트워크, 블루투스, 집중 모드, HUD, 배터리, 다운로드, 에어드랍, 스크린샷, 화면 녹화, 타이머, 일정, 전화, 잠금화면)을 노치에 미리 띄워 볼 수 있습니다. 실제 설정·파일·통화에는 영향이 없습니다. 컴팩트·상세를 고를 수 있는 알림은 묶음마다 형태를 골라 볼 수 있고, 나머지는 "컴팩트로만 표시"·"상세로만 표시"로 나뉘어 있습니다.
- **미디어 재생 테스트**는 테스트 곡을 재생하며 플레이어 조작을 시험할 수 있습니다. **테스트 중지**로 끝내거나, 30초 동안 조작이 없으면 자동으로 중지됩니다.
- **모든 미리보기 중지**로 한 번에 끝낼 수 있습니다. 미리보기는 끝나면 타이머·가짜 항목을 모두 정리해 계속 실행되는 것이 남지 않습니다.

### 설정 창
사이드바는 하고 싶은 일에 따라 묶여 있습니다: **앱**(일반, 디스플레이, 권한 관리), **노치**(노치 조작, 홈 기능, 우선순위), **연결**(네트워크, 블루투스, 통화, 에어드랍·트레이), **미디어·캡처**(미디어, 스크린샷, 화면 녹화, 다운로드), **시스템**(배터리, 집중 모드, HUD, 잠금화면, 일정), **AI**(실시간 모니터링, AI 채팅, 번역, 코딩 에이전트), **기타**(미리보기, 정보). 묶음 이름을 누르면 접힙니다.

- 사이드바 맨 위 **검색**으로 모든 설정을 한국어·영어로 찾습니다. 비슷한 말(볼륨 → 음량)과 초성(ㅇㄹ)으로도 찾을 수 있습니다. 결과를 누르거나 Return을 누르면 그 줄로 가서 잠깐 강조합니다.
- 페이지 맨 위에는 머리 카드가 있고, 각 줄은 짧은 이름과 그 아래 한 줄 설명으로 되어 있습니다. 긴 설명은 **자세히**로 펼치고, 지금 바꿀 수 없는 구역에는 무엇을 켜야 하는지 보여 줍니다.
- 기능 페이지는 표시 → 상시 표시 → 표시 방식 → 세부 설정 → 미리보기 순서로 같습니다.
- 창은 라이트·다크 모드를 따르고, 다시 열면 마지막에 본 페이지로 열립니다. **설정 열면 Dock에 표시**(설정 → 일반, 기본 꺼짐)를 켜면 창이 열려 있는 동안 Dock과 ⌘Tab에 나타납니다. 흐림과 투명도는 설정 → 일반에서 조절하며, macOS의 '투명도 줄이기'를 켜면 불투명하게 보입니다.

### 언어
한국어와 영어. 설정 → 일반 → 언어(시스템 설정 따름 / 한국어 / English) 선택 후 **지금 다시 시작**.

## 개인정보

- 분석·계정·추적이 없습니다. 설정과 트레이 항목은 내 Mac에만 저장됩니다.
- 네트워크는 다음 경우에만 씁니다.
  - **업데이트 확인**(하루 한 번, 끌 수 있음): GitHub 릴리스 API.
  - **실시간 가사**(기본 꺼짐): 곡 제목·아티스트·앨범을 [LRCLIB](https://lrclib.net)로 보냅니다.
  - **Spotify 앨범아트**: Spotify가 알려 주는 표지 이미지 주소(HTTPS만).
  - **VPN 국가**(VPN 상시 표시를 켰을 때만, 기본 꺼짐): VPN이 연결된 동안, 네트워크가 바뀔 때와 1분마다 공인 IP를 [country.is](https://country.is)(실패 시 ipinfo.io)로 보냅니다.
  - **AI 사용량**(로그인한 서비스만): claude.ai, chatgpt.com, gemini.google.com에서 사용량을 읽습니다. 로그인 정보는 앱 전용 웹 저장소에만 남습니다.
  - **시스템 모니터링**은 이 Mac의 macOS에서 읽으며 어디로도 보내지 않습니다.
  - **번역**은 macOS 번역 기능으로 이 Mac 안에서 하며 글을 어디로도 보내지 않습니다. 언어 감지도 이 Mac 안에서 합니다. 언어 내려받기는 시스템 설정에서 macOS가 합니다.
  - **코딩 에이전트**(Claude Code·Codex·Antigravity, '연결'을 누른 뒤에만)는 이 앱에서 네트워크를 쓰지 않습니다. 에이전트의 훅이 이 Mac에서 이 앱을 잠깐 실행합니다. 요청 내용, 지금 하는 작업, 질문은 내 계정만 읽을 수 있는 `~/Library/Application Support/Dynamic MacNotch/`의 파일(`agent-events`, `agent-ask`)로 오가고, 시스템 알림에는 id만 실립니다. 파일은 읽자마자 지우고, 남은 것은 앱을 켤 때 지웁니다. 명령 안의 비밀번호·토큰은 노치에서 가려 보입니다.
  - **재생 소스 YouTube**는 YouTube와 YouTube Music을 구분하려고 제어 권한으로 재생 중인 브라우저의 창·탭 제목을 읽고, 브라우저가 재생 위치를 알려 주지 않으면 같은 방법으로 페이지의 재생 막대를 읽습니다. 저장하거나 보내지 않습니다.
  - **AI 채팅**(기본 꺼짐, 질문할 때만): 질문, 그 채팅의 최근 대화, 답변 지침, 내가 첨부한 파일을 내가 고른 회사(Anthropic, OpenAI, Google)로 보내며, 전송된 내용은 각 회사의 정책을 따릅니다. 클립보드·화면·파일을 앱이 알아서 보내지 않고, 직접 첨부한 것만 보냅니다. 사진은 긴 변 1568픽셀로 줄이고 위치 정보를 지운 뒤 보냅니다. 웹 검색은 필요할 때만 그 회사의 검색 도구로 합니다. 링크는 누를 때만 열립니다.
- 저장 위치: `~/Library/Preferences/com.dynamicmacnotch.app.plist`, `~/Library/Application Support/Dynamic MacNotch/`(트레이, 에이전트 전달 파일), `~/Library/Application Support/DynamicMacNotch/`(메모, 채팅, 번역), `~/Library/Caches/Dynamic MacNotch/`(가사, 최대 200곡. 가사를 끄면 지움). AI 사용량 로그인 때문에 macOS가 `~/Library/WebKit/com.dynamicmacnotch.app`, `~/Library/HTTPStorages/com.dynamicmacnotch.app*`, `~/Library/Caches/com.dynamicmacnotch.app`에도 저장합니다. 지우는 방법은 [앱 지우기](#앱-지우기)에 있습니다. 스크린샷 카드에서 끌거나 에어드랍한 스크린샷은 임시 파일로 만들었다가 10분 뒤나 앱을 끌 때 지웁니다.
- **AI 채팅 데이터:** API 키는 macOS 키체인에 저장합니다. 대화 내용과 첨부 파일은 `~/Library/Application Support/DynamicMacNotch/Chats/`에 **암호화 없이** 저장되며 내 macOS 계정만 읽을 수 있습니다. 답변 지침은 설정과 함께 저장됩니다. 설정 → AI 채팅 → **캐시 비우기**로 저장된 대화와 첨부 파일을 한 번에 지울 수 있습니다. 파일을 보내는 동안에는 요청 본문이 앱의 임시 폴더에 잠깐 있었다가 바로 지워집니다.
- **저장한 번역**은 `~/Library/Application Support/DynamicMacNotch/Translations/`에 **암호화 없이** 저장되며(내 계정만 읽음, 최대 200개), 자동 삭제 중에는 디스크에 쓰지 않습니다. 설정 → 번역 → **모두 삭제**로 지웁니다.
- **키체인 한계:** 앱이 임시(ad-hoc) 서명이라, 같은 번들 ID로 서명한 다른 앱이 저장된 키를 읽을 수 있습니다. 사용 한도를 정한 키를 쓰고, AI 채팅을 그만 쓰면 키를 지워 주세요.

## 앱 지우기

1. **코딩 에이전트부터:** 설정 → 코딩 에이전트에서 각각 **연결 해제**를 누르세요. 그대로 두면 에이전트의 설정 파일이 없어진 앱을 계속 부릅니다.
2. 설정 → AI 채팅에서 저장한 API 키를 지우고, 설정 → 실시간 모니터링에서 AI 서비스를 로그아웃하세요.
3. 앱을 종료하고 휴지통에 넣으세요.
4. 데이터까지 지우려면 다음을 지우세요: `~/Library/Preferences/com.dynamicmacnotch.app.plist`, `~/Library/Application Support/Dynamic MacNotch`, `~/Library/Application Support/DynamicMacNotch`(메모·채팅·번역), `~/Library/Caches/Dynamic MacNotch`, `~/Library/Caches/com.dynamicmacnotch.app`, `~/Library/WebKit/com.dynamicmacnotch.app`, 그리고 `~/Library/HTTPStorages`에서 `com.dynamicmacnotch.app`으로 시작하는 것.

## 메모리

- 스크린샷 썸네일과 PNG·JPEG 변환은 잠깐 떴다 끝나는 도우미 프로세스가 처리해, 전체 화면 이미지 때문에 앱 메모리가 늘지 않습니다.
- **메모리 자동 최적화**(설정 → 일반, 기본 켬): 5분마다, 그리고 큰 작업 뒤에 앱의 메모리를 확인합니다. 정한 기준(70~150MB, 기본 70)을 넘으면 캐시를 비우고, 그래도 넘으면 쉬는 동안(노치가 닫혀 있고 진행 중인 작업이 없을 때) 조용히 다시 시작합니다. 음악은 원래 앱에서 계속 재생되고, 노치는 1초 안에 돌아옵니다.

## 참고 및 제한

- 일부 기능(잠금화면 창, 재생 정보, 밝기, 키보드 백라이트)은 macOS 비공개 API를 씁니다. 동적으로 불러와 실패해도 앱이 멈추지 않지만, macOS 업데이트 후 동작하지 않을 수 있습니다.
- AirPods 듣기 모드(노이즈 캔슬링·주변음 허용)는 macOS에서 다른 앱이 읽을 수 없어 지원하지 않습니다.
- 시스템 전체의 키·창 접근이 필요해 샌드박스가 아니며, 공증되지 않았습니다.
- 비공개 API를 쓰기 때문에 Mac App Store에는 배포할 수 없습니다.
- 일부 기능은 외부 서비스를 쓰며 각 서비스의 약관을 따릅니다: LRCLIB(가사), api.country.is·ipinfo.io(VPN 국가), GitHub(업데이트), Anthropic·OpenAI·Google(AI 채팅·AI 사용량).
- Claude, ChatGPT, Gemini 등 제품 이름과 마크는 각 소유자의 것입니다. 해당 서비스를 나타내는 용도로만 표시하며, 이 프로젝트는 그 회사들과 제휴하거나 보증받지 않았습니다.

## 소스에서 빌드

Apple Silicon Mac과 Xcode Command Line Tools(Swift 5.10 이상)가 필요합니다.

```bash
git clone https://github.com/tjehddnr2864-hue/Dynamic-MacNotch.git
cd Dynamic-MacNotch
scripts/build.sh --run            # build/Dynamic MacNotch.app
scripts/build.sh --zip            # + 배포용 zip과 SHA-256
scripts/build.sh --install --run  # /Applications 에 설치
```

`--dev`는 `scripts/notchctl` 테스트 명령을 받는 개발용 빌드입니다 (배포하지 마세요).

## 라이선스

[MIT](LICENSE)
