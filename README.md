<p align="center">
  <img src="Icon/icon.png" width="128" height="128" alt="TheeJ icon">
</p>

<h1 align="center">TheeJ</h1>

<h3 align="center">Real knobs for your Mac.</h3>

<p align="center">
  The Mac client for <a href="https://github.com/omriharel/deej">deej</a>. Volume for your Mac and your apps, brightness and more,<br>
  straight from the Arduino or MIDI mixer on your desk.
</p>

<p align="center">
  <a href="https://github.com/zolferfigueiredo/theej/releases/latest"><img src="https://img.shields.io/github/v/release/zolferfigueiredo/theej" alt="Latest release"></a>
  <a href="https://www.swift.org"><img src="https://img.shields.io/badge/Swift-6.0-orange" alt="Swift 6.0"></a>
  <img src="https://img.shields.io/badge/Platform-macOS%2014%2B-blue" alt="macOS 14 or later">
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-yellow" alt="MIT license"></a>
  <a href="https://github.com/zolferfigueiredo/theej/actions/workflows/ci.yml"><img src="https://github.com/zolferfigueiredo/theej/actions/workflows/ci.yml/badge.svg?event=pull_request" alt="CI status"></a>
</p>

<p align="center">
  <a href="https://github.com/zolferfigueiredo/theej/releases/latest"><b>Download for macOS</b></a>
  &nbsp;·&nbsp;
  <a href="https://theej.zolfer.com">Try the mixer in your browser</a>
</p>

<p align="center">On Windows? Get <a href="https://weej.zolfer.com">WeeJ</a>.</p>

<p align="center">
  <img src="docs/screenshots/theej-boards-draw-light.png" width="900" alt="Settings, Boards: a board of 5 knobs, 5 faders and 5 buttons drawn as it moves, each with its job, and knob A's jobs ticked beside it">
</p>
<p align="center"><a href="#screenshots"><b>More screenshots</b></a></p>

## Install

