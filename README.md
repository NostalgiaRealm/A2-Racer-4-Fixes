# A2 Racer 4 Fixes

Fixes for the PC version of **A2 Racer 4**:

- the race runs at the resolution of your display, whatever its shape: 16:9, 16:10, 21:9, 32:9, 4:3 or 5:4. It finds that out by itself each time it starts;
- the crash at race start on modern graphics cards is gone;
- the black edges around objects on current graphics drivers are gone;
- the game no longer needs its CD in the drive;
- surfaces no longer flicker where they meet, from Windows Vista on;
- cars no longer lift their nose, lose their drive or crawl on modern PCs: from 25 frames per second up the car physics no longer depend on the frame rate, or on how long the PC or the game has been running;
- the 3, 2, 1 before a race is back, after v1.1.0 to v1.4.0 of this patch lost it;
- from Windows Vista on the screen runs in 32-bit color instead of 16-bit, which Windows 8 and newer only emulate;
- cars no longer climb invisible ramps or hang in the air, a bug in the game's physics engine that showed mostly from 66 frames per second on and made them pull their front up and stop driving;
- pressing Enter, or the game putting a car back on the road, now actually frees the car;
- a car that really gets caught on something, with its wheels in the air, goes back on the road by itself;
- police cars, the chase camera, car lighting, skid marks, smoke, mud and water, pickups and more no longer change with the frame rate from 25 frames per second up;
- the menu no longer stops with an error when Windows has been running for 25 to 50 days, and the turbo and the smoke work then too;
- under Wine the screen no longer stays black for 6 seconds before the menu, at startup and after every race;
- when Direct3D refuses its 3D device at the start of a race, the game now says why, instead of stopping with "Unhandled exception!";
- on Windows 10 and 11 the race also runs on displays wider or taller than 2048 pixels, such as 2560x1440, 4K and ultrawide: the patch removes the 2048-pixel limit of old Direct3D from memory while the game runs, and otherwise falls back to the largest resolution of the same shape that Direct3D accepts;
- with the 3D card off, the race no longer stops at once on Windows 11 with "could set entries";
- the T key, which makes your racer call out a remark, now works for Barbarally too, and Tommy and James have all of theirs;
- a race with De Schaduw's truck, the car of Davilex's car update, no longer overwrites the police radio's memory, which could stop the race;
- cars that drive a fixed route when you get near, such as the police cars that jump off the ramps on the highway, now stay on their route and make it up the ramp;
- normal traffic trips far less over the seams between the triangles of the road, which could leave a car on its side or roof on an empty road;
- the race can be drawn at twice the size and scaled down (supersampling), which smooths the jagged edges, when you ask the patcher for it;
- the communicator no longer loses the photo of a message after the dashboard key (5), and no longer drops a message that arrives just after the previous one.

They consist of a patched `spel.dat` executable module that holds these fixes, small patches to `menu.exe` for the CD check and the long uptime and to `A2Racer4.exe` for the wait before the menu, and an automatic patcher called `A2Racer4Fixes`, for 64-bit and 32-bit Windows and Linux, that applies them to the game folder you choose. You run the patcher once.

The game uses `spel.dat` as the executable module for the DirectDraw/Direct3D racing portion of the game, even though the file extension is `.dat`.

## Crash fix for modern graphics cards (v1.0.4)

On a current graphics card the original game crashes as soon as a race starts: the screen goes black and the game hangs or closes. The game measures its texture memory by creating textures until the card refuses, and keeps them in a list with room for 1024. Any card with more than about 128 MB of video memory overflows that list. This is why the game used to need dgVoodoo with `VRAM` set to 128 MB or less.

Since v1.0.4 the patcher fixes this. The dgVoodoo `VRAM` setting no longer matters, and the race also starts with plain Wine or D7VK.