1. [Download the DMG](https://github.com/zolferfigueiredo/theej/releases/latest), open it and drag TheeJ to Applications.
2. Open TheeJ. It's signed and notarized by Apple, so macOS only asks you to confirm the first time. It then asks which language to use, starting from your Mac's.
3. Settings opens on General and asks how many boards you have, then adds them one after another: pick DIY (Arduino), SMC-Mixer or Other MIDI, and plug it in. A deej board or another MIDI controller is calibrated next (a deej board can skip it), an SMC-Mixer needs none, and the Boards tab then shows them to choose what each control does.

Or install it with [Homebrew](https://brew.sh/):

```bash
brew tap zolferfigueiredo/theej https://github.com/zolferfigueiredo/theej
brew install --cask theej
```

You need:

- macOS 14 or later, on Apple silicon or Intel
- Any deej board, over USB, and your Arduino sketch stays as it is. Or an M-VAVE SMC-Mixer, over USB or Bluetooth MIDI, or any other MIDI controller. As many as you like, at once.
- For an external monitor's own brightness and contrast: Apple silicon and [m1ddc](https://github.com/waydabber/m1ddc) 1.3 or later (`brew install m1ddc`)
- For one app's volume: macOS 14.2 or later
- TheeJ in Applications, for launch at login and updates

**Quit MonitorControl, BetterDisplay or any similar app first.** Two apps writing the same screen over I2C fight over the value.

## Features

- **One knob, several jobs.** The volume of your Mac, your mic, its alerts, a single app, the app in front or all the others, a screen's brightness or contrast, Night Shift, a keyboard backlight, screen zoom. Tick several, of any kind, and they all follow the knob or fader.
- **Your board, drawn.** The Boards tab draws any board with its knobs and faders moving as you move the real ones, and what each one does under it. Click a control, or just move it, to tick its jobs beside the drawing, or switch to List to see every control at once.
- **Any number of boards.** A deej board, an M-VAVE SMC-Mixer and other MIDI controllers side by side, each with its own profiles, shortcuts and calibration.
- **The SMC-Mixer, ready to go.** Its 8 faders, 8 knobs and 43 buttons are known, over USB or Bluetooth, in DAW or CC mode. Settings draws it as it sits on your desk, and its M buttons light up while their fader is muted.
- **Lights that dance.** The SMC-Mixer's buttons can show one of 28 light patterns, from Fire and Comet to a binary clock and three EQs that follow your Mac's sound, and the light over a fader blinks while its knob turns.
- **Buttons that do things.** Play/pause, the volume keys, mute a fader, open an app or a website, press a shortcut, Night Shift, lock, sleep, switch profiles. Several at once, if you like.
- **The real macOS HUD.** It shows up on the display the knob controls, or for screen zoom the one with the pointer, with the app's own icon for an app's volume.
- **Finds your controls by itself.** Calibration reads every knob and fader at 0% and at 100%, then has you turn each one back, so it learns which input each is on and which way round it is wired.
- **Profiles that travel.** Export a profile to a file and import it on another Mac, or in WeeJ, TheeJ for Windows. Or start one from a deej `config.yaml`.
- **Profiles on a shortcut.** Switch every control's jobs at once, from the menu bar, a button or any app. One shortcut can switch several boards.
- **A volume response to pick.** Linear or Logarithmic, for a board's faders and for its knobs. Logarithmic gives quiet volumes more of the travel. An SMC-Mixer starts with it, other boards with Linear, and only volumes follow it.
- **No jumps.** A knob takes up a new job the next time you move it, so switching profiles never jumps the volume or a screen. An SMC-Mixer's endless knobs carry on from where their job is.
- **Every level at a glance.** The menu lists each board with its jobs and their levels, one per line, each app with its icon.
- **Follows your audio device.** Switch outputs or inputs, Bluetooth headphones included, and the knobs follow.
- **USB DACs too.** Master volume works on a DAC whose volume macOS can't set: TheeJ turns its sound down itself, as it does an app's. Quit TheeJ and the DAC plays at its own level again.
- **Twin screens stay put.** Identical panels stay left and right across sleep and replug.
- **Any number of knobs.** As many as your sketch sends, from A to Z, then A2, B2 and on.
- **Same firmware.** Speaks the deej serial protocol, unchanged, at the baud rate your sketch uses.
- **Few permissions.** Shortcuts need no Accessibility or Input Monitoring access. App volume asks macOS for audio recording access, once. Only a button that presses keys or media keys needs Accessibility, which macOS asks for when you apply one.
- **Speaks 12 languages.** Deutsch, English, Español, Français, Italiano, Polski, Português, Русский, Українська, 中文, 日本語 and 한국어. **Language** on the General tab changes it at once, open windows included.
- **Lives in the menu bar.** Out of the Dock and Cmd+Tab unless Settings is open or you keep it in the Dock. Reconnects on its own, can launch at login, and installs updates in one click.

## Screenshots

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/theej-boards-draw.png">
    <img src="docs/screenshots/theej-boards-draw-light.png" width="900" alt="Settings, Boards, Draw: a board of 5 knobs, 5 faders and 5 buttons drawn as it moves, each with its job, and knob A's jobs ticked beside it">
  </picture>
</p>
<p align="center"><sub>Settings, Boards: the board drawn as it moves. Click a control, or move it, to tick what it does</sub></p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/theej-boards-list.png">
    <img src="docs/screenshots/theej-boards-list-light.png" width="900" alt="Settings, Boards, List: the knobs, faders and buttons in three columns, each with its jobs or actions">
  </picture>
</p>
<p align="center"><sub>Or as a list: every knob, fader and button with what it does. Drag a control's jobs onto another</sub></p>

<p align="center">
  <img src="docs/screenshots/theej-hud-volume.png" width="200" alt="The macOS volume indicator, raised by a knob">
  &nbsp;&nbsp;&nbsp;
  <img src="docs/screenshots/theej-hud-microphone.png" width="200" alt="TheeJ's microphone indicator">
  &nbsp;&nbsp;&nbsp;
  <img src="docs/screenshots/theej-hud-app.png" width="200" alt="An app's volume, with the app's own icon">
</p>
<p align="center"><sub>The indicator on the display a knob controls: the volume, the microphone, and one app's volume with its icon</sub></p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/theej-settings-general.png">
    <img src="docs/screenshots/theej-settings-general-light.png" width="460" alt="Settings, General: a connected board with its gear, then App with the language and m1ddc, and Menu bar with the icon options and the profile list">
  </picture>
</p>
<p align="center"><sub>Settings, General: your boards, each on or off with its gear, then the language and the menu bar</sub></p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/theej-calibration.png">
    <img src="docs/screenshots/theej-calibration-light.png" width="420" alt="Calibrate Desk board, step 2 of 15: turn Knob B back to 0%, with Start again, Skip and Cancel">
  </picture>
</p>
<p align="center"><sub>Calibration reads every knob and fader at 0% and at 100%, then finds each one as you turn it back</sub></p>

## What a knob or fader can do

- **Master volume**: the current output device, through CoreAudio.
- **Microphone volume**: the input volume of the current input device, the same slider as in
  System Settings, Sound.
- **System sounds**: the alert volume, the Alert volume slider in System Settings, Sound. TheeJ sets it
  with AppleScript's own `set volume alert volume`, which needs no permission, once the knob settles.
- **An app's volume** (macOS 14.2 or later): an app picked under Apps, from silent at the bottom of
  the knob to the app's own level at the top. macOS has no volume per app, so TheeJ captures the
  app's sound with a Core Audio process tap and plays it back at the knob's level, about a hundredth
  of a second later. That has three consequences. macOS must allow TheeJ under Screen & System Audio
  Recording, which Apply asks for the first time, and a yes works at once. The app is captured whenever it plays, even at the top of the knob, since going between
  its own sound and TheeJ's while it plays would cut it, so macOS shows its recording indicator
  meanwhile. And a sound can lose its first tenth of a second. The app is back to its own level,
  uncaptured, when TheeJ quits, or when no profile in use gives it a knob. It needs a TheeJ signed
  with a certificate, as the release is: macOS gives an ad hoc build silence without asking.
- **Focused app** (macOS 14.2 or later): the volume of the app in front, the same way, except that
  an app is captured only once turned down, and, back at the top, until it goes quiet: the first turn
  down from the top while it plays is a short cut. An app keeps its level when another comes to the
  front, until TheeJ quits or no profile has Focused app. With TheeJ in front, the knob does nothing.
- **Other apps** (macOS 14.2 or later): the volume of every other app in the Dock, the same way as
  Focused app, as deej's `deej.unmapped`. That leaves out the apps a knob of a board's active
  profile names and the ones Focused app has turned, which have volumes of their own.
- **Built-in display brightness**: the Retina panel, through DisplayServices.
- **Built-in display contrast**: the Accessibility "Display contrast" setting, normal at the bottom
  of the knob and maximum at the top. External screens ignore it.
- **Night Shift warmth**: off at the bottom of the knob, then from least to most warm, on every
  screen. It is macOS's own Night Shift, so a schedule still switches it on and off at its set
  times.
- **Screen brightness** and **Screen contrast**: each external screen over DDC/CI, through
  m1ddc. A screen that DDC/CI can't reach, such as a virtual one from OpenDisplay or Sidecar, is
  dimmed by TheeJ instead, until TheeJ quits, and has no contrast.
- **Built-in keyboard backlight**: the MacBook keyboard. macOS still turns it off when the keyboard
  sits idle or the room is bright, and brings it back at the knob's level.
- **External keyboard backlight**: a QMK keyboard with VIA, such as a Keychron K8 Pro, on its USB
  cable (not Bluetooth). No permission is needed. Nothing is saved to the keyboard, so unplugging it
  brings back its own level. The knob sets brightness only: a light switched off on the keyboard
  has to be switched back on there.
- **Screen zoom**: 1x at the bottom of the knob, up to 10x at the top, with the pointer kept in the
  middle of the view as it moves. No permission is needed. TheeJ sets the zoom in WindowServer, as
  Accessibility Zoom does, and follows the pointer itself, because Zoom can't be set to a level from
  outside. Several displays zoom as one picture. Quitting TheeJ zooms back out. Use it or
  Accessibility Zoom, not both at once.

The volumes follow the knob as it turns, but for System sounds, which is only heard when an alert plays.
Everything else waits for the knob to settle, as described under On-screen feedback.

## What a button can do

A button does any number of these, in order, each time it is pressed:

- **Media**: Play/pause, Previous track and Next track, as the keyboard's media keys, and Volume up,
  Volume down and Mute all sound, as the volume keys with their HUD. A Mac has one key for play and
  pause and none for stop, so those are one action.
- **Apps**: Open an app, which brings it forward when it is open already, Close an app, and Open a
  website (http and https only).
- **System**: Mute microphone, Press a shortcut (any keys, recorded in Settings), Night Shift on/off,
  Turn off screens, Lock the Mac and Sleep.
- **Claude**: Allow or accept, Always allow, Deny request, Stop Claude, Dictate, New session, Previous
  session and Next session, the Changes, Files, Terminal, Browser and iOS Simulator panels, Side chat,
  and the permission mode and model menus, for the Claude app. They press its own keys, such as ⌘Return
  to allow a request or send its main suggested reply and Esc to deny or stop, so have Claude in front.
  A suggested step such as **Commit changes** has no key, and some requests, such as the one to work in
  a folder, have none either, so those still need a click. The iOS Simulator panel, which Claude has on
  macOS 15 or later with Xcode, comes with no key: once, in Claude's Settings, under **Keyboard
  shortcuts**, set **Open iOS Simulator** to ⌃⇧⌘S.
- **TheeJ**: Previous profile, Next profile, Go to a profile, and Open Settings, on the board the
  button is on, and Next button lights, Previous button lights, Button lights on and Button lights off,
  for the SMC-Mixer the button is on, or every SMC-Mixer when it is on another board. The HUD names
  the pattern it moves to.
- **Function keys**: F13 to F20, keys no Mac keyboard has, for another app to take.
- **Knobs**: Mute a knob or fader of the board, which sets its jobs to 0 until pressed again, when
  they go back to where the control now is. On an SMC-Mixer the button lights up while it is muted.

The media keys, Press a shortcut and the Claude actions post key presses, which macOS only allows an app under
Accessibility in Privacy & Security; Apply asks for it when a button first does one of them. A new
SMC-Mixer profile has M1 to M8 muting faders 1 to 8, and the « and » buttons stepping through the
profiles.

## How it works

Upstream deej is Windows-only for audio (it uses Windows Core Audio for per-app sessions). TheeJ is a
small Swift app that speaks the same serial protocol and drives macOS instead.

- It reads the deej serial protocol at the board's baud rate, 9600 by default, however many sliders
  the sketch sends. It finds the serial port by itself, leaving alone the ones other boards use, and
  reconnects when the board is unplugged.
- A **MIDI board** goes through CoreMIDI, with no driver: the SMC-Mixer is a standard USB MIDI device,
  and over Bluetooth macOS connects it in Audio MIDI Setup (Window, Show MIDI Studio, the Bluetooth
  button). Over USB it has two ports that both send everything, so TheeJ reads only its Master port.
  Its knobs, faders and buttons are read in DAW (Mackie) mode or CC mode alike, and its button lights
  are sent no more than 4 at a time. Lit buttons pull the faders' readings down a little for a few
  seconds, which TheeJ ignores unless a fader moves further than that.
- An SMC-Mixer's **Button lights**, in its settings, run a pattern on its 32 strip buttons; pressed
  buttons and mutes still light up over it. The bottom row stays dark, since lighting it makes the
  mixer report fader moves nobody made. The light over a fader blinks while its knob turns, by sending
  the mixer a fader position other than the real one, and stops by sending the real one. The mixer can't
  be asked for it, so a strip's light only blinks once its fader has moved since the mixer was plugged
  in. The three EQ patterns follow the Mac's sound through a Core Audio
  tap on every app, which macOS asks you to allow under Screen & System Audio Recording, and shows its
  recording indicator for while an EQ runs. Nothing is recorded or kept: the sound only lights the
  buttons.
- The **output and input volume** go through CoreAudio, in-process, with no `osascript`, and follow
  whichever devices are current.
- **Each app's volume** goes through Core Audio process taps (macOS 14.2), and the **alert volume**
  through AppleScript's Standard Additions, run in TheeJ itself.
- **External screens** go over DDC/CI through m1ddc. Screens are identified by their CoreGraphics
  UUID and ordered by on-screen position, so two identical panels stay left and right. When a
  brightness write fails, a black window that lets clicks through dims the screen, so screenshots of
  that screen come out dimmed too.
- The **built-in display**, **Night Shift**, the **MacBook keyboard** and **screen zoom** go through
  private macOS frameworks, so a future macOS update could break them. A **VIA keyboard's backlight** goes over USB.
- The HUD is macOS's own, asked for over XPC to `com.apple.OSDUIHelper`.
- It counts the copies in use: a random ID made for this copy, that it was installed, updated or used that week, TheeJ's version, the macOS version
  and the chip type go to `stats.zolfer.com`: when it's first opened, when it's updated and otherwise once a week. No name, board, profile or app is
  sent, your IP address isn't stored with it, and the data is deleted after 2 years. **Send usage data** in General turns it off, which also deletes
  the ID.
- **Check for updates…** asks GitHub for the newest release and sends nothing about you, and an update downloads from that release.
  An update installs only if it's signed by the same developer, and only into the copy in
  Applications. While it installs, a window shows each step under a loading bar; **Reopen** then
  starts the new version. When an automatic check finds a new version, a notification says so once;
  clicking it offers Update Now. Before you choose, the question lists what's new in each version
  since yours, in the app's language.
- Only one copy runs at a time. Opening TheeJ again while it runs, from Finder, Spotlight or `open`,
  brings up Settings, which is the way back with the menu bar icon hidden.

<details>
<summary><b>The menu bar</b></summary>

An icon in the menu bar shows whether a board is connected. Settings offers three looks:

- **Mixer**, the default: the app icon's three faders cut out of a tile. With no board connected, all
  three knobs drop to the bottom.
- **Dial**: a knob in a track, lit up to its pointer. With no board connected, the pointer drops to the
  minimum and the track dims.
- **App icon**: the app icon itself, the same whether connected or not.

Mixer and Dial follow light and dark menu bars, and on the menu bars of the displays you are not
using they stay as bright as macOS's own icons. Both icons are drawn in code in
[Icons.swift](Sources/TheeJ/Icons.swift), the menu bar one by `makeIcon` and the app icon by
`makeAppIcon`.

Clicking it opens Settings. Right-clicking it, or Control-clicking, opens a menu: Settings first,
then Show levels, on by default and there only while a board is connected, then a block for each
board that is on, headed by its name and whether it is connected. Under the heading come the live
value of every one of its jobs, one job per line in control order, an app's with its icon, then its
profiles, with a check by the active one and each one's shortcut. Then come Launch at login and Keep
in Dock, About TheeJ, which opens the About tab of Settings, Check for updates… with Check
automatically (daily, weekly by default, or never), and Quit TheeJ. Settings can leave the profiles
out.

While its window is open, TheeJ has a menu bar like any app's: TheeJ, File, Edit, Window and Help. ⌘W and
⌘Q close the window there, and only Quit TheeJ quits.

Settings can show each connected board's profile name beside the icon, or hide the icon altogether.
**Keep in Dock** pins a shortcut to TheeJ in the Dock, as the Dock's own Keep in Dock does; clicking it
opens Settings.

</details>

<details>
<summary><b>Settings and calibration</b></summary>

**Settings** has three tabs, laid out in groups as System Settings is: **General** for the boards and
the app's own settings, **Boards** for what each control does, and **About**. A tab too tall for the
screen scrolls.

**General** lists every board with a switch that turns it on or off at once, its name, which opens it
on the Boards tab, its type, whether it is connected, and a gear for its own settings. With no board
yet, it asks how many you have and adds them one after another. **Add board**
asks for a name, the type (DIY (Arduino), SMC-Mixer or Other MIDI), the device it is on, and for a
DIY board or another MIDI controller, its baud rate and how many knobs, faders and buttons it has;
Next then calibrates it. The gear holds the board's name, its status with Reconnect, the device and,
for a DIY board, its baud rate and **Speed**, for an SMC-Mixer its **Button lights**, then the board's
**Next profile** and **Previous profile** shortcuts, with Remove board and Calibrate. Its Save applies at once. Under the boards,
**App** holds **Language**, **Launch at login** (the same login item as the menu's, for the copy in
Applications), **Send usage data** (on) and, on Apple silicon, whether m1ddc is installed and working, with a button that installs it, or reinstalls one that fails. **Menu bar** holds **Show icon**, **Show profile name**, **Profile list**, which puts the
profiles in the menu, and **Icon** (Mixer, Dial or App icon).

**Boards** shows one board at a time, connected or not, with its status beside it when it is not. Its toolbar picks the board and the profile you are
editing, and its ⋯ menu edits the profile's name and shortcut, adds a profile, removes the one shown,
imports or exports a profile, or opens the board's settings. **Draw** draws the board: an SMC-Mixer as
its panel sits, any other board as a row of knobs, one of faders and one of buttons, until the gear
beside Draw arranges it, with arrow keys that move the picked control along its row or to the row
above or below. Its knobs and faders move with the real ones. Click a control, or move or press it on
the board, to pick it, and the group beside the drawing lists everything it can do, ticked where it
does it. **List** shows the knobs, faders and buttons side by side instead, and a click on one opens the
same list beside it; drag a
knob or fader by the six dots before its name onto another of its kind to move its jobs there, while
the controls stay where they are. Draw or List sticks per board.

**Export…** saves the profile shown to a file in WeeJ's format, so WeeJ reads it too. **Import…** adds
a profile from such a file, or from deej's `config.yaml`. The board's settings travel along: speed, volume
response, button lights, and the shortcuts for the next and previous profile. Its name, connection
and calibration don't, as they belong to the one board. Jobs land on the same controls, and buttons
and settings only come from the same type of board. From Windows, apps and the buttons that open or close an app or
press keys stay behind, since they name Windows programs and keys, as does Stop, which a Mac has no key
for. From deej, master, mic, monitor brightness, `system` as System sounds, `deej.current` as Focused
app and `deej.unmapped` as Other apps come in, each on the knob or fader that reads its slider, or on a
MIDI board the one at its place. A line under the toolbar says what was left out.

A knob's or fader's list holds the jobs under [What a knob or fader can do](#what-a-knob-or-fader-can-do),
each under the header of its section: Volume, Brightness, Contrast, Night Shift, Keyboard backlight,
Zoom or Apps. Clicking a job ticks it and clicking it again unticks it, so one control can do several
at once, of any kind, and Clear at the top unticks them all. Apps starts with Focused app and Other apps,
then lists the apps that make sound: the ones playing right now, the well-known players, browsers and
call apps you have installed, open or not, and any app a profile already uses. Other… at its end picks
any app from Applications. Brightness and Contrast list one Screen per external screen plugged in,
counted left to right by their position in System Settings, plus any a profile already uses while it is
unplugged. A button's list holds the actions under [What a button can do](#what-a-button-can-do); one that needs a setting, such as a website or the
keys to press, asks for it under its tick, or in List under the button's name.

The search box above either list finds items by their name or their section's, whatever the case or
accents. A click on a section's name folds it, and folded it shows how many of its items are ticked.
TheeJ remembers which ones are folded, for every board.

Those jobs and actions belong to a **profile**, which also has a name and an optional keyboard
shortcut. Each board has its own. Switch profiles from the menu bar, with a button, or with a
shortcut from any app, and the new profile's name shows on screen, in a square like the HUD's, with
the board's name when you have several. Under it, as in WeeJ, a dot per profile of the board marks
where this one sits, or past 9 profiles a count such as 2/12. Next profile and Previous profile step
through a board's profiles in order, wrapping round at either end. One shortcut may switch several
boards at once: Settings says which other boards use it. To set a shortcut, click Record Shortcut and
press it; it needs ⌘ or ⌃, can't be one this board or another app already uses, which the button says,
and Escape cancels. The ✕ after a shortcut removes it, as does Delete while recording. Shortcuts need
no Accessibility or Input Monitoring permission.

**About** shows the version, with Check for updates…, and links to the website, to zolfer.com, to WeeJ, TheeJ for Windows, and to deej.

**Apply**, at the bottom of every tab with Close, applies at once, makes each board's profile shown the
active one, and leaves the window open. It stays off until something changes, and goes off again once
applied. A control given a new job, by Apply or by switching profiles, takes it over the next time you
move it, so neither ever jumps the volume or a panel to wherever that control happens to sit.

**Calibration** finds a DIY board's or another MIDI controller's controls. It opens after Add board,
from the board's gear, and on its own when a board connects with a
control it hasn't found yet. An SMC-Mixer's controls are known, so it needs none.

1. Turn every knob and fader to 0%, and press Next.
2. Turn every knob and fader to 100%, and press Next. That gives each input its ends and its
   direction, so pots wired the other way round need nothing.
3. For each knob and fader in turn, turn it back to 0%.
4. Press each button three times.

**Skip calibration**, on a DIY board with a control not found yet, goes straight to the board: the controls
take the values in the order the sketch sends them, knobs first, then faders, then buttons, each over its
whole travel. Calibrate from the board's settings if one turns the wrong way or is mixed up.

A short sound marks each control found, so you can watch the board rather than the screen. Moving a
control it already found gets an orange reminder of which one that is, as does an input that didn't
move between 0% and 100%. Skip keeps a control as it was, Start again goes back to the 0% reading,
Cancel leaves everything as it was, and Finish keeps what was found and opens the board in Settings.
Every control holds still for the whole run.

A knob only shows up once the Arduino sketch sends its value. Skip one the sketch does not send.

</details>

<details>
<summary><b>On-screen feedback</b></summary>

Turning a knob shows the same HUD macOS shows for its own brightness and volume keys, on the display
that knob controls. A knob with several jobs shows one HUD per display, its first job's there. macOS
only raises that HUD from its media key handler, so TheeJ asks for it directly over XPC to
`com.apple.OSDUIHelper`.

The HUD tracks the knob live. Everything but the volumes only changes once the knob has been still
for a moment, so a turn lands as one clean change when you let go instead of flickering the panel
through every position on the way. The volumes follow the knob immediately. macOS has no icon
for a microphone, the alert volume, contrast, Night Shift, zoom or an app, so for those TheeJ draws the
same square itself, with a microphone, a bell, a half-filled circle, a moon, a magnifying glass and a
stack for Other apps from SF Symbols, and the app's own icon, the one in front for Focused app. If the
HUD ever stops working it is ignored: the change itself still happens.

</details>

<details>
<summary><b>Jumpy knobs</b></summary>

If a knob's HUD jumps around while you turn it, the pot's track is oxidised. The wiper loses
contact for anywhere from 15ms to a few hundred ms and the Arduino reads a stray value, often near
the ends of travel. It builds up on knobs that rarely move, which is why the volume knob stays
clean.

Sweep the knob slowly from end to end a dozen or so times. Recordings of this board showed a dirty
knob reading clean within about 15 seconds of sweeping. A drop of potentiometer contact cleaner makes it last. The panel is
protected meanwhile: everything but the volumes only applies once the knob settles, so a stray
reading shorter than the Speed setting's wait never reaches a display or a light. If a panel flashes
on a faster Speed, go back to Slow.

</details>

## Build from source

Needs Xcode command line tools (`xcode-select --install`). External screens also need m1ddc on
Apple silicon; on Apple silicon, the General tab of Settings shows whether it's installed, and its
Install button runs the command below in Terminal.

```bash
brew install m1ddc
./run.sh
```

`run.sh` builds with `scripts/build.sh --fast` (a debug build for this Mac, without
the tests, in `.cache/run/`), then quits any running TheeJ and opens the new build with its output in the terminal,
where it prints live slider values so you can see which physical slider is which index. It is opened
by macOS rather than run by the terminal, so macOS asks whether TheeJ may record audio, not the
terminal. Its first run also turns on the repository's git hook, which refuses commits made directly
on `main`.
`scripts/build.sh` installs and quits nothing. It runs the tests (`swift test`), builds a universal app for
Apple silicon and Intel and writes `dist/TheeJ-<version>.dmg`, which is not notarized. It signs with
the certificate in `SIGN_ID`, or ad hoc without one. `./scripts/build.sh app` stops at the unsigned app in
`dist/dmg/`, and `./scripts/build.sh dmg` signs that app and makes the DMG.

```bash
./run.sh /dev/cu.usbserial-1130     # force the first DIY board's port (list them with ls /dev/cu.*)
./run.sh -testNotifications YES     # show the update notification, offering the next version
swift run TheeJ --screenshots docs/screenshots   # retake the Settings and calibration screenshots, with a made-up board
swift test                          # run the tests
```

**Run at login.** The app in Applications turns this on with **Launch at login** in the menu. For a
build of your own, `./scripts/install.sh` builds it, puts it in Applications and opens it with a LaunchAgent
that starts at login and restarts on crash, logging to `/tmp/theej.log`. It signs with your Developer
ID or Apple Development certificate when you have one, so Login Items shows TheeJ by name and icon.
`./scripts/install.sh /dev/cu.usbserial-1130` bakes the first DIY board's port into the agent, and
`./scripts/install.sh --uninstall` removes the agent and leaves the app. Quit from the menu really does quit: the agent uses
`KeepAlive` with `SuccessfulExit` set to false, so a clean exit is left alone while a crash is still
restarted.

**Release.** `./scripts/release.sh` builds `dist/TheeJ-<version>.dmg`, taking the version from
[Info.plist](Info.plist). The app and the DMG are signed with Developer ID,
notarized and stapled, and the DMG is published as a GitHub release of the current commit, which
must be pushed. Notarization needs a one-time `xcrun notarytool store-credentials beehan` with an App
Store Connect API key, as the top of `scripts/release.sh` shows; ClaudioStat uses the same profile.
The release's text is the English notes, and its `latest.json` carries the notes of every
version (betas only in a beta), which the app shows before it updates.

Each version's notes are `release-notes/<version>.json`: its `version`, its `date` and, for each of
the 12 languages, the same lines saying what changed. Write it in the pull request that raises the version.

Raising the version is the release: a push to `main` that changes `Info.plist` is released by `.github/workflows/release.yml`, and no other merge starts it. A throwaway virtual Mac on z's Mac runs `./scripts/release.sh build`, then a self-hosted runner on the Mac that holds the Developer ID key runs `./scripts/release.sh sign`, so the key never leaves its keychain. No pull request starts it. The runner, set up once on that Mac:

1. On GitHub, open Settings > Actions > Runners > New self-hosted runner (macOS, ARM64), and download it into `~/www/actions-runner/theej` as that page shows.
2. From a terminal where `gh` and Homebrew are on the PATH (the runner keeps that PATH), run `./config.sh --url https://github.com/zolferfigueiredo/theej --token <the token on that page> --labels release --name theej-mac --unattended`, then `./svc.sh install`. Then run `plutil -remove SessionCreate ~/Library/LaunchAgents/actions.runner.zolferfigueiredo-theej.theej-mac.plist` and `./svc.sh stop && ./svc.sh start`: with its own session, the runner can't use the login keychain, and `codesign` fails with errSecInternalComponent. The runner then starts at login, and `~/www/actions-runner/run.sh` starts every runner in that folder.
3. Under Settings > Actions > General > Fork pull request workflows, choose "Require approval for all external contributors", so a fork's pull request can't reach the runner.
4. On the first release, let `codesign` and `notarytool` use the keychain.

While that Mac is off or logged out, the sign job waits; Re-run failed jobs retries it with the same build.

**CI** builds and tests every pull request that changes more than texts and helper scripts on macOS, counting any compiler warning as an error. It also runs shellcheck on the scripts, fails a pull request that changes the app without
raising its version in `Info.plist`, and fails one whose version has no release notes.

<details>
<summary><b>Tuning</b></summary>

The boards, what each control does and which input it is on live in Settings, not in source. A
fresh install has no boards. They are stored as JSON under `boards` in the `com.zolfer.theej`
defaults domain: `defaults read com.zolfer.theej boards` shows them, and `defaults delete
com.zolfer.theej` followed by a restart clears everything. The knobs and profiles of TheeJ 1.8 and
earlier become board d1 the first time 2.0 starts, with Invert turned into each knob's direction. The
old keys are left as they were, so going back to 1.8 finds them.

Constants in [Dispatch.swift](Sources/TheeJ/Dispatch.swift), [Setup.swift](Sources/TheeJ/Setup.swift)
and [HUD.swift](Sources/TheeJ/HUD.swift), then rebuild:

- `deadzone`: `0.01` (1%, about 10 ADC counts). Raise it if a value drifts while you aren't
  touching the slider, lower it if the steps feel coarse. It is also how close to an end counts as
  the end, so a knob turned all the way down always reaches 0.
- `Speed.settle`: `0.3`, `0.22`, `0.18` and `0.15` seconds, the waits behind the Speed setting.
  Every knob but the volumes applies only once it has been still this long, and every movement
  restarts the wait. This is also what hides wiper contact bounce, where a moving pot briefly
  reports its neighbour's value for up to about 0.11s, so keep every one above that. The volumes
  are not affected.
- `osdChiclets`: `100`, the HUD bar resolution. Drop it to `16` for the classic segmented look.
- `osdFadeMsec`: how long the HUD stays up.
- `LightGuard.window` and `LightGuard.steps`, in [Mixer.swift](Sources/TheeJ/Mixer.swift): `5`
  seconds and `5` steps of 127. For that long after an SMC-Mixer's lights change, a resting fader's
  move this small is taken for the lights pulling its reading, not a hand.

Turning a brightness knob fully down sets the backlight to 0 and the panel goes black, and a screen
contrast knob at 0 leaves it close to black too. The knob is the way back.

</details>

## Disclaimer

Unofficial. An independent client for the [deej](https://github.com/omriharel/deej) serial
protocol and for MIDI mixers, not affiliated with deej, M-VAVE or Apple, and it contains no deej code. It relies on private
macOS frameworks that a future macOS update may change or remove.

## License

[MIT](LICENSE)

---

<p align="center">
  If TheeJ is useful to you, please consider giving it a ⭐<br>
  It helps other deej builders find it. Thank you!
</p>

<p align="center">
  Made with ❤️ for the deej community by <a href="https://zolfer.com">zolfer.com</a>
</p>