- Already using an older version? Run the new patcher on your game folder, whichever version you had. Your original 4:3 files stay in the `4x3_backup` folder.
- Game versions 1.00 and 1.01 use an identical `spel.dat`, so both are supported.
- The technical details are in [`README_technical_spel.dat.md`](README_technical_spel.dat.md#patch-part-4-texture-memory-crash-fix).

## Black edges around objects (v1.2.0)

Some current graphics drivers show black around trees, signs, HUD digits and other objects with transparent parts. It looks the same with bilinear filtering on or off.

The game draws transparent parts with a color key: a single texture color that should be skipped, and in memory that color is black. The patch gives textures a real alpha bit, removes those pixels with the alpha test and turns the color key off.

Textures now use 5 bits for green instead of 6 wherever the driver offers a 16-bit texture format with alpha, which is what the fix needs. Elsewhere nothing changes. The difference is at most very slight extra banding in smooth color gradients.

The details are in [`README_technical_spel.dat.md`](README_technical_spel.dat.md#patch-part-6-transparency-fix).

## No CD needed (v1.2.0)

The game no longer asks for its CD. Install it from the disc once, and after patching you can play with no disc, drive or disc image. The patcher changes `menu.exe` as well as `spel.dat` for this, and keeps the original in the `4x3_backup` folder. The intro video plays from the game folder.

## Car physics (v1.4.0)

On modern PCs cars could pull their nose up, lose their drive or crawl, and traffic did this most of all. Four bugs in the game caused it, and they are all fixed:

- **Traffic lifted its nose.** The game gives traffic one push per frame, with an amount that suits about 25 frames per second. At 60 frames per second that is more than double, and because the force sits low on the vehicle, the nose comes up, by up to 45 degrees. A vehicle like that is also a ramp for every car around it. From 25 frames per second up each frame now gets its share of the push. A slower frame gets the whole push, as it always did.
- **The clock.** The game kept its time in a number format that loses precision the longer the clock runs. After weeks of uptime the time between frames is often negative: the whole world runs in slow motion, or stands still at high frame rates, so nothing can drive. Windows 8 and newer keep counting through a normal shutdown when Fast Startup is on, so long uptimes are common. The time between frames now comes straight from the counter.
- **The turbo.** Between two physics steps only the force of the last frame counted, so the turbo of the player and the racers lost strength above 66 frames per second. Forces now add up until the next physics step, and are applied once.
- **Gas and brake.** Above 300 frames per second for the gas, and 320 for the brake, the steps of your pedals got rounded away, and the car stayed where it was with your foot down. The rounded part is now kept.

The game runs at up to 240 frames per second, or your display's refresh rate if that is lower.

Collisions can still throw a car, as they always could.

## The countdown before a race (v1.4.1)

From v1.1.0 to v1.4.0 the 3, 2, 1 and START before a race were gone. This patch kept a value in a place it took for unused, and the game clears that place when a race loads, so the digits got a size calculated by dividing by zero. The value now sits in memory the game doesn't use.

## Frame rate (v1.5.2)

The car physics stopped depending on the frame rate in v1.4.0 and v1.5.1. A new read through all of the game's code found more that counted per frame what it meant per second. From 25 frames per second up, all of this now behaves the same at any frame rate, mostly as it did at 25:

- **Police:** a chasing police car that drives faster than its target brakes with 13 percent at 30 frames per second and 2 at 165, so at high frame rates it hardly slowed down and ran into or past its target. It now brakes with at least 16. The Supercop's pedals, when it tries to get free or slows down in front of you, had the same problem.
- **Chase camera:** it moved a fixed part of the way per frame, so at 165 frames per second it followed five times as tightly as at 30, sat closer at speed and passed on every bump. If you know the game from a fast PC, the camera now lags more than you're used to.
- **Car lighting:** cars stayed dark after a shadow or a tunnel. At 165 frames per second a car standing still could stay 165 of 255 levels too dark. Now a car always reaches the light of the road, which it didn't quite do at 25 frames per second either.
- **Skid marks:** a long slide left a mark of 0.3 seconds at 165 frames per second, gone within a second. Now it's up to 1.9 seconds, and it fades in 2 to 6 seconds.
- **Smoke:** at high frame rates it stayed where it started and was gone within a second, at a quarter of its size. Below 15 frames per second it shot far ahead of the car. Now it lasts 4 seconds or more and moves as far at any frame rate.
- **Mud and water:** these filled the room for all particles in 0.15 seconds at 165 frames per second, after which sparks and debris didn't show.
- **Pickups** spun 5 times as fast at 165 as at 30 frames per second, and **animated objects**, **debris** and the shrinking of a pickup you take went by frames too.
- **Speed camera flash:** it lasted one frame, which at 240 frames per second is 4 ms. Now it lasts at least 40 ms.
- **Turbo tank:** now 10 seconds at any frame rate from 10 frames per second up. At 25 frames per second it used to be 12.

None of this changes how your own car drives, apart from how long the turbo lasts. The details are in [`README_technical_spel.dat.md`](README_technical_spel.dat.md#patch-part-13-what-still-counted-frames).

## The T key (v1.5.8)

During a race, T makes your racer call out one of his or her remarks for passing someone, such as Barbarally's "Wie het eerst bij de bar is!". Playing as Barbarally the key did nothing, in the original game as well. The game looks for each racer's remarks by number, from 00 up, and stopped at the first number that has no sound. Barbarally's three are numbered 03, 04 and 05, so it found none of them. For the same reason Tommy had 2 of his 4 and James 1 of his 4. Edgar and Kat have theirs numbered without gaps, and had them all.

The game now tries all sixteen numbers and skips the ones that aren't there:

| Racer | Remarks before | Now |
|---|---|---|
| Edgar | 5 | 5 |
| Tommy | 2 | 4 |
| James | 1 | 4 |
| Kat | 6 | 6 |
| Barbarally | 0 | 3 |

On the three chase stages, which have no opponents, the game only looked for Edgar's remarks, so T did nothing there for the other four. There it now looks for those of the racer you play as well.

Not changed: the other cars have no remarks of their own, and the communicator doesn't show a text for T, as before.

The details are in [`README_technical_spel.dat.md`](README_technical_spel.dat.md#patch-part-19-the-t-key).

## The truck (v1.5.9)

Davilex's car update adds an eighth car, De Schaduw's truck. During a race the game keeps a log of your position and damage, one entry per twentieth of the race, with room for seven cars. With the truck the entries fell outside that log: the damage ended up in the memory of the police radio, which holds its lists of sounds. When a police car then started a chase, the radio could read a sound that doesn't exist and stop the race. In the web port of the game, where this was reported on the Country etappe, the race ended with "Value out of range".

The truck is no longer written into the log. Only a debug report of the developers read it, so nothing changes in play. Without the car update the truck can't be chosen, and nothing changes either.

The details are in [`README_technical_spel.dat.md`](README_technical_spel.dat.md#patch-part-20-the-trucks-section-log).

## Cars on a fixed route (v1.5.10)

Some cars wait beside the road and drive a fixed route when you get near: the cars of a road block, and on the highway two police cars that jump off ramps towards you. Those two never made it: one slid off its route as soon as it set off and ended on its side on the bank, the other stopped dead at the foot of its ramp and went over.

This looked like something the higher frame rate had caused, but the original game does the same at any frame rate. These cars are pushed along like boxes. One that has stood still slides sideways when it sets off, and the game's own push against that turns its nose further away. And a car that has reached its speed drives flat, so its front edge catches the foot of the ramp.

These cars are now kept on the line to the next point of their route, and their nose is held up while that point lies well above them. Both police cars now go up their ramps and jump, at 30, 60 and 240 frames per second. How they land is still up to the game.

This goes for all cars of this kind on every stage. Normal traffic, the police that chase you and your opponents are not changed.

**Corrected in v1.5.11:** on the second stage this fix made the cars that start close to their ramp rear up on the spot and go over after their jump. The nose is now only held up for a car that already holds its speed, which is the case it was made for. The highway cars still make their jumps.

The details are in [`README_technical_spel.dat.md`](README_technical_spel.dat.md#patch-part-21-cars-on-a-fixed-path).

## Traffic that falls over (v1.5.11)

Now and then a car of the normal traffic lies on its side or roof on an empty stretch of road, or goes over ahead of you with nothing near it. It stands out on the Bodensee stage.

This also looked like something the higher frame rate had caused, and it isn't: the original physics do it at 30 frames per second at least as often. Traffic has no wheels. It is a box that slides over the road on its corners, and the road is a row of loose triangles. When a corner of the box goes from one triangle to the next, the physics engine sometimes sees the edge of that next triangle as something the car drives into, although the road goes on flat. The car gets a jolt as from a kerb: it loses part of its speed, the nose comes up, it rolls, and about one time in five it ends up over. Nothing in the game puts fallen traffic back, so it stays there until you have driven on.

A corner that is above a triangle of the ground and touches its edge is now treated as lying on that triangle. The edges of walls, steep banks and steps are left alone. On Bodensee, traffic that drives by itself got about a quarter of the jolts it got before, at 240 and at 30 frames per second.

This goes for every stage and every car. **Traffic can still fall over**: where the road has a real fold, step or sharp crest, where a car cuts a bend and touches a steep bank, and after a crash. In the test 9 of 242 cars fell over before and 7 of 327 after, too few to be sure of, so see this as fewer jolts, not as the end of fallen traffic.

The details are in [`README_technical_spel.dat.md`](README_technical_spel.dat.md#patch-part-22-traffic-that-trips-over-the-road).

## Antialiasing (v1.6.0)

**Supersampling** is an option of the patcher: type `2` at its question, and Enter leaves it off. The race is then drawn at twice the width and twice the height of your display and scaled down for every frame, which smooths the jagged edges of roofs, poles and cars and calms the textures in the distance. The HUD is part of that picture and keeps its size. It is four times the drawing work.

It is done this way because the game is a DirectX 5 program, and DirectX 5 gives a game no way to ask for multisampling (MSAA). The hint that DirectX 6 added is not offered by Windows 10, Wine or [D7VK](https://github.com/NostalgiaRealm/d7vk).

Supersampling stays off, whatever the patcher was told:

- with a `ddraw.dll` in the game folder, such as D7VK, dgVoodoo or DxWrapper. Those draw the picture their own way and have their own setting: with D7VK a `dxvk.conf` with `d7vk.msaa = 4` (2, 4 or 8), with [DxWrapper](https://github.com/elishacloud/dxwrapper) and its `Dd7to9` option the antialiasing setting of the AMD or Nvidia driver;
- when Direct3D refuses a picture of twice your display's size;
- with "3D kaart" off in the menu.

Anisotropic texture filtering was built too and left out: it did nothing on Windows 10. D7VK has it as `d7vk.filtering = 16`.

The details are in [`README_technical_spel.dat.md`](README_technical_spel.dat.md#patch-part-23-supersampling).

## The communicator (v1.6.1)

Two faults in the panel with the messages of the other racers, both in the original game, at any frame rate:

- **The photo after the dashboard key.** The 5 key switches the dashboard off and on. It sits between the camera keys 1 to 4 and 6 to 0, so it's easy to hit. The game shows the sender's photo once, when a message comes up. Switching the dashboard off hides it, and switching it on again brought back the panel, the text and the sender's health bar, but not the photo: the window stayed empty until the next message. The photo now comes back with the panel.
- **A message right after another.** When a message ends and nothing is waiting, the panel slides away, which takes 3 seconds. A message that arrived in those seconds was put on the leaving panel, without its photo, and never came back: you didn't see it and didn't hear its voice. Such a message now waits until the panel is away and then slides in like any other.

This came from [issue 3](https://github.com/NostalgiaRealm/A2-Racer-4-Fixes/issues/3), a screenshot of a message without its photo. The first fault gives exactly that picture. Whether it is what happened in that race isn't known.

The details are in [`README_technical_spel.dat.md`](README_technical_spel.dat.md#patch-part-24-the-communicator).

## Long uptime (v1.5.3)

Windows counts the milliseconds since it started in a 32-bit number, and Windows 8 and newer keep counting through a normal shutdown when Fast Startup is on. From 24.9 to 49.7 days that number is negative to a program that reads it as a signed number, and the game did, in a few places:

- the menu stopped with an error right at the start, so the game didn't start at all;
- the turbo did nothing;
- tyre smoke, brake dust and damage smoke never appeared;
- the lamp of the Supercop alarm stopped blinking.

All of these now work however long Windows has been running. Only a menu or race open at the very moment the count starts again from 0, after 49.7 days, isn't covered.

## "Unhandled exception!" at the start of a race (v1.5.5)

On some PCs the race stops right at the start with "Unhandled exception!" in a box titled "Fout", with or without this patch. The game's code has one way to get there at that moment: Direct3D refuses the race's 3D device, and the game carries on without it until it crashes. Why a PC refuses the device is in its driver or in Windows, not in the game, so this patch can't change that. It does change the message: the box now says "Could not create HAL device", with the error Direct3D gave. That error is what to look up, or to report.

To see every step, set `DEBUGON=1` under `[HELPDESK]` in `raser.ini`. The game then writes `debug.txt` in its folder.

On Windows 11 with a display above 2048 pixels the cause turned out to be the size of the display, fixed in v1.5.6: see [Displays above 2048 pixels](#displays-above-2048-pixels-v156).

The details are in [`README_technical_spel.dat.md`](README_technical_spel.dat.md#patch-part-16-a-refused-direct3d-device).

## Displays above 2048 pixels (v1.5.6)

On Windows 11, Direct3D refuses the race's 3D device on any screen wider or taller than 2048 pixels, with "pointer is not a dd object". So 2560x1440, 4K and ultrawide displays stopped at the start of a race: with "Unhandled exception!" up to v1.5.4, and with "Could not create HAL device" in v1.5.5. This was found on a Radeon RX 6700 XT, where the size of the display mattered, not the graphics card. A Windows 11 VM without a graphics card has the same limit, so it is in Windows itself. It very likely explains the report from an RX 7900 XTX too, though that wasn't checked on that PC.

The limit is a plain constant in Microsoft's Direct3D modules for old games, `d3dim.dll` and `d3dim700.dll`, in Windows 10 and 11. Since v1.5.7 the game removes it from those modules in memory when it starts, in its own process only: nothing on disk changes, and the change ends with the game. The race then runs at the display's own resolution. This is what dxwrapper's `LegacyD3DResolutionHack` option does, from UCyborg's project of that name.

Should Direct3D still refuse the display's size, the game uses the largest mode of the same shape that it does accept, as v1.5.6 did: 1920x1080 on a 2560x1440 or 4K display, which the display scales up like any other resolution. Where the size is accepted, including under Wine, nothing changes.

dxwrapper's `Dd7to9` option, which draws the game through Direct3D 9, gets past the limit too, by never running those modules at all.

The details are in [`README_technical_spel.dat.md`](README_technical_spel.dat.md#patch-part-17-displays-above-2048-pixels).

## The 3D card off (v1.5.6)

With "3D kaart" off, the race stopped at once on Windows 11 with "could set entries (undefined error condition)", with or without this patch: Windows refuses to set a palette that already holds the colors asked for, and the game asks twice. The game now checks what the palette holds before it stops. In this mode the race also keeps the game's own 640x480 instead of the display's resolution, because its sky and loading pictures are made for that size and software rendering gains nothing from more pixels.

On Windows 11 the race then runs, but draws its 3D in black, with or without this patch. That comes from the old software renderer in Windows, not from the game, so leave the 3D card on there.

The details are in [`README_technical_spel.dat.md`](README_technical_spel.dat.md#patch-part-18-the-8-bit-palette).

## Back to the menu under Wine (v1.5.4)

Under Wine the screen stayed black for about 6 seconds before the menu appeared, at startup and after every race.

`A2Racer4.exe`, the program that starts the game, covers the screen with a black window and runs the menu and the race in turn. While it waited for one of them to end, it didn't answer the messages for its windows. The menu switches the display to 800x600 as it starts, and Wine then waits up to 2 seconds for each window to answer that change. The launcher has three, so that was 6 seconds. Now it answers while it waits, and under Wine the menu appears within a second.

Windows didn't have this wait. In a Windows 11 VM the menu was back within 0.3 seconds after a race with the original `A2Racer4.exe` and with the patched one, which works the same there.

The details are in [`README_technical_spel.dat.md`](README_technical_spel.dat.md#patch-part-15-the-launchers-wait).

## Cars that lift up or float (v1.5.1)

This is the bug that made a car pull its front up out of nowhere and then stop driving, or stay hanging in the air. It sat in the game's physics engine, and it shows mostly from 66 frames per second on, the rate of the physics. At 51 frames per second you could race without ever seeing it, at 30 to 60 it was rare, and at 165 it came back.

When the body of a car touches a triangle of the road, the engine keeps that contact and looks at the distance to the plane of that triangle, and a plane has no edges. It also checks whether the car is still over the triangle, but something the game does once per frame threw that answer away. At low frame rates enough checks got through. From 66 frames per second on, none did. So a body that had touched a slope, a kerb or a ramp kept pressing against an invisible extension of it. Where that plane rises in front of the car, the car climbs it nose first until its front wheels are off the road.

Those checks now count at any frame rate.

## Putting a car back on the road (v1.5.1)

The reset, by Enter or by the check below, had a few faults of its own:

- It left the old contacts in place, and they went along. A car could hang from a plane far above the road with its rear in the air, however often it was reset. A car now starts without contacts.
- A reset of any car made the Enter key wait 5 seconds, so a racer that kept getting reset kept your Enter from working. Now only Enter itself makes Enter wait.
- A reset left the car listed on the lane it came from, for the rest of the race, so lanes looked taken for other cars and for the next reset.
- When the lanes of the last section of a track looked taken, the game stopped with the error `Illegal chunk`.
- On three stages it could put a car on the ground under a raised road, or on top of a tunnel. It now goes by the height of the lane in those places.

## Cars that get hung up (v1.5.0)

A car can also really get caught, on the side of a jump ramp or on a part of a bridge, or land on its roof. The game only corrected a car that spins, so a racer could stay there until the end of the race, and you had to press Enter.

A car that stands still for 3 seconds with its front or rear wheels off the ground, or tipped over, goes back on the road by itself. This goes for you, the racers and the police, and at any frame rate.

A frontal hit still lifts a car's nose, for example when you run into a truck, because the hit lands above the center of mass, which these cars have at the bottom of the body.

## 32-bit display mode (v1.5.0)

The game used to ask Windows for a 16-bit display mode. Windows 8 and newer have no real 16-bit modes and convert every frame on its way to the screen, and that gets slower as the resolution goes up. From Windows Vista on the game now asks for 32 bits. On a laptop with a Radeon 760M and a 165 Hz display that took the race at the display's normal resolution from 51 to 165 frames per second. Textures stay 16-bit, so the picture looks the same, apart from a loading picture with smoother gradients. Windows XP and older keep 16 bits, because the graphics cards of that time may not handle this.

This also means a resolution no longer needs a 16-bit mode to work.

## No more flickering (v1.3.0)

Where two surfaces lie close together, the game used to flicker. Its 16-bit Z-buffer is too coarse for how far it can see. From Windows Vista on the patch asks for 24 bits, or 32, and falls back to 16 if the driver has neither. This used to need dgVoodoo. Windows XP and older keep 16 bits, because the graphics cards of that time may not handle more with a 16-bit screen.

Since v1.5.6, if the 3D device then refuses the deeper Z-buffer because it isn't in video memory, as in a Windows 11 VM without a graphics card, the game goes back to its own 16 bits instead of drawing the race in software.

## Automatic resolution (v1.3.0)

The game now reads the resolution of your display every time it starts, and sets up the 3D view and the HUD for it. Change your display or its resolution and the next race just fits, without running the patcher again.

Nothing is written for this: it all happens in memory while the game runs, so no files change and no administrator rights are needed. The `overlay*.ini` files stay as the game ships them.

If Direct3D won't take your display's size, as on Windows 11 above 2048 pixels, the race uses the largest resolution of the same shape that it does take, see [Displays above 2048 pixels](#displays-above-2048-pixels-v156).

If you want something other than your display's resolution, or the game can't use it, type a fixed resolution when the patcher asks. Run the patcher again and press Enter to go back to automatic.

With more than one display, the game uses your main one. Windows display scaling above 100% needs no settings: the race uses the display's real resolution.

## Files

### `A2Racer4Fixes` (Windows and Linux, 64-bit and 32-bit)

The automatic patcher. Download the version for your system:

| System | Download |
|---|---|
| Windows 10 or 11, 64-bit | `A2Racer4Fixes.exe` |
| Windows 95, 98, Me, 2000, XP, Vista, 7, 8, 8.1 or 10, 32-bit | `A2Racer4Fixes_32bit.exe` |
| Windows XP, Vista, 7, 8 or 8.1, 64-bit | `A2Racer4Fixes_32bit.exe` |
| Linux, 64-bit | `A2Racer4Fixes_linux_x86_64` |
| Linux, 32-bit | `A2Racer4Fixes_linux_32bit` |

The 64-bit versions do not start on a 32-bit system. All four write exactly the same files.

On Linux, use a Linux version, also when the game runs in Wine. Open a terminal, make the file executable and start it (the 64-bit file works the same way):

```bash
chmod +x A2Racer4Fixes_linux_32bit
```

```bash
./A2Racer4Fixes_linux_32bit
```

Run it from anywhere and enter:

1. the game folder, the folder that contains `spel.dat`. Press Enter if the patcher is already in that folder;
2. nothing for the resolution: press Enter and the game follows your display. To fix it instead, type one such as `2560x1440`;
3. nothing for antialiasing: press Enter for none. For supersampling, type `2`.

It writes the patched `spel.dat`, `menu.exe` and `A2Racer4.exe` into that folder, and puts back the game's own overlay `.ini` files if an older version of this patch changed them. Every file it replaces is moved to a `4x3_backup` folder in the game folder; earlier backups are never overwritten. It refuses to patch an unknown `spel.dat` version.

On Windows the patcher needs administrator rights, because the game is normally installed in `C:\Program Files (x86)`, or `C:\Program Files` on 32-bit Windows. Windows asks for them when you start it; click Yes (Allow on Vista). Windows 2000 and XP do not ask: use an administrator account, or right-click the patcher and choose Run as. Without administrator rights it stops and changes nothing. Windows 95, 98 and Me have no such rights.

The patcher always shows the result. That includes any file it could not write and what that means for your game files. On Windows the window stays open until you press Enter.

Game folders differ per installation, for example:

```text
Windows:             C:\Program Files (x86)\Davilex\A2 Racer 4
Windows 32-bit:      C:\Program Files\Davilex\A2 Racer 4
Lutris:              ~/Games/a2-racer-4/drive_c/Program Files (x86)/Davilex/A2 Racer 4
Default Wine prefix: ~/.wine/drive_c/Program Files (x86)/Davilex/A2 Racer 4
32-bit Wine prefix:  ~/.wine/drive_c/Program Files/Davilex/A2 Racer 4
```

You can type or paste the path, with or without quotes. On Linux, `~` and escaped spaces work too, and most terminals let you drag the folder in.

The "Schaduw" extra car update and its `overlay7.ini` work in either order.

`A2Racer4Fixes.exe` needs Windows 10 or newer, so on older 64-bit Windows use the 32-bit version. On Windows XP that one needs Service Pack 3. Service Pack 2 is untested, and Microsoft documents that programs with a manifest like this one can make an unpatched SP2 restart, so update to SP3 first, or install hotfixes KB921337 and KB943232. It doesn't support game folders with characters outside your system's code page: it gives an error and changes nothing.

The game can only use a resolution your graphics driver offers: at 32-bit color from Windows Vista on, at 16-bit color on Windows XP and older. If it stops with "could not set display mode", type a fixed resolution in the patcher that is listed in your display settings.

The 32-bit Windows version needs a 486 or newer. The 32-bit Linux version needs a processor with MMX but not SSE2, so it also runs on a Pentium III or Athlon XP, and Linux 3.2 or newer.

## What the `spel.dat` patch changes

The original game is built around 4:3 display modes. Forcing another shape makes the image stretched or zoomed. The patch does the following, all calculated from your resolution when the game starts. The details and the code behind them are in [`README_technical_spel.dat.md`](README_technical_spel.dat.md).

1. **Display mode:** the game's mode table is set to the resolution of your display, or to a smaller one of the same shape if Direct3D refuses that, see [Displays above 2048 pixels](#displays-above-2048-pixels-v156). The 8-bit modes, used with the 3D card off, keep 640x480.
2. **3D view:** the vertical view stays as it is at 4:3, and the horizontal view is set to `0.75 x width / height`. Pixels stay square at every shape. A wider screen shows more on the sides, and a narrower one such as 5:4 shows slightly less.
3. **HUD proportions:** the game squashes its HUD vertically on anything but 4:3. The patch makes it use the 4:3 shape there too, so the HUD keeps its original proportions and its size relative to the height of the screen.
4. **Texture memory crash fix:** not related to the screen shape, see [Crash fix for modern graphics cards](#crash-fix-for-modern-graphics-cards-v104).
5. **Transparency fix:** see [Black edges around objects](#black-edges-around-objects-v120).
6. **CD check removal:** see [No CD needed](#no-cd-needed-v120).
7. **Deeper Z-buffer:** see [No more flickering](#no-more-flickering-v130).
8. **Car physics:** see [Car physics](#car-physics-v140).
9. **32-bit display mode:** see [32-bit display mode](#32-bit-display-mode-v150).
10. **Cars that get hung up:** see [Cars that get hung up](#cars-that-get-hung-up-v150).
11. **Contacts in the physics engine:** see [Cars that lift up or float](#cars-that-lift-up-or-float-v151) and [Putting a car back on the road](#putting-a-car-back-on-the-road-v151).
12. **Frame rate:** see [Frame rate](#frame-rate-v152).
13. **Long uptime:** see [Long uptime](#long-uptime-v153).
14. **A refused Direct3D device:** see ["Unhandled exception!" at the start of a race](#unhandled-exception-at-the-start-of-a-race-v155).
15. **Displays above 2048 pixels:** see [Displays above 2048 pixels](#displays-above-2048-pixels-v156).
16. **The 8-bit palette:** see [The 3D card off](#the-3d-card-off-v156).
17. **The T key:** see [The T key](#the-t-key-v158).
18. **The truck's log:** see [The truck](#the-truck-v159).
19. **Cars on a fixed route:** see [Cars on a fixed route](#cars-on-a-fixed-route-v1510).
20. **Traffic that falls over:** see [Traffic that falls over](#traffic-that-falls-over-v1511).
21. **The communicator:** see [The communicator](#the-communicator-v161).

## How the HUD moves

The overlay files describe the HUD on a 640x480 canvas. While the game reads them, it moves elements attached to a screen edge, by the same amount everywhere:

```text
shift = (0.75 x width / height - 1) x 320 / 0.99, rounded
```

| Shape | Example | Shift |
|---|---|---|
| 5:4 | 1280x1024 | -20 |
| 4:3 | 1600x1200 | 0 |
| 16:10 | 1680x1050 | +65 |
| 16:9 | 2560x1440 | +108 |
| 21:9 | 3440x1440 | +256 |
| 32:9 | 5120x1440 | +539 |

- **To the right:** the speedometer and everything on it, and the race time, lap and position text.
- **To the left:** the communicator and everything on it, the character portraits and the player portraits.
- **Unchanged:** everything else, including all `Scale` values and all vertical positions. Elements in the middle stay in the middle.

This needs the game's own files, because a changed file would move twice. The patcher puts them back from `4x3_backup`. If it can't find an original for a file that older versions of this fix tuned by hand, it asks you to restore that file from the game CD.

## Installation

1. Run the patcher (on Windows, click Yes when it asks for administrator rights), then enter the game folder and press Enter at its questions. It writes the patched `spel.dat`, `menu.exe` and `A2Racer4.exe`, and moves the originals to the `4x3_backup` folder in the game folder.

2. Start the racing part of the game normally.

To install by hand instead: back up `spel.dat`, `menu.exe` and `A2Racer4.exe`, and follow the steps in [`README_technical_spel.dat.md`](README_technical_spel.dat.md#manual-patching-on-windows).

## Thanks

Thanks to everyone who reports a bug. These reports led to a fix:

| Who | What they reported | What was fixed |
|---|---|---|
| [GamerXYZ2](https://github.com/GamerXYZ2) | [Issue 5](https://github.com/NostalgiaRealm/A2-Racer-4-Fixes/issues/5): traffic and police whose physics looked wrong at a high frame rate: the police cars at the highway ramps failed their jump, and normal traffic fell over. | v1.5.10: [cars on a fixed route](#cars-on-a-fixed-route-v1510) stay on their line and make it up their ramp. v1.5.11: [normal traffic](#traffic-that-falls-over-v1511) trips far less over the road. Both turned out to be in the original game at any frame rate. |

Found a bug? [Open an issue](https://github.com/NostalgiaRealm/A2-Racer-4-Fixes/issues) with the stage and roughly where it happens.

## Notes

- The 3D view and HUD layout are calculated from the game's own code. Since v1.1.0 they no longer use hand-tuned values.
- v1.1.0 was checked in-game by the author. The files it writes were compared under Wine at shapes from 5:4 to 32:9.
- v1.3.0 was checked in-game by the author on a Radeon 760M under Windows 10: following the display through several resolutions, the race and menu at 150% display scaling, and no more flickering. Under Wine with software rendering, one patched game folder also ran at 4:3, 5:4, 16:9 and 16:10 by changing only the desktop size. At 16:10 the HUD was within a few pixels of v1.2.0.
- The 32-bit Windows version is a small C program since v1.1.0, tested under Wine in Windows 98, XP, 7 and 10 mode. v1.1.1 ran fine on real Windows 7 32-bit with a Mobility Radeon HD 5750. Earlier versions of the same code ran on Windows 98 SE in a VM.
- The 32-bit Linux version was tested in earlier releases on a 32-bit Linux 3.18 kernel in QEMU, on emulated processors without SSE2.
- The v1.2.0 transparency fix was checked in-game by the author on a Radeon 760M under Windows 10. The fix and the CD removal also ran through a race start under Wine with software rendering. Both patchers wrote identical files.
- The v1.4.0 car physics were checked in-game by the author, and measured under Wine with software rendering, from 15 to about 440 frames per second and with a faked 30-day uptime. The numbers are in [`README_technical_spel.dat.md`](README_technical_spel.dat.md#measurements).
- The v1.4.1 countdown was checked in-game by the author, and under Wine with software rendering at 4:3 and 16:9.
- The v1.5.0 display mode was checked in-game by the author on a Radeon 760M under Windows 10: 165 FPS at the display's normal resolution, up from 51/52. The display mode and the 240 FPS limit also ran under Wine with software rendering.
- The v1.5.0 check for cars that get hung up was checked in-game by the author, and tested under Wine with software rendering, at 165 and 51 frames per second, with a bot and with test placements on a jump ramp. The numbers are in [`README_technical_spel.dat.md`](README_technical_spel.dat.md#patch-part-11-cars-that-get-hung-up).
- The v1.5.1 physics engine fix was tested under Wine with software rendering, with a bot on all nine stages and with test placements, and with the stuck car of a test read from the running game. It went out before any check on real hardware. The author then tested the v1.5.2 test build, which includes it, in-game. The numbers are in [`README_technical_spel.dat.md`](README_technical_spel.dat.md#patch-part-12-contacts-that-outlive-their-triangle).
- The v1.5.2 frame rate fixes were checked in-game by the author before the release. Under Wine with software rendering they were measured again for v1.5.3, at exact limits of 15, 30, 60, 120, 165 and 240 frames per second, with a bot and with test placements, and ran on all nine stages for 150 seconds each at the limit of 240. The numbers are in [`README_technical_spel.dat.md`](README_technical_spel.dat.md#patch-part-13-what-still-counted-frames).
- The v1.5.6 fixes were found and tested on Windows 11 Pro build 26300 with a Radeon RX 6700 XT and a 2560x1440 display, with a build from before the Z-buffer retry: the race ran at 1920x1080, and with the 3D card off at 640x480 with 8-bit color. The author started the game through the launcher there and found that the race looks right. In a Windows 11 VM at 2560x1440, v1.5.5 stopped with "pointer is not a dd object". The final v1.5.6, written there by the 64-bit patcher, chose 1920x1080, went back to a 16-bit Z-buffer as that VM needs, and ran the race with its 3D view and HUD in place. With the 3D card off, the earlier build got past the "could set entries" that stopped the original game there. Under Wine 11.20 the race ran at a 1024x768 and a 2560x1440 desktop. A test copy that refuses sizes above 2048, the way Windows 11 does, ran it at 1920x1080, and one whose 3D device refuses the deeper Z-buffer ran it with 16 bits. All four patchers write the same files; the 32-bit one also did on Windows 98 SE in a VM, before the Z-buffer retry. Not tested: Windows 10 on a display above 2048 pixels.
- The v1.5.7 unlock was checked in a Windows 11 VM at 2560x1440, where the game then set that mode and asked for its 3D device at that size; the VM's display adapter had too little video memory for the hardware device there, so the race ran in software, while at a fixed 2560x1080 the hardware device drew the race. The assembled code was also run under Wine against the Windows 10 `d3dim.dll` and `d3dim700.dll`, where it changes 2 places in each. Under Wine the modules don't exist and the race starts as before. The hardware device at 2560x1440 on a real graphics card is still to be checked by the author.
- The v1.6.1 communicator fixes were tested under Wine 11.23 with software rendering at 1024x768, on the second stage with the police car, with a tool that puts a message in the communicator's queue and reads its state from the game's memory. The messages of a real race were not used: a bot got one message in three races of five minutes. Not tested on Windows. The fixes don't depend on the frame rate, and high frame rates were not run.
- The v1.6.0 supersampling was tested under Wine 11.23 with software rendering at 1024x768, on the start of the first stage: the layout is the same with the HUD included, the edges are smooth, and the mean difference between neighbouring pixels on the distant road went from 4.03 to 3.37. The author ran it on a Windows 10 laptop, where it works; no measurements were taken there. Not tested: other Windows versions and graphics cards, the speed, the race with "3D kaart" off, dgVoodoo and DxWrapper, and the finish screens. Both kinds of patcher write the same files, with and without it.
- The v1.5.11 fixes were tested under Wine 11.20 with software rendering, with a tool that reads the cars from the game's memory. Traffic: 24 races of two minutes on Bodensee with the player standing still, at 240 and 30 frames per second: 21 jolts in 10263 car-seconds, against 65 in 8228 in v1.5.10, and 7 of 327 cars fell over against 9 of 242. Cars on a fixed route: the second stage and the highway at 60 frames per second, 2 and 4 runs. Not tested on Windows, not on the other stages, and not with a player driving through the traffic.
- The v1.5.10 fix for cars on a fixed route was tested under Wine 11.20 with software rendering, on the highway stage, with a tool that reads the cars from the game's memory. In v1.5.9 neither police car got up its ramp in 3 runs, at 30, 60 and 240 frames per second, nor with the original physics. In v1.5.10 both did in 7 of 7 runs at those rates. Only that stage was run, and real Windows is still to be checked by the author. All four patchers write the same files, and an upgrade from v1.5.9 works. The numbers are in [`README_technical_spel.dat.md`](README_technical_spel.dat.md#patch-part-21-cars-on-a-fixed-path).
- The v1.5.9 truck fix was tested under Wine 11.20 with software rendering, on a copy of the game with the car update: a race with the truck on the Country etappe, gas held, and a tool that reads the game's memory. v1.5.8 wrote into the police radio's memory within 70 seconds; v1.5.9 wrote nothing there in 190 seconds of the same race. The crash itself was not reproduced on Windows or under Wine; it was found and checked in the web port, which runs the same game code. All four patchers write the same files, and an upgrade from v1.5.8 works.
- The v1.5.8 T key fix was tested under Wine 11.20 with software rendering, with a tool that presses T and one that reads the game's memory: as Barbarally the game went from 0 to 3 remarks and played each for the length of its sound, with and without opponents, and Tommy played his. v1.5.7 served as "before", since the original `spel.dat` doesn't reach a race under Wine. Nobody listened to those runs, and a real chase stage and real Windows are still to be checked by the author. All four patchers write the same files. The numbers are in [`README_technical_spel.dat.md`](README_technical_spel.dat.md#patch-part-19-the-t-key).
- v1.5.5 was tested by the author by starting a race on Windows 10 and on Wine 11.20 on Linux. Its message for a refused Direct3D device was tested under Wine, with the device refused on purpose in a test copy of `spel.dat`. Why the RX 7900 XTX that reported this refused the device wasn't measured on that PC. v1.5.6 fixes the likely cause, a display above 2048 pixels.
- The v1.5.4 launcher change was tested under Wine 11.20 with a test tool that starts a race, quits it and quits the menu, and with the same tool in a Windows 11 VM, where the race ran too. The author tested the build in-game before the release. The numbers are in [`README_technical_spel.dat.md`](README_technical_spel.dat.md#patch-part-15-the-launchers-wait).
- The v1.5.3 uptime fixes were tested under Wine, with the count moved forward to 30 days and across 24.9 and 49.7 days in a test build, for the menu and for a race. The author tested the build in-game before the release. The numbers are in [`README_technical_spel.dat.md`](README_technical_spel.dat.md#patch-part-14-a-long-windows-uptime).
- Back up your original files before installing.
- This project includes no game files: the patchers only carry the added code and the bytes they check and replace.
- Testing before v1.1.1 was done on Fedora Linux 44, running the game through Wine using DXVK and DgVoodoo in tandem.
- The v1.0.4 crash fix was tested on Fedora Linux 44 with plain Wine 11.19, D7VK v2.4, and dgVoodoo 2.80 with `VRAM = 256` (which crashes without the fix). v1.1.1 also ran fine on real Windows 10 64-bit with a Radeon 760M.
