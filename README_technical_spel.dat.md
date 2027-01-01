# Technical notes: the A2 Racer 4 `spel.dat` patch

This document explains how `spel.dat` is modified so **A2 Racer 4** renders correctly at any resolution. Since v1.3.0 the resolution is not in the patched file: added code reads it from the display every time the game starts, and fills in everything that depends on it in memory. No file changes when the display changes. Everything depends only on the width `W` and height `H`. The examples use 2560×1440.

## Important background

A2 Racer 4 uses `spel.dat` as the executable module for the actual DirectDraw/Direct3D racing portion of the game. Even though the extension is `.dat`, it is a normal PE32 Windows executable.

The original game is designed around 4:3 display modes. If another display mode is forced, the game does not adapt by itself: the 3D view and the HUD both distort.

The patch:

1. sets the display-mode table to the resolution of the display;
2. keeps the vertical view of the Direct3D viewport at 4:3 and calculates the horizontal view from the screen shape;
3. makes the HUD use the 4:3 shape as well, and moves elements attached to a screen edge to that edge while the game reads the `overlay*.ini` files, which stay as they are.

## What “Hor+” means here

The vertical view stays as it is at 4:3, and the horizontal view follows the shape of the screen. A wider screen shows more on the sides. A screen narrower than 4:3, such as 5:4, shows slightly less.

## PE layout notes

For this `spel.dat`:

```text
Image base: 0x00400000
```

The sections relevant to this patch have matching file offsets and RVAs, so the virtual address is usually:

```text
VA = 0x00400000 + file_offset
```

Examples:

```text
file offset 0x0C0E57 -> VA 0x004C0E57
file offset 0x1B3798 -> VA 0x005B3798
```

## Summary of the patch

| Part | Change |
|---|---|
| 1 | Display-mode table set to `W`×`H` at startup, except the 8-bit modes |
| 2 | Viewport divides by a stored 4:3 reference width `(H × 4 + 1) / 3` instead of `W` |
| 3 | Horizontal clip range becomes `±0.75 × W / H`, calculated in the viewport setup |
| 4 | Texture memory crash fix, not related to the screen shape |
| 5 | HUD code uses the 4:3 reference width instead of `W`, in three places, and moves elements to the screen edges |
| 6 | Transparency fix: alpha test instead of relying on the color key, not related to the screen shape |
| 7 | CD check removal, in `spel.dat` and `menu.exe` |
| 8 | Deeper Z-buffer against flickering, not related to the screen shape |
| 9 | Car physics: exact time steps, forces and pushes that follow time instead of frames, working pedals, a 240 FPS limit |
| 10 | 32-bit display mode from Windows Vista on, not related to the screen shape |
| 11 | A car that hangs with an axle in the air, or tipped over, goes back on the road |
| 12 | Contacts in the physics engine end when they leave their triangle at any frame rate, and when an object is moved; the reset cleans up after itself |
| 13 | Police, the Supercop, the chase camera, car lighting, skid marks, smoke, mud and water, pickups, animated objects, debris, letters, the speed camera flash, the portrait outline and the turbo tank no longer depend on the frame rate from 25 FPS up |
| 14 | The menu no longer stops at startup, and the turbo and the smoke keep working, when Windows has been running for 24.9 to 49.7 days |
| 15 | `A2Racer4.exe` answers its messages while the menu or a race runs, so under Wine the menu no longer stays black for 6 seconds |
| 16 | When Direct3D refuses its 3D device, the race says why, instead of stopping with "Unhandled exception!" |
| 17 | Windows 10 and 11 refuse a Direct3D 1 to 7 render target above 2048 pixels; the patch removes that check from Direct3D in memory while the game runs, and otherwise uses the largest mode of the same shape that Direct3D accepts |
| 18 | With the 3D card off, an unchanged palette no longer stops the race on Windows 11 |
| 19 | The T key's remarks: every sample a racer has is found, also when their numbers have gaps, and also for the player on a stage without opponents |
| 20 | The section log of position and damage is kept to its seven racers, so the truck of the car update no longer writes into the police radio |
| 21 | Cars on a fixed path, such as the police cars at the highway ramps, stay on the line to their next point and reach a ramp nose up |

## Patch part 1: display-mode table

`WinMain` calls the game's init function at VA `0x004582AA`. That call now goes to `startup` in the added code first, see [All added and changed bytes](#all-added-and-changed-bytes).

`startup` first calls `SetProcessDPIAware`, looked up at runtime because it does not exist before Windows Vista. Without it, Windows display scaling above 100% scales what this process sees, and at 150% on Windows 10 the screen showed only the top left part of the game. It has the same effect as setting "Override high DPI scaling behavior" to "Application" in the file's compatibility settings, so that setting is no longer needed.

`startup` then takes the resolution from:

1. the two values at the end of the added code, if the patcher wrote a fixed resolution there;
2. otherwise `EnumDisplaySettingsA(NULL, ENUM_CURRENT_SETTINGS)` for the primary display, looked up at runtime because `spel.dat` doesn't import it;
3. if that fails, `GetSystemMetrics(SM_CXSCREEN / SM_CYSCREEN)`.

Since v1.5.6 it then asks Direct3D whether it accepts that size, and takes a smaller one if it doesn't, see [Patch part 17](#patch-part-17-displays-above-2048-pixels).

`menu.exe` changes the display mode while it runs, but puts it back before it exits, and the launcher only starts `spel.dat` after that.

It then writes `W` and `H` as 32-bit values to the current mode and to the 8 entries of the game's mode table at `0x5B37B0` from 640×480 up at 16 and 24 bits. That covers every `RESOLUTION` in `raser.ini` from 2 up except the 320×200 ones, 5 and 6:

```text
0x005B3798  0x005B3864  0x005B3878  0x005B388C  0x005B38A0  0x005B38B4
0x005B3904  0x005B3918  0x005B392C
```

Each holds the width, followed by the height. All of this is in memory, in `.data`.

The three 8-bit entries from 640×480 up, `0x005B37EC`, `0x005B3800` and `0x005B3814`, were filled the same way up to v1.5.5. Since v1.5.6 they keep the game's own sizes, see [Patch part 18](#patch-part-18-the-8-bit-palette). Their addresses stay at the end of the list in the added code, so nothing in it moved.

## Patch part 2: 4:3 aspect denominator

The relevant Direct3D viewport setup code originally does this:

```asm
fild  dword ptr ds:0x005B379C   ; load display height
fidiv dword ptr ds:0x005B3798   ; divide by display width
```

After the display table is changed to 2560×1440, that calculation becomes:

```text
1440 / 2560 = 0.5625
```

That is a true 16:9 ratio, but it is not what this old 4:3 projection path wants. In this game, allowing the projection path to use `0.5625` causes the 3D view to behave incorrectly.

For the correct Hor+ result, the calculation is redirected to use a 4:3 reference width:

```text
1440 / 1920 = 0.75
```

So `startup` stores `(H × 4 + 1) / 3`, `1920` here, in free memory after the game's data, VA `0x00751F38`, and the `fidiv` operand is changed to point to that value.

Up to v1.4.0 this value sat at `0x005973D0`, which is zero in the file and looked unused. It is a field of the game's racer table, which the game clears when the race loads, about a second after `startup` runs. Everything placed during loading was fine. The start digits are scaled every frame (`FUN_00496110`, through `FUN_0047CD90` from part 5), so from v1.1.0, when that function started using this value, they divided by 0 and the 3, 2, 1 and START were gone.

### Code redirection

Original instruction at file offset `0x0C0E57`, VA `0x004C0E57`:

```asm
fidiv dword ptr ds:0x005B3798
```

Original bytes:

```text
DA 35 98 37 5B 00
```

Patched instruction:

```asm
fidiv dword ptr ds:0x00751F38
```

Patched bytes:

```text
DA 35 38 1F 75 00
```

This makes the game divide by the 4:3 reference width instead of the actual 16:9 output width.

## Patch part 3: horizontal clip range

The same viewport setup block writes the Direct3D clip rectangle, a `D3DVIEWPORT2`:

```asm
mov dword ptr [esi+0x14], 0xBF800000   ; dvClipX     = -1.0
mov dword ptr [esi+0x1C], 0x40000000   ; dvClipWidth =  2.0
```

With part 2 the vertical range is `±0.75`. Pixels are square when the two ranges have the shape of the screen, so:

```text
dvClipX     = -0.75 × W / H
dvClipWidth =  1.5  × W / H
```

At 4:3 this gives the original `-1.0` and `2.0`. At 16:9 it gives `-1.3333` and `2.6667`.

The first instruction becomes a call to `set_horizontal_view` in the added code, which calculates both values from the current mode at `0x005B3798` and `0x005B379C`. The second becomes `nop`s.

| File offset | VA | Original | Patched |
|---|---|---|---|
| `0x0C0E8A` | `0x004C0E8A` | `C7 46 14 00 00 80 BF` | `E8 84 48 0B 00 90 90` |
| `0x0C0E96` | `0x004C0E96` | `C7 46 1C 00 00 00 40` | `90 90 90 90 90 90 90` |

Only the opcodes are checked there. A `spel.dat` from v1.2.0 or older is rebuilt from the copy in `4x3_backup`.

## Patch part 4: texture memory crash fix

This part is not related to the resolution. It fixes a crash in the original game that happens on every PC with a modern graphics card, at any resolution.

### The problem

When the Direct3D device is created at race start, the game measures how much texture memory the card has. It creates 256×256 textures in local video memory (`DDSCAPS_TEXTURE | DDSCAPS_VIDEOMEMORY | DDSCAPS_LOCALVIDMEM`) until `CreateSurface` fails, then releases them again. The surface pointers are kept in a fixed array of 1024 entries on the stack, and nothing checks the count.

At 16-bit colour every texture is 128 KB, so any card or driver that lets more than ~128 MB of video memory be allocated overruns the array. The overrun overwrites the return address and the exception handler records on the stack, and keeps going until it hits the top of the stack:

```text
EXCEPTION_ACCESS_VIOLATION at 0x004BC11A, writing 0x00370000 (top of the main thread's stack)
```

The broken exception handler chain then turns this into a stack overflow. You see a black screen when the race should start.

This is why the game used to need dgVoodoo with `VRAM` set to 128 MB or less: with 256 MB it crashes at exactly the same address. Plain Wine reports the card's real VRAM, so it crashes too.

The probe function, at VA `0x004BC0F0`:

```asm
004bc0f0: b8 00 10 00 00        mov    eax, 0x1000           ; 4 KB local array = 1024 pointers
004bc0f5: e8 06 d3 09 00        call   0x559400              ; stack probe
004bc0fa: 53                    push   ebx
...
004bc108: 68 00 01 00 00        push   0x100                 ; 256
004bc10d: 68 00 01 00 00        push   0x100                 ; 256
004bc112: e8 59 ff ff ff        call   0x4bc070              ; IDirectDraw::CreateSurface wrapper
004bc11a: 89 06                 mov    dword ptr [esi], eax  ; store pointer, no bound check
004bc11c: 85 c0                 test   eax, eax
004bc11e: 74 13                 je     0x4bc133              ; only exit: CreateSurface failed
...                                                          ; add (bpp/8) << 16 bytes, next entry
004bc135: 89 9d a1 02 00 00     mov    dword ptr [ebp+0x2a1], ebx   ; store the measured amount
```

### The fix

The function has a single result: the measured byte count it stores at `this+0x2A1`. The game uses that value in two places:
- as the upper limit for its texture cache, as `min(custom_texture_memory, measured)`;
- it writes it to `game.ini` as `available_texture_memory`.

So the patch replaces the start of the function with "store 64 MB and return", and skips the probe entirely:

```asm
004bc0f0: c7 81 a1 02 00 00 00 00 00 04   mov dword ptr [ecx+0x2a1], 0x4000000   ; 64 MB
004bc0fa: c3                              ret
```

| File offset | VA | Original | Patched |
|---:|---:|---|---|
| `0x0BC0F0` | `0x004BC0F0` | `B8 00 10 00 00 E8 06 D3 09 00 53` | `C7 81 A1 02 00 00 00 00 00 04 C3` |

Both callers pass the object in `ecx` and ignore the return value. The texture cache is still sized by `custom_texture_memory` from `game.ini` (4,000,000 bytes as shipped; the menu's Texture detail setting writes 2, 8 or 16 MB), which is far below 64 MB. With `DEBUGON=1` the game's own `debug.txt` confirms it:

```text
Available texture memory: 4000000   (Real texture memory: 67108864)
```

Game versions 1.00 and 1.01 ship an identical `spel.dat`, so the same bytes apply to both. None of the resolution changes are near this offset.

## Patch part 5: HUD proportions

Three functions place the HUD and use the real screen shape:

```text
FUN_0047cd90, scale:     y = (H / W) × 0.99 / 240
FUN_0047fd20, position:  y = (1 - 0.99 / 240 × y) × (4/3) / (W / H)
FUN_00480500, position:  the same as FUN_0047fd20
x in both:               x = 0.99 / 320 × x - 1
```

On anything but 4:3 this squashes the HUD vertically. Using the 4:3 reference width from part 2 in place of `W` makes the vertical terms the same as at 4:3, so nothing needs a different `Scale`, including what the game places itself.

| File offset | VA | Original | Patched |
|---|---|---|---|
| `0x07CDD1` | `0x0047CDD1` | `DA 35 98 37 5B 00` | `DA 35 38 1F 75 00` |
| `0x07FE55` | `0x0047FE55` | `DB 05 98 37 5B 00` | `DB 05 38 1F 75 00` |
| `0x080534` | `0x00480534` | `DB 05 98 37 5B 00` | `DB 05 38 1F 75 00` |

Horizontally, HUD `x` reaches the screen edges where `0.99 / 320 × x - 1 = ±0.75 × W / H`. Compared with 4:3 the edges move by `(0.75 × W / H - 1) × 320 / 0.99`, which is the shift for elements attached to an edge. See [Overlay files](#overlay-files).

## Patch part 6: transparency fix

### The problem

Textures are 24-bit TGA files that mark transparent pixels with `(255, 0, 127)`. While loading, the game turns that color into its key, `DAT_00740D24/28/2C`, which nothing ever writes and so stays 0. Any other color that would become 0 is moved to red 1 (`FUN_004C7EE0`, `FUN_004C81B0`). So in a 16-bit texture, transparent means exactly `0x0000`, black.

The game then calls `SetColorKey` with key 0 and enables `D3DRENDERSTATE_COLORKEYENABLE` once at device creation. On a Radeon 760M under Windows 10 this shows black around objects and HUD elements, while a Mobility Radeon HD 5750 under Windows 7 does not. `FILTER=0` makes no difference, so it is not a filtering fringe. Under Wine, forcing `COLORKEYENABLE` to 0 gives the same kind of black.

### The fix

The code is in [`A2Racer4Fixes_source/spel_patch.asm`](A2Racer4Fixes_source/spel_patch.asm), see [All added and changed bytes](#all-added-and-changed-bytes).

1. **Format:** the game selects the alpha format with the most alpha bits, which it never uses. The selection now prefers the fewest, normally A1R5G5B5. At init the game asks for `16BPP_RGB`; if a 16-bit alpha format exists, the patch asks for `16BPP_ALPHA` instead, sets `ALPHATESTENABLE = 1`, `ALPHAFUNC = GREATER`, `ALPHAREF = 0` and turns `COLORKEYENABLE` off. Without such a format everything behaves as before.
2. **Texels:** both color converters end by setting the alpha mask on any result other than 0. Other surfaces have an alpha mask of 0, so they are unaffected.
3. **Vertex alpha:** `D3DTBLEND_MODULATE` takes alpha from a texture that has it and ignores vertex alpha, which would make shadows and clouds opaque. All 18 `ALPHABLENDENABLE` call sites go through a helper that also selects `D3DTBLEND_MODULATEALPHA` while blending is on and `D3DTBLEND_MODULATE` when it is off.
4. **Alpha 0 that must stay visible:** skidmarks and the radar use the inverted `INVSRCALPHA / SRCALPHA` blend, where fresh marks have alpha 0, and objects have blend modes such as `ONE / INVSRCCOLOR`. At those three "on" sites (the calls at `0x0044523C`, `0x0044275E` and `0x004B5E50`, table rows `0x04523A`, `0x04275C` and `0x0B5E4D`) the helper turns the alpha test off until blending is switched again.
5. **Viewport clear:** the alpha test is off during `IDirect3DViewport2::Clear`.

### Why the color key has to be off

Three test builds were run on the Radeon 760M, all with the format, texel and vertex alpha changes:

| Build | Alpha test | Color key | Clear guard | Result |
|---|---|---|---|---|
| A | on | on | yes | HUD clean, 3D broken: frozen frame with blocks of stale pixels and a solid black car body |
| B | on | off | yes | Correct: solid 3D, no black edges in 3D or the HUD |
| C | off | on | yes | Screen full of rapidly moving colored blocks |

Why this driver behaves this way is unknown. The Clear guard made no visible difference by itself in build A. It stays because no build without it has been tried on this GPU.

Known limit: with the color key off, the few texels with the key inside the part of `S_SFX` used for skidmarks are drawn dark, because the alpha test is off for skidmarks.

## Patch part 7: CD check removal

`spel.dat`: `FUN_004CD3B0` looks for the disc on all CD-ROM drives and stops with "A2 Racer CD-ROM niet gevonden" when it finds none. The stop now returns instead. Files are looked up in the game folder first (`FUN_004CD4A0`), so the disc is only used for a file missing from the folder, and a disc that is present still works.

| File | File offset | VA | Original | Patched |
|---|---|---|---|---|
| `spel.dat` | `0x0CD478` | `0x004CD478` | `68 70` | `EB B6` |
| `menu.exe` | `0x0A5154` | `0x004A5D54` | `E8 7F FE FF FF 84 C0 74 08` | `90 90 90 90 90 90 90 90 90` |

`menu.exe`: `FUN_004A5D4C` searches drives C to Z for `DATA\INTRO1.MPG` and shows its "CD not found" dialog when that fails. The patch skips the search and takes the "found" result. The intro itself plays from the game folder first (`FUN_004A50D0`).

The optional `[CDCHECK]` section the game can read from `game.ini` is not in the shipped file and is left alone. Without it the game does not check.

## Patch part 8: deeper Z-buffer

Where surfaces lie close together, the game flickers. `FUN_004C0610` creates the Z-buffer with the depth its caller passes, always 16 bits, and in a race the view runs from 0.5 / 0.375 ≈ 1.33 to 12500 (`FUN_0044C200` through `FUN_004B39D0`). Depth precision falls with distance as roughly `z² / (near × 2^bits)`, so at 16 bits two surfaces about 11 units apart at distance 1000 can already swap places from frame to frame. Forcing a 24-bit or 32-bit Z-buffer with dgVoodoo removes the flickering.

The call to `IDirectDraw::CreateSurface` at VA `0x004C067D`, `0x004C067B` after patching, now goes to `create_zbuffer` in the added code, which tries 24 bits, then 32, then the original 16. The game never reads the Z-buffer itself, so nothing else depends on its depth.

This only happens from Windows Vista on (`GetVersion` major version 6 or higher). Cards from the Windows 9x and XP period could accept a Z-buffer of another depth than a 16-bit screen when it is created and only fail when drawing, so those systems keep 16 bits and keep the flickering.

The game asks for its Z-buffer without saying where it should go, so DirectDraw can put a deeper one in system memory. A Windows 11 VM with Microsoft's renderer on a virtio GPU does that: its hardware device reports only 16-bit Z-buffers, a deeper one is created anyway, and the hardware device is then refused with `D3DERR_ZBUFF_NEEDS_VIDEOMEMORY`. Up to v1.5.5 the game then took the software device and drew the race in software, slowly. The original game, with 16 bits, got the hardware device there.

Since v1.5.6, `create_zbuffer_deeper` notes the depth it made, and `hal_refused`, where the game handles a refused hardware device, deals with exactly that error. When the Z-buffer is deeper than 16 bits, it logs the refusal, takes the Z-buffer off its surface (`DeleteAttachedSurface`) and releases it, and has the game's own `FUN_004C0610` make and attach a 16-bit one. Then it asks `FUN_004BBC50` for the hardware device again, and if that works it goes on at `0x004BBED4`, where the game goes on with a device. From then on that run asks for 16 bits only. If the hardware device is refused again, the game logs that and goes on as before, to the software device and, failing that, the box of part 16. The log shows:

```text
(C:\Work\DX3D\D3dev.cpp):253 Could not create HAL device: D3DERR_ZBUFF_NEEDS_VIDEOMEMORY,-2005531926
hardware device again, with a 16-bit z-buffer
Creating d3d_device with GUID:-2065285664
```

In that VM v1.5.6 then got the hardware device at 1920x1080 and the race ran with its 3D view, see [Patch part 17](#patch-part-17-displays-above-2048-pixels). Under Wine, with a test copy whose first hardware device request fails with that error while the Z-buffer is deeper, the retry got the device and the race ran. With every device request failing, the game logged both refusals and stopped with the box of part 16, without a crash.

Known limit: a driver that refuses the hardware device over the deeper Z-buffer with another error still gets no retry, and the game then stops with the device's error or draws in software.

## Patch part 9: car physics

Cars could pull their nose up, lose their drive or crawl on modern PCs. Four bugs in the game tie the physics to the frame rate and to how long the clock has run. The physics world itself is not the problem: Ipion steps at a fixed 66 Hz (`FUN_004A6A10` sets 0.015151516 seconds), and the wheels of the player's car and the racers (`IVP_Car_System_Real_Wheels`, vtable `0x00578568`) run inside those steps. The trouble is in how the game feeds it.

### The clock

`FUN_004A6700` keeps the game time at `0x007128B8` as a 32-bit float of seconds, taken directly from `QueryPerformanceCounter`, which counts from when Windows started. The time step is the new value minus the stored, rounded old one:

```asm
fild  qword ptr [esp+0xc]       ; counter
fdiv  float ptr [esi+4]         ; / frequency
fld   st0
fsub  float ptr [esi+8]         ; - previous time, rounded to a float
fstp  float ptr [esi+0xc]       ; time step
fstp  float ptr [esi+8]         ; time, rounded to a float
```

A float has 24 bits, so its resolution falls as uptime grows: 3.9 ms after 9 hours, 62.5 ms after 6 days, 250 ms after 24 days. Every frame's time step is then wrong by up to half of that, can be negative, and the average of the last four frames doesn't hide it. Windows 8 and newer don't reset the uptime on a normal shutdown with Fast Startup on, so long uptimes are common. `FUN_004A6800`, which the game calls in 208 places, also returns 0.1 seconds for a step of 0 or above 0.1, and passes negative steps on.

Measured at a fixed 60 FPS, with only the uptime faked (true step 0.01667):

| Uptime | Time steps seen by the game | Negative | Average |
|---|---|---|---|
| near 0 | 0.01666 to 0.01672 | 0% | 0.01667 |
| 3 days | 0.0114 to 0.0234 | 0% | 0.01693 |
| 12 days | 0.0053 to 0.0325 | 0% | 0.01790 |
| 30 days | -0.0726 to 0.1109 | 46% | 0.0087 |

`FUN_004AA0C0` advances the world by a moving average of these steps, so the world slows down with them. World time after 46 seconds of real time at a faked 30 days:

| Frame rate | Old clock | New clock |
|---|---|---|
| 60 FPS | 24.7 s | 45.1 s |
| about 370 FPS | 17.2 s, and it stood still from 11 to 26 s | 45.2 s |

While the world stands still no car can move, and pressing Enter only moves the car to another spot in a world that still stands still. In the first 50 seconds at 60 FPS the player's car covered 921 units with the old clock and 10640 with the new one.

`timer_counter` and `timer_ticks` replace the four clock calls in `FUN_004A6700` and `FUN_004A6840`, and count from the game's start. `timer_step` replaces the lines above in both functions, and takes the step from the counter itself instead of from the float:

```asm
fld   st0                       ; counter, from the game's start
fsub  qword ptr [LAST_COUNT]    ; - counter at the last update
fdiv  float ptr [esi+4]         ; / frequency
fstp  float ptr [esi+0xc]       ; time step
fst   qword ptr [LAST_COUNT]
fdiv  float ptr [esi+4]         ; / frequency
fstp  float ptr [esi+8]         ; time, for what reads it
```

So neither the uptime of Windows nor how long the game has run changes the step. `world_step` replaces `FUN_004A45D0`, which added up world time in a float as well, and uses a double.

### The driving force

`FUN_004A5CE0` is the force controller, which drives traffic and the turbo. It runs on every physics step and applies the force at `+0x80` as an impulse, without a time step. It then checks the length of that force, but `FUN_004F9680` also normalizes the vector in place:

```c
FUN_004a5ce0(...):
    local = rotate(this->force);            // force for this step
    length = FUN_004f9680(&this->force);    // returns the length, and normalizes
    if (length >= 1e-10 && core is simulated)
        FUN_004f41b0(core, anchor, &local); // apply it
```

So a force that `FUN_004A5C70` sets once per frame works at full strength on the first physics step after that frame, and after that as a vector of length 1, which is nothing next to the mass of a car. Measured, the set value was 480 and the stored value read 1.000. The force per second therefore grows with the frame rate up to 66 FPS. Above that, frames overwrite each other's force before a physics step takes it, so a force that is scaled by time, like the turbo in `FUN_00428C70` (`dt × mass × (|v| × 0.025 + 0.5) × 25`), gets weaker.

`force_add` makes `FUN_004A5C70` add to what is waiting instead of replacing it, and `force_take` replaces the call to `FUN_004F9680`, which is still used for the length, and clears the force. A physics step now applies everything since the last one, once, at any frame rate.

### Pushes per frame

`FUN_00428950` (traffic) and `FUN_00415E40` (vehicles on a fixed path) run every frame and work out everything from the mass, without a time step: a thrust through the controller of `0.8 × mass` for traffic, and `0.013 × gas × mass` for a fixed path, so up to `1.3 × mass`, a push of `-mass × sideways speed`, and a downforce of `mass × |speed| × 0.12`. Trailers push the same way through `FUN_004A97F0`, in code that can't be reached (part 13).

The thrust acts below the centre of mass (Ipion's y axis points down, and these vehicles attach their force at y = +0.55 up to +1.60), so every firing pitches the nose up. As a rough model, with the tail as a pivot, the nose stays down as long as `acceleration × height < 9.81 × distance to the axle`. For a car that is at about 35 units/s², so about 45 FPS, and for a truck it is at about 23 units/s², so about 30 FPS. Above that the nose comes up until the game's own check `up.y >= 0.9` cuts the force. Above 66 FPS the thrust stops growing while the downforce doesn't, which brings the nose down again. That gives a peak at 60 to 75 FPS, where every PC with a 60 Hz display sits, as the table below shows. The vehicle also lifts on flat road with nothing near it, and it's then a ramp for what comes after it.

`traffic_mass` replaces the division that gives the mass in both functions, and multiplies the mass by `frame_share`:

```text
frame_share = min(1, time step × 25)
```

Every force and push in those functions comes from that mass, so this scales all of them. `trailer_push` does the same for trailers, which can't be reached. A frame at 25 FPS or slower gets one whole push, as it always did. The rate 25 comes from the game itself: it's the factor in its turbo formula, the one force it did scale by time. It also keeps the thrust of the traffic in `FUN_00428950`, trucks included, below the point above. A fixed path at full gas, in `FUN_00415E40`, still goes over it. A rate of 30 gave twice the nose-up (0.19 mean, 0.28 highest at 60 FPS).

### The pedals

The player's gas and brake go through whole numbers:

```c
gas   = (int)(gas + dt * 300);    // FUN_0046F2A0
brake = (int)(brake + dt * 320);  // FUN_0046F2E0
```

Above 300 FPS the step is below 1 and rounds away. The car then stays where it is with the pedal down, unless a slow frame happens to give a bigger step. At about 410 FPS the bot's car stopped dead and needed 8 resets in 110 seconds. `pedal_gas` and `pedal_brake` keep what is rounded off for the next frame.

### The frame limit

`frame_limit` replaces the timer call at the start of every frame (`0x0044CB9E`) and waits until 1/240 of a second has passed. Since part 13 it also sets the 25 Hz tick there. The game doesn't import `Sleep`, so it waits actively, as the unlimited game did anyway. A display at a lower refresh rate keeps the frame rate lower through vertical sync.

Nothing that was checked needs it any more. A sweep of the code for time steps that go through `__ftol` found one whole number step that breaks in this range: the fade of a trailer in `FUN_00430EA0` is `(int)(alpha + dt × 128)` and would stop above 128 FPS, so `trailer_fade` keeps what is rounded off, like the pedals. Part 13 found that this code can't be reached. The other steps are frame counts of the form `(int)(seconds / dt)`, which are fine at any rate, and whole milliseconds per frame in `FUN_00469C60`, which round to nothing at 1000 FPS. The limit keeps the game far from that, and inside the range the physics were measured in. [Part 13](#patch-part-13-what-still-counted-frames) found more that this sweep missed. `FUN_0043C890`, the fuel station camera, writes `(int)(2 / dt)` steps into an array for 100, but nothing calls it. Ipion interpolates positions to the current time, so frames between physics steps do show movement.

### Measurements

All of this ran under Wine 11.20 with software rendering at 640x480, with the frame limit changed for each run, and a clean clock in the "before" columns.

How far traffic's nose rises in the first 3 seconds after a start, as the y of its forward vector (0.7 is 45 degrees), mean and highest of 3 to 7 starts:

| FPS | Before | After |
|---|---|---|
| 15 | 0.06 / 0.07 | 0.06 / 0.07 |
| 30 | 0.19 / 0.30 | 0.11 / 0.19 |
| 45 | 0.40 / 0.60 | |
| 60 | 0.51 / 0.74 | 0.08 / 0.18 |
| 66 | 0.69 / 0.72 | |
| 75 | 0.59 / 0.67 | |
| 90 | 0.49 / 0.58 | |
| 120 | 0.28 / 0.36 | 0.07 / 0.08 |
| 240 | 0.13 / 0.19 | 0.08 / 0.18 |
| about 440 | | 0.08 / 0.17 |

Traffic's acceleration from standstill was 2.9 units/s² at 15 FPS, 14.5 at 30 and 25 to 37 at 60 before. After, it's 9 to 11 at every frame rate from 30 to about 440. Below 25 FPS nothing changes.

A bot driving the player's car along the path of a racer for 110 seconds, with bursts of turbo. It takes the same route each time but crashes differ, so a single run says little: the low racer figure at 120 FPS is one racer crashing, and the second run shows that. Distance in units, then top speed:

| FPS | Player before | Player after | Racers before (mean distance) | Racers after |
|---|---|---|---|---|
| 30 | 22939, 44.2 | 25765, 42.8 | 22187 | 24217 |
| 60 | 24038, 40.8 | 26256, 44.5 and 26085, 47.3 | 22987 | 25350 and 24998 |
| 120 | 21364, 33.7 | 25152, 42.2 and 25698, 44.9 | 21084 | 20242 and 24206 |
| 240 | 17533, 28.1 | 25568, 46.3 | 17728 | 24049 |
| no limit | 15428, 27.9 (409 FPS) | 25437, 43.9 (375 FPS) | 19563 | 24036 |

### What this doesn't establish

- The numbers are from Wine with software rendering, and a held key or a bot. The author checked the result in-game before the release, without these measurements.
- What lifted cars after these fixes is in [Patch part 12](#patch-part-12-contacts-that-outlive-their-triangle). At the time of this part it had not been reproduced by itself. The player's wheels run inside the physics steps, so they don't depend on the frame rate, and a clean clock showed no lifting by itself at any frame rate. What was seen: the frozen and slowed world at a long uptime, and the 8 stops at high frame rates. Nose-up traffic as a ramp under the player's car is inferred, from what it would take for the wheels to lose the road.
- The reset can drop a car on top of another car: Enter at the start of a race put the player's car on the roof of a racer, nose up at 0.24 and wheels spinning, where it rode for 35 seconds. That isn't changed, and it looks a lot like a lifted car. `FUN_0040E5A0` puts the car 20 units above a free spot of the road, but not all vehicles count for that check.
- `FUN_004FC2D0` (the body's counter torque) only runs when braking, so its last value stays until the next brake. It's small: 1600 at full brake, which tilts the car about 1 degree, so it's left as it is.
- Trailers weren't run, and [part 13](#patch-part-13-what-still-counted-frames) found that nothing can reach that code. Some objects on the road still throw a car that hits them at speed, like the one near (-15020, 7570), at any frame rate.

## Patch part 10: 32-bit display mode

`FUN_004C55C0` asks for a display mode with the depth at `0x005B37A0`, always 16 for the race. Windows 8 and newer have no real 16-bit modes and emulate them, converting every frame on its way to the screen. On a Radeon 760M under Windows 10 with vsync off, the game held 51/52 FPS at its normal resolution and reached the limit, then 120 FPS, at 640x480, so the cost grows with the resolution. With the 32-bit mode the same laptop runs at 165 FPS at its normal resolution, so the 16-bit mode was that cost. What exactly takes the time inside Windows was not measured. 165 is the refresh rate of its display, even with vsync set to always off in AMD's settings, so here the game's `Flip` with `DDFLIP_WAIT` does hold it to the display.

`display_depth` replaces reading that depth for the call at `0x004C58AB`: from Windows Vista on (`GetVersion` major version 6 or higher) it asks for 32 bits. The value at `0x005B37A0` stays 16, because the game uses it to choose how to convert textures, and textures stay 16-bit. Windows XP and older keep the 16-bit mode, for the same reason as in part 8.

A DirectDraw trace of a race under Wine shows no `Lock` or `Blt` on any surface after the loading screen, so nothing else depends on the screen's format while racing. The 2D effects that do assume 16-bit pixels on the screen's format, `FUN_0043AE50`, `FUN_0043AF60`, `FUN_00440DF0` and `FUN_00440FB0`, are never called.

The one place that matters is the loading screen. `FUN_004409D0` loads its picture through `FUN_004C00B0` in the screen's own pixel format, and that function only writes 16 bits per pixel, which at 32 bits gave a half-width picture in the wrong colors. `image_pixel` replaces the conversion and store of each pixel there, and writes a whole pixel when the format has 32 bits.

The race, loading screen, countdown, pause and quit screens looked right under Wine at 32 bits, over seven minutes of driving, and races later ran through to the finish screen. Wine says nothing about the gain on Windows: with software rendering at 1280x720 the 32-bit mode ran at 245 FPS against 288 at 16 bits, because that renderer writes twice the bytes.

## Patch part 11: cars that get hung up

[Patch part 12](#patch-part-12-contacts-that-outlive-their-triangle) found what mostly held these cars up: contacts that had left their triangle. This part explains it with the center of mass, which was too simple, and it didn't free a car held that way. The check is still needed for cars that really get caught.

After parts 8 to 10 a test at 165 FPS on real hardware still showed the player's car with its front wheels lifted, and a racer that floated in the air and did not come back to the road. A run under Wine at 165 FPS caught the same thing. The racer drove up the side of one of the wooden jump ramps at 16 units per second, its y went from 2 to 25 in 1.6 seconds, and it then stayed at the same spot for the last 118 seconds of the run, with its wheels spinning freely at about 62 radians per second.

### Why a car stays up there

`FUN_00429710` builds these cars, and `FUN_004A14F0` moves the center of mass to the height stored in the object at `+0x78`. In Ipion's coordinates, where y points down, the wheels end up 0.6 to 1.3 units above the center of mass. Measured against the road, the center of mass is below the road surface. That keeps a car from rolling over in corners, but it has side effects:

- A body that rests on a point has its center of mass under that point. It swings like a pendulum and doesn't tip off. At one spot the car swung between about 12 and 80 degrees nose up without falling. Part 12 shows that this point was usually not on an edge at all, but past the end of a triangle.
- Forces at the height of the road or higher pitch the nose up instead of down. That goes for a frontal hit, and for braking.

The game's correction, `FUN_00419450` and its four callers, only reacts to a rotation above 10 radians per second for 0.25 seconds. A car that hangs still never triggers it. Friction contacts read from the physics engine show what is touching:

```text
pos(-21823.75 1.93 10689.37) up 0.982 forward y 0.191, speed 0
  body touches 'obj254' (a static bridge part, 3 points)
  wheel 0, 1, 2, 3 touch nothing
  wheel y -0.28 on all four, the wheels hanging from their springs
  wheel speed about 69 radians per second on all four
```

Under that bridge part the car looks lifted, and it can't drive because nothing touches the road.

### At 51 and 165 FPS

These hang-ups also happen at 51 FPS, at the same spots, so this part concluded that they had nothing to do with the frame rate. That was too quick. Cars that really get caught happen at any frame rate, but [part 12](#patch-part-12-contacts-that-outlive-their-triangle) shows that the contacts that hold a car up past the end of a triangle happen mostly from 66 FPS on: 0 to 3 per race below that, 21 to 30 above 100 FPS. Two 900 second runs with the same bot:

| | 165 FPS | 51 FPS |
|---|---|---|
| Mean distance of the three fastest racers | 96.5 thousand units | 96.6 thousand units |
| Wheel y range of the player's car, 0.1% to 99.9% | -1.06 to 0.03 | -1.17 to 0.05 |
| Checks of a stationary car that found all four wheels off the ground | 2 | 2 |
| Checks of a stationary car that found one axle off the ground | 4 | 1 |

The floating racer was seen once in about 2270 seconds at 165 FPS and not in the 900 seconds at 51 FPS, which is too little to say anything about how often it happens.

### The fix

`hung_check` replaces the call to `FUN_00403170` at `0x00428F30`, in the function that drives the player, the racers and the police, and runs right after it. It reads the friction contacts of each wheel from the physics engine (object `+0x28`). `FUN_00403170` itself uses a flag that the friction listener sets when a contact is created and clears when any contact is removed, so that flag can read 0 on a wheel that still touches something. It doesn't change what the turbo does with it.

A car counts as hung when both of these hold:

- its speed is below 1.5 units per second;
- no front wheel or no rear wheel touches anything, or the y of its up vector is below 0.5.

After 3 seconds of that it calls `FUN_0040E5A0`, the same function the Enter key and the game's own correction use, which puts the car 20 units above a free spot on the road. The times are in `HUNG_TIMES` at `0x00751F40`, one for each of the 19 racer slots and one for the player.

A car that can still move doesn't count, as its speed goes above the limit. That includes a car with its front in the air that reverses out on its rear wheels.

### Measurements

Drives with the player's car under Wine at 165 FPS, from the same spot and heading with the gas held down, with a test build that can place the car:

| Build | Result |
|---|---|
| Without `hung_check`, first drive | hangs at y = 21.8 on the side of the ramp, one wheel touching, and is still there after 18 seconds |
| Without `hung_check`, second drive | hangs at y = 44.2, no wheel touching, and is still there after 18 seconds |
| With `hung_check` | hangs at y = 21.7, and is back on the road 3 seconds after it stopped |

Two whole races with the bot, with `hung_check`, both up to the finish screen:

| Frame rate | Race took | `hung_check` moved |
|---|---|---|
| 165 FPS | 471 s | a racer lying on its side against a canal wall; the player hanging at y = 34 at the end of a ramp; the player again 3 seconds later, see below |
| 51 FPS | 431 s | nothing |

It moved no car that stood on its wheels, in these races or at the start. The reset itself can put a car on an edge or inside something, because `FUN_0040E5A0` only checks for other vehicles. In the race at 165 FPS the first reset left the player's car at y = 20 with no wheel touching. Without this part a car stays there, even after pressing Enter, which part 12 explains. `hung_check` tried again after 3 seconds and the game chose the next free spot.

### What this doesn't establish

- The numbers are from Wine with software rendering, a bot and test placements. The author checked the result in-game before the release, without these measurements. What lifted the green car in the test on real hardware wasn't seen, only the same kind of thing.
- A car can still hang for those 3 seconds, and a car with both axles on something, like on top of another car or pressed against a wall, doesn't count as hung. Enter still works for those.
- A frontal hit still lifts the nose, as it follows from where the center of mass is. Moving that would change how every car drives.

## Patch part 12: contacts that outlive their triangle

After part 11 a test at 165 FPS under Wine showed the green car stuck with its rear in the air. `hung_check` fired several times and did not free it. The game could be paused and read as it stood:

```text
pos(-2767.55 89.90 7140.47) up y 0.902, forward y -0.425, speed 0.47, hung for 1.93 s
  the road here is flat, at y = 80
  wheel 0 touches the road under it, wheel 1 touches it without pressure, wheels 2 and 3 touch nothing
  body touches 'chunk_248', twice, with these points of the body:
    (-0.99 -1.18 -2.63), the left rear top corner, at (-2761.1 110.9 7161.5), pressure 803
    ( 0.99 -1.18 -2.63), the right rear top corner, at (-2780.1 112.5 7156.7), pressure 11065
  both on the triangle (-2310.7 80.0 7027.9) (-2361.6 90.0 7026.2) (-2338.3 80.0 6831.0)
  that triangle is 422 and 439 units away from those corners, and its plane runs about 60 units above them
```

So what held the rear of the car up was a contact with a piece of ground far away.

### How a contact ends

The physics engine creates a contact when two objects collide. For a corner of a body on the ground, it holds that corner and a triangle. Each physics step handles it in three stages:

1. `FUN_00505CC0` works out its state, through `FUN_005052D0` for a point on a triangle. The gap is the distance to the plane of the triangle, and a plane has no edges. A negative gap becomes 0, which counts as touching. Whether the corner is still over the triangle is checked by `FUN_005094E0`, but only when the byte at `+0x60` of the contact is 1, and that check clears the byte.
2. Friction (`FUN_0053FB20`, `FUN_0053E010`) sets that byte when the contact slips further than its friction spring allows. For wheels `FUN_00505CC0` sets it itself, every time.
3. `FUN_0053FA30` or `FUN_00549940` removes the contact if the check failed, or if the gap is 0.045 or more in the engine's units, a tenth of the game's. Otherwise it pushes (`FUN_0053D370`), with no limit on the push.

So a contact that slides gets its check in the step after it slipped. That was the design.

### Why that stopped working above 66 FPS

The function that drives the player and the racers, `FUN_00428C70`, calls `FUN_004F21E0` at `0x00428ED5`, which calls `FUN_004F3810`. That runs `FUN_00505CC0` on every contact of the car's body, once per frame, and nothing reads the result. It uses up the byte at `+0x60`: if the check fails there nobody hears of it, and the next physics step does no check.

The world steps at a fixed 66 Hz. At 30 frames per second about half of the steps have no frame before them, and those checks count. From 66 frames per second on, a frame falls between any two steps and no check ever counts. Wheels aren't affected, as they set the byte again every time. Traffic doesn't run `FUN_00428C70`.

The measurements below show this directly. With the same bot on the same stage, the code without this part has 0 to 3 such contacts per race up to 60 FPS, and 21 to 30 above 100 FPS.

### What that does to a car

A contact that survives keeps pressing the body against an invisible extension of its triangle. A contact can only push, so the planes that fall away from the car let go by themselves. The ones that last are the ones that rise in front of it. The car climbs them nose first until its front wheels are off the road, and most of the drive is on those wheels. This is the report that started part 9: the front pulls up out of nowhere and the car can't drive any further.

It needs no reset and no hit. In one race at section 238 of etappe 5, at the limit of 240:

```text
150.08 s  pos(-3445.0 87.9 7744.2)  forward y 0.03  speed 20.5  body on a triangle of chunk_238, 23 units past it, pressure 23524
151.31 s  pos(-3301.3 99.5 7730.8)  forward y 0.79  speed  3.4  the road is at y = 81 here
```

The hang-up of part 11 was the same thing. At y = 19 on the side of the ramp the body hangs from a point 10 units past the end of the triangle, with a pressure of about 18000 and one wheel touching. That point is also the pivot of the pendulum that part 11 saw.

### Why a reset didn't help

`FUN_005020A0`, which moves an object, leaves its contacts alone, and it stops the object, so nothing slips and nothing asks for a check, at any frame rate. The contact only ends if the body lands more than 0.045 above the plane. A reset puts the car 20 units above the road, so where the old plane runs higher than that, the contact stays with a gap of 0. The corners stay where they are while the rest of the car falls, which gives the rear in the air. `hung_check` or Enter moves the car to the next spot and the same contact goes along. A contact 60 units below its plane would take about 300 seconds to work its way up and let go.

A race on the v1.5.0 code caught all of this by itself: the player's car ran into a contact 27 units past chunk_188 at 303 s, stood up, and then hung at y = 100 above the road at y = 80, the height of a reset, swinging between forward y 0 and 0.86, for the 112 seconds until the end of the run. The bot pressed Enter 25 times, and `hung_check` fired as well.

### Other things wrong with the reset

Reading `FUN_0040E5A0` for this turned up more, all from the original game, and made worse by `hung_check` calling it more often:

- It sets the waypoint of the car without taking the car off the list of the old one. That waypoint counts the car forever. Lanes look taken for the rest of the race, for other cars and for the next reset, which then moves the car further ahead. Two Enter presses at the start moved the car 128 units ahead each.
- Every reset of any car sets the time for the 5 second wait of the Enter key. A racer that gets reset every 3 seconds keeps Enter from working at all.
- Near the end of the track it steps to the next section without wrapping around. When the lanes of the last section look taken, the game stops with the error `Illegal chunk: 327`.
- It takes the height from the first surface it finds under the lane, with no look at how high that is. At sections 296 and 305 of etappe 5, where the road runs at y = 80 to 100, that is the ground at y = 0, so the car ended up at y = 1 under the road. On etappe 6 the same happens at sections 175, 183, 194 and 244, and on etappe 7 at section 15 it picks the surface at y = 449 above a tunnel, for a road at y = 73. This comes from reading the track files for every lane: only these three stages have it.
- The move stops the car but not its rotation, and the game's correction for a spinning car (`FUN_00419450`) goes on until the spin stops, so a car can get reset again on the next frames and comes down still turning. In a test with a fast spin the reset fired once or twice, as the spin dies off quickly, so this matters less than the rest.

### The fix

| Hook | Where | What it does |
|---|---|---|
| `contact_check` | start of `FUN_00505CC0`, `0x00505CC6` | Sets the byte at `+0x60` on every call, so every contact gets the check on every step, as wheels already did. The game's own removal does the rest |
| `move_object` | start of `FUN_004F3130`, `0x004F3130`, which all moves of an object go through | Removes the object's contacts with `FUN_004F2910`, the game's own function for when it turns off collisions |
| `reset_unlink` | before the move in the reset, `0x0040E7C0` | Takes the car off the list of its waypoint with `FUN_004A7020`, as the game's own respawn `FUN_0041CAE0` does |
| `reset_done` | stores the time of the reset, `0x0040E818` | Only sets that time when the call came from the Enter key, and stops the rotation of the body. The wheels keep theirs, so a reset feels as it did |
| `reset_next_section`, `reset_previous_section` | step to another section, `0x0040E838` and `0x0040E841` | Wrap around at the ends of the track |
| `reset_height` | adds 20 to the height, `0x0040E7B6` | When the surface is more than 25 units from the lane's own height, uses the lane's height. Not for a lane marked as not for placing cars (flag 4), where the lane can run far under the road, unless no surface was found at all |

A smaller change was tried as well: putting the byte back after the call in `FUN_004F3810`, which brings back the game's own rule at any frame rate. It measured the same in five races. But in `FUN_0053D590` a slow creep under load rewrites the friction spring without setting the byte, for bodies as well as for wheels, so that rule misses a corner that slowly crawls past the end of a triangle, at any frame rate. Checking every time covers that too. What it costs is a few float operations per contact per step. A body that crosses from one triangle to the next loses its contact and sags about 0.09 units before it collides again, which is what the game always did for a body that slides at low frame rates.

`hung_check` stays. A car can also really get caught, with contacts on what it touches, and that now gets it free, as nothing comes along.

### Measurements

Whole races with the same bot, all five cars on the track scanned every 0.25 seconds. "Past its triangle" means a corner or edge of a body more than 12 units from the triangle or edge of its contact. A race can end early when the bot wrecks its car, as it doesn't avoid anything. Several races ran at once, which is why the frame rates without a limit vary.

| Code | Etappe | Frame rate | Contacts past their triangle, per race | Seconds with a nose above 0.5, all cars together |
|---|---|---|---|---|
| v1.5.0 | 5 | 30 | 0, 2, 1 | 1.5, 12.6, 7.2 |
| v1.5.0 | 5 | 51 | 0, 0, 0 | 2.7, 7.1, 9.5 |
| v1.5.0 | 5 | 60 | 3 | 14.4 |
| v1.5.0 | 5 | 114 | 21 | 3.4 |
| v1.5.0 | 5 | 238 | 26, 26 | 17.8, 83.3 |
| v1.5.0 | 4 | 137 | 30 | 29.7 |
| this patch | 5 | 30 | 0 | 9.5 |
| this patch | 5 | 51 | 0, 0 | 6.2, 11.2 |
| this patch | 5 | 60 | 0 | 19.5 |
| this patch | 5 | 122 to 146 | 0, 0, 0 | 10.6, 7.4, 9.7 |
| this patch | 0, 1, 2, 3, 4, 4, 6, 7, 8 | 101 to 127 | 0 on every one | 7 to 39 |

The contacts tell the story. The time with a nose up mostly comes from hits, which the bot has plenty of: most of what remains is the car running into traffic or riding up onto a truck at full speed, and it says more about the bot than about the physics. The most, on etappe 4, comes from its fourth racer, which drives back and forth across the road near the start for the whole race. It does the same on v1.5.0.

Tests with a test build that can place a car, under Wine:

| Test | v1.5.0 | This patch |
|---|---|---|
| On its back on a flat bridge deck for 0.4 s, then moved to the spot of the stuck car, three times | Nose down at forward y -0.4, rear in the air, the state of the stuck car. `hung_check` fires and it comes back the same at sections 245 and 244 | Lands flat on all four wheels every time, no `hung_check` |
| The ramp of part 11, gas held, three drives, without `hung_check` | Hangs at y = 19 on a contact 10 units past its triangle; next caught on a part at y = 15, then on its roof | Drives past the ramp, three times |
| In those drives, samples of a body contact that presses while more than 1 unit from its triangle | 169 of 732, up to 191 units away | 0 of 323 |
| Drive through section 247 of etappe 5 with the gas held, where the car stood up nearly vertical | Nearly vertical at y = 105 | Drives on |
| Enter right after a reset of a racer | Ignored | Works |
| Waypoint entries of cars that are elsewhere, after 2 resets of the player and 2 of a racer | 4 | 0 |
| Reset at the last section, with its lanes marked as taken | `Illegal chunk: 327`, the game stops | Lands on section 0, the race goes on. Also in reverse |
| Reset at sections 296 and 305 of etappe 5 | Lands at y = 1.4 and 0.2, under the road | Lands on the road, at y = 93 and 81 |
| Reset at section 15 of etappe 7 | Not run; the track file gives y = 449 above the tunnel | Lands at y = 74 |
| Moving the player on and off moving cars, and resetting it and the racers while touching, 935 times, 126 of them with the body touching something | | No crash and no error |
| On its roof, pushed sideways across triangles for 5 s, changes in the body's contacts | 15 | 17 |


### What this doesn't establish

- The numbers are from Wine with software rendering, a bot and test placements. The stuck car itself ran under Wine at 165 FPS. This part was released before anyone played it on real hardware. The author then tested the v1.5.2 test build, which includes it, in-game.
- How the green car came to touch that triangle isn't known: the game was stopped after it happened. That triangle is about 400 units from the road, and the moves before the pause weren't logged.
- The frame rates of the PCs of the time aren't known, so why this went unnoticed then is inferred.
- A frontal hit still lifts the nose, and a car can land on its roof or on another car. These were all seen in the races, with contacts that really touch.
- A car with both axles on something, like pressed against a wall, still doesn't count as hung. Enter works for those, and racers reverse out by themselves.
- `hung_check` also runs after the finish and during an arrest, so a car lying on its roof by then gets put back as well.

## Patch part 13: what still counted frames

Parts 9 and 12 took the frame rate out of the car physics. For this part the whole of `spel.dat` was read again for anything else that depends on it, in two ways:

- Every reader of the time step, every `__ftol`, every use of the tick clock and of `rand`, every value that updates itself without a time step and every object handler. Each finding was then checked by a second, independent read of the code.
- The game ran at exact limits of 30, 60, 120 and 240 FPS, with every value in its memory compared, to catch what reading misses.

### What was already fine

World time, steering, gas and brake ramps, racer and traffic speed, gears, wheel forces, laps, the race clock, money, game over and arrest timers, engine and skid sounds, the speedometer and the fixed-step physics. The player's ramps follow time: each steering key moves `2 × dt` per frame, so from -100 to +100 takes 0.5 s, the gas rises 300 per second and the brake 320, and part 9 keeps what rounding takes off. With held keys the gas took 0.33 s from 0 to 100 and the brake 0.31 to 0.33 s, at 30 and at 240 FPS alike. World time matched the clock at every limit measured.

Positions don't judder above 66 FPS either: the world interpolates them between physics steps. The trailer code can't be reached: nothing calls or points at `FUN_00431320`, so `trailer_push` and `trailer_fade` from part 9 never run. They do no harm and stayed in.

### What wasn't

| What | Where | What the game does | Result |
|---|---|---|---|
| Police brake | `FUN_00407D90`, `FUN_00407ED0`, `FUN_00408030`, `FUN_00408E10` | `FUN_004037A0` sets the brake to 0 while the car is below its target speed, which it mostly is, then these add `dt × 400` (or 200) in the same frame, so the brake is one frame's amount | 13.3 at 30 FPS, 2.4 at 165: a chasing car hardly slows down, and runs into or past its target. On the six stages with police |
| Supercop pedals | `FUN_0041F5E0` at `0x0041F7F9`, reversing to get free; `FUN_004200E0` at `0x004204B3`, braking in front of its target. Since v1.5.3 also `0x0041F8DB`, forward for one frame while getting free, and `FUN_00420CA0` at `0x00420E15`, gas while ramming, which the turbo sets to 100 anyway | `pedal = dt × 800`, not added up | 26.7 at 30 FPS, 4.85 at 165: from about 120 FPS it gives up on getting free after 1 second. Stages 1, 3 and 4 |
| Supercop patrol | `FUN_004060D0` | Gas ±1 per frame | From full gas to none takes 3.3 s at 30 FPS, 0.6 s at 165 |
| Chase camera | `FUN_004B1380` at `0x004B195F`, `0x004B1974`, `0x004B198D` | Moves a fixed part of the way per frame, with no time step | Vertical time constant 0.32 s at 30 FPS, 0.06 s at 165: it sits closer at speed and passes on every bump |
| Car lighting | `FUN_004A8200` | `c = (int)(c + (road - c) × dt × k)` per color channel | A step below 1 does nothing going up and loses a whole level going down. A car stays up to 165 levels too dark at 165 FPS when standing, 41 when driving |
| Skid mark length | `FUN_00444D20` | One section per frame, up to 48 | 1.6 s at 30 FPS, 0.29 s at 165, and the rest of a long slide leaves nothing |
| Skid mark fade | `FUN_00444F80` | At least 1 alpha per frame | Gone in 1.8 to 5 s at 30 FPS, 0.33 to 0.92 s at 165 |
| Smoke fade | `FUN_00446730`, `FUN_0043D8F0` | At least 1 alpha per frame, while the size follows time | Visible for 4 s at 30 FPS, 0.8 s at 165, at a quarter of the size |
| Smoke drift | `FUN_004467F0`, `FUN_0043D970` | Speed × `min(0.99, dt × 15)` per frame (20 for damage smoke): the time step the wrong way around | Moves 0.67 times the car's speed at 30 FPS, 0.067 at 165. Below 15 FPS for tyre smoke and 20 for damage smoke the factor reaches its limit of 0.99, and the smoke keeps going far ahead of the car |
| Mud and water | `FUN_00451DD0`, `FUN_004553B0` | 4 new particle systems per frame in a zone, with no time limit | The room for 100 systems is full in 0.83 s at 30 FPS, 0.15 s at 165, and then sparks and debris get refused too. Stages 2, 5, 7 and 8 |
| Pickup spin | `FUN_00451380` | `PerSecToPerFrame(600)` in its script runs while loading, when the time step is still a default of 0.1, and gives 60 units per frame | 1.8 turns per second at 30 FPS, 9.7 at 165 |
| Pickup shrink | `bonus.dso` `DoDefault_OnFadeout` | Size × 0.6 per frame | Takes 0.2 s at 30 FPS, 0.036 s at 165 |
| Animated objects | `FUN_00469C60` | A step waits a frame longer than its time and loses what it went over | A 50 ms frame shows for 100 ms at 30 FPS and 61 ms at 165 |
| Debris spin | `FUN_0045AF90`, `FUN_0045C660`, `FUN_0045CF30`, `FUN_00461150`, `FUN_00462300` | Adds a random 0.1 radians on average per frame, on each axis | 3 rad/s at 30 FPS, 16.5 at 165 |
| Letters | `FUN_0045CCA0` | Speed × 0.99 per frame | 74% left after a second at 30 FPS, 19% at 165. Stage 4 |
| Speed camera flash | `FUN_0043B130` | Lasts one frame | 33 ms at 30 FPS, 4 ms at 240. Without vertical sync that can miss the screen altogether |
| Portrait outline | `FUN_00493D00` | Truncates its step | Peaks at 254 at 30 FPS, 227 at 165, and stops pulsing above 212 FPS |
| Turbo tank | `FUN_0044E970` | One unit per at least 100 ms, rounded up to a whole frame and to the tick of `GetTickCount` | Worked out for ticks of 15.6 ms: 12.4 s at 30 FPS, 10.8 s at 165 |

The figures in this table come from the code. The measurements are below.

### The fix

Most of these get what they did at 25 FPS, at any rate above that. It's the same rate as `frame_share` in part 9. The game doesn't say what it was tuned for. Below 25 FPS a frame stands for a whole step, as it always did.

| Hook | Used by | What it does |
|---|---|---|
| `TICK`, in `frame_limit` | `skid_section`, `skid_fade`, `tyre_smoke_fade`, `damage_smoke_fade`, `mud_spray`, `water_spray`, `pickup_fade`, `animation_step` | Adds up the time step per frame and sets a byte in frames where 0.04 s has passed. Those calls run only in such a frame, so they run 25 times per second. Below 25 FPS that's every frame |
| `frame_share` | `camera_damping`, `patrol_step`, `pickup_spin`, `particle_spin`, `mail_drift`, `police_brake` | `min(1, dt × 25)`, from part 9 |
| `long_step` | The Supercop's pedals, the rise of smoke, the time inside `animation_step` | `max(dt, 0.04)` |
| `camera_damping` | | Replaces a debug print at `0x004B18D4`. Works out `k × s / (1 - k + k × s)` for each axis, with `s` from `frame_share`, and the three FMULs read those. That keeps the distance the camera lags behind a car at a steady speed the same at any rate, which `1 - (1 - k)^s` wouldn't |
| `color_round` | Car lighting and the portrait outline | Adds a different part of a level before the conversion, each time, from a sequence with even spread. A step of 0.3 then goes through 3 times out of 10, going up or down. It needs no room per car, and it can't pass the target |
| `police_brake` | | The brake becomes at least what a frame at 25 FPS would add: 16, or 8 at `0x00408ECC`. Where the brake does add up, it goes on doing so |
| `smoke_drift_tyre`, `smoke_drift_damage` | | Multiply by `1 - 10 × dt` and `1 - 5 × dt`, equal at 25 FPS. Smoke then travels as far at any rate, also below 25 FPS |
| `turbo_stamp` | | Keeps what a unit went over 100 ms, unless the key has been up. A tank takes 10 s at any rate, the time the game's own number gives |
| `flash_done` | | The flash goes on until 0.04 s has passed |

What this means for the camera: at speed it sits about as far back as at 25 FPS, and it follows softly. Anyone used to the game at a high frame rate sees a camera that lags more than they knew.

### Measurements

Under Wine with software rendering at 640x480, at exact frame limits, with v1.5.1 as "before" and v1.5.2 as "after". Six games ran at once, so the limit of 240 reached about 225 FPS, and 190 to 200 in some runs. The bot drives the player's car along the path of a racer.

On stage 5, with the bot braking for a second every 5 seconds:

| Measure | 15 FPS | 30 | 60 | 120 | 165 | 240 |
|---|---|---|---|---|---|---|
| Pickup spin in units per second, before | 907 | 1809 | 3565 | 7224 | 9873 | 11530 |
| After | 903 | 1513 | 1480 | 1497 | 1508 | 1506 |
| Vertices added to a skid mark per second, before | 30 | 60 | 119 | 232 | 304 | 423 |
| After | 30 | 50 | 51 | 53 | 55 | 52 |
| Seconds until a skid mark that starts at alpha 200 is gone, before | 3.6 | 1.8 | 0.9 | 0.5 | 0.3 | 0.2 |
| After | 3.6 | 2.2 | 2.2 | 2.2 | 2.2 | 2.2 |
| Alpha of tyre smoke 1 to 2 seconds old, out of 128, before | 86 | 85 | 39 | 0 | 0 | 0 |
| After | 86 | 92 | 91 | 91 | 91 | 91 |
| Steps per second of an animated object, before | 6.7 | 11.8 | 17.3 | 21.7 | 23.3 | 23.1 |
| After | 6.7 | 10.1 | 10.1 | 10.1 | 10.1 | 10.1 |
| Camera distance at speed 20, before | 83.5 | 77.1 | 74.1 | 72.4 | 72.0 | 71.6 |
| After | 83.5 | 78.5 | 78.7 | 78.8 | 78.9 | 78.7 |

The camera distance is corrected for the one frame between the game moving the car and moving the camera, which a reading between frames sees. Without that a slower frame rate looks about 6 units further away than it is.

With the test build that can place the player's car, standing still on stage 5:

| Measure | 15 FPS | 30 | 60 | 120 | 165 | 240 |
|---|---|---|---|---|---|---|
| Car light 20 seconds after moving from a dark spot at 69 to a light one at 247, before | 233 | 218 | 188 | 129 | 89 | 69 |
| After | 247 | 247 | 247 | 247 | 247 | 247 |
| Seconds for the camera's sideways lag to fall to 37% after the car moves 25 units, before | 0.67 | 0.40 | 0.20 | 0.13 | 0.11 | 0.07 |
| After | 0.71 | 0.45 | 0.44 | 0.44 | 0.41 | 0.43 |
| Seconds until a mud zone fills the room for 100 particle systems, before | 1.6 | 0.8 | 0.4 | 0.2 | 0.15 | 0.10 |
| After | 1.6 | 0.93 | 0.96 | 0.96 | 0.94 | 0.96 |
| Seconds for a pickup that was taken to shrink to 5% of its size, before | 0.40 | 0.20 | 0.10 | 0.05 | 0.036 | 0.025 |
| After | 0.40 | 0.23 | 0.22 | 0.22 | 0.22 | 0.22 |

The camera's times include a frame or two between the move and the first reading. The worked-out value from 25 FPS up is 0.36 s.

On stage 1, with police and with the player's damage held above the limit for smoke. The limit of 240 reached 164 to 168 FPS here:

| Measure | 15 FPS | 30 | 120 | 240 limit |
|---|---|---|---|---|
| Median brake of chasing police, before | 26.7 | 13.3 | 3.3 | 2.45 |
| After | 26.7 | 16 | 16 | 16 |
| Seconds damage smoke stays visible, before | 3.3 | 4.1 | 1.0 | 0.74 |
| After | 5.6 | 4.9 | 4.9 | 4.9 |

After the change, the police brake was 16 at 60 and 165 FPS as well. On stage 2, with speed cameras, the flash was shown for one frame at every rate before. With v1.5.3, which doesn't differ from v1.5.2 here, it lasted 36 to 44 ms from 30 FPS up: 1 or 2 frames at 30 FPS, 3 at 60, 4 or 5 at 120, and 4 to 7 at 165. At 15 FPS it is still one frame. A full turbo tank, with the bot holding the key, lasted 13.3 s at 15 FPS and 10.0 to 10.3 s from 30 FPS up before, and 10.0 s at every rate after. `GetTickCount` steps by 1 ms under Wine, so the 12.4 s worked out above for 30 FPS doesn't show here. The Supercop never got stuck long enough in these races to try to get free.

Smoke and the turbo tank changed below 25 FPS as well. At 15 FPS tyre smoke moved 244 units on average before, and 3 after.

The new code also ran on all nine stages for 150 seconds each at the limit of 240, with no error, and with no contact past its triangle (part 12). With Wine set to Windows XP, so in a 16-bit display mode, a race on stage 2 ran at 60 FPS with a working flash.

### Left as it is

- `FUN_004AA0C0` steps the world by a running average of the time step, `avg = (49 × avg + dt) / 50`. It has no lasting error, but after a sudden change in frame rate the world runs at another pace for a moment: from 165 to 60 FPS it starts at 36%, and is within 5% after about 2 seconds. How long that takes depends on the frame rate, as it counts 50 frames. A weight that follows the time step instead would make the world drift away from the clock when the frame rate keeps changing, so this stays.
- Path objects such as planes and helicopters take their number of frames from the time step when they start, the form part 9 calls fine. A slow frame at exactly that moment makes one run too fast. Rare, and only looks.
- The number of particles in a system falls with the time step, at 4 per dirt system at 30 FPS and 13 at 165. It's the game's own rule for slow PCs, and more isn't worse.
- Traffic comes back with a chance of 20% per frame, but the rules for free space decide nearly everything. Below 15 FPS on the smoothed time step it doesn't come back, as the game intends.
- The alert lamp of a Supercop goes off 14 frames after it leaves: 0.47 s at 30 FPS, 0.085 s at 165.
- Police lights, the helicopter rotor, the game over orbit and the finish flag use whole steps, with at most a few percent of difference.
- The 60 ms wait between damage from hits uses the real time, so below about 17 FPS sustained contact can do damage every frame. The total damage of all cars after 90 seconds on stage 2 showed no rise at 15 FPS: 2054 and 528 in two races at 15 FPS, 824 to 2199 at 30 to 240 FPS.

### What this doesn't establish

- The numbers are from Wine with software rendering, with a bot and test placements. The author tested the build in-game before the release, without these measurements.
- With six games at once the limit of 240 reached about 165 to 225 FPS, not 240 itself.
- Whether 25 FPS is how the game was meant to look isn't known. It's the one rate the game's own code points at.

## Patch part 14: a long Windows uptime

`GetTickCount` gives the milliseconds since Windows started, as a 32-bit number. Windows 8 and newer don't reset it on a normal shutdown with Fast Startup on, as part 9 found for the other clock. From 2^31 ms, 24.9 days, to 2^32 ms, 49.7 days, that number is negative when it is read as a signed number, and after that it starts again from 0. Part 9 took the time step off another counter. The race still uses `GetTickCount` in 30 places, and the menu in 4.

### The menu

`menu.exe` is written in Delphi, with range checks on. Its log, `MenuTrac.log`, which it always writes, keeps its start time in a signed integer (`FUN_0045F4F8`):

```asm
0045f544  call GetTickCount
0045f549  test eax,eax
0045f54b  jns  0x0045f552
0045f54d  call 0x00402ed0        ; range check error
```

From 24.9 days on, that raises an exception right at the start, and the game never reaches its first screen. Under Wine, with `GetTickCount` moved forward to 30 days, the menu stopped with exception `0x0EEDFADE`, the code of a Delphi exception. At 0 days it ran as usual. The patch makes this `jns` a `jmp`. It does the same with the overflow check where each log line works out how long the log has run, `jno` to `jmp` at `0x0045F6CB`, which the same number can trip when 24.9 days pass while the menu is open.

### The race

The race compares most of these times without a sign. Three compare `(int)(now - last)`, with `last` starting at 0, so from 24.9 days on the difference is negative and the test never passes:

| Where | What | Effect from 24.9 days on |
|---|---|---|
| `FUN_0044E970`, `0x0044E9CF` | The turbo, one unit of the tank per 100 ms | The turbo does nothing |
| `FUN_0044E830`, `0x0044E85C` | Tyre smoke and brake dust, at most every 100 ms | None ever appears |
| `FUN_00426530`, `0x00426565` | Damage smoke, at most every 200 ms per car | None ever appears |

These become unsigned compares: `jl` to `jb`, and `jle` to `jbe`. The communicator keeps its own times as signed numbers, and starts the blink of the Supercop's alert lamp at 0, so that lamp stopped blinking and beeping. `game_ticks` gives it a count that starts at 1 when it first asks, at `0x0048AC02`.

The other uses are fine: unsigned compares, times that are set before they are compared, the race clock in `FUN_00448470`, which only uses differences, and the 5-second wait of the Enter key, which converts the count to a float that is still precise to about a quarter of a second at this point.

### Measurements

Under Wine, with every call to `GetTickCount` in a test build sent through a function that adds a fixed amount, on stage 2 at 60 FPS, with the bot holding the turbo and the player's damage held above the limit for smoke:

| Uptime | v1.5.1: turbo tank | Tyre puffs | Damage puffs | v1.5.3: turbo tank | Tyre puffs | Damage puffs |
|---|---|---|---|---|---|---|
| 0 days | 10.0 s | 160 | 370 | 10.4 s | 161 | 371 |
| 30 days | not used | 0 | 0 | 10.0 s | 140 | 371 |

A race that starts before 24.9 days and runs past it was fine before too, as the times get set first.

The menu, through the launcher, with the same change to `menu.exe`:

| Uptime | v1.5.2 | v1.5.3 |
|---|---|---|
| 0 days | runs | runs |
| 30 days | exception at the start | runs |
| Starting just past 24.9 days | exception at the start | runs |
| Running across 24.9 days, and across the wrap at 49.7 days | runs | runs |

### Not covered

- Three overflow checks in the menu's timer queue, in `FUN_0045B2D0` and `FUN_0045B494`, can stop it in the few seconds when the count wraps around at 49.7 days. Without them the queue would fire the same event over and over instead, so they stay. In the test across the wrap the menu kept running.
- A race running at the very moment the count wraps can keep the Enter key waiting, as its wait compares floats of the count. Each race is its own process, so the next one is fine.
- All of this ran under Wine, with the count moved forward in a test build. The author tested the build in-game before the release, with no figures on the uptime.

## Patch part 15: the launcher's wait

Under Wine the screen stayed black for about 6 seconds before the menu appeared, at startup and after every race.

### Why

`A2Racer4.exe` covers the screen with a black `MOTOR` window and runs `menu.exe /FirstTime`, then `spel.dat` each time the menu ends with exit code 40, and `menu.exe /Default` after each race (`FUN_00401250`). It checks its messages with `PeekMessageA` just before it starts the menu. Then it waits in the C library's `_spawnve` with `P_WAIT`, which calls `WaitForSingleObject(process, INFINITE)` at `0x004055BB` and checks no messages until that program ends.

Before it opens a window, the menu switches to 800x600: `FUN_00481634` tries 24, 16, 15 and 32 bits with `ChangeDisplaySettingsA`. After a program changes the display mode, Wine sends `WM_DISPLAYCHANGE` to every top-level window with `SMTO_ABORTIFHUNG` and a timeout of 2000 ms (`display_mode_changed` in `win32u/sysparams.c`). The launcher's thread owns three: `MOTOR`, and two hidden windows for text input, `IME` ("Default IME") and `Wine IME`. A trace with Wine 11.20 of the menu's start after a race:

```text
50100.755  menu.exe sets 800x600
50100.833  WM_DISPLAYCHANGE to 0x10056 (MOTOR)
50102.833  no answer after 2 seconds
50102.833  to 0x10064 (Wine IME)
50104.833  no answer after 2 seconds
50104.833  to 0x1005A (IME)
50106.833  no answer after 2 seconds, then every other window answers at once
```

`SMTO_ABORTIFHUNG` skips the windows of a program that hasn't checked its messages for a while. That is why the start of a race, where the menu puts the display mode back, had no wait: the launcher hadn't checked its messages since it started the menu, 30 seconds before. Just before the menu, it always had. When the menu starts with `/FirstTime`, its log shows the same 6 seconds between its first two lines, here from a game in Lutris with Wine 11.19:

```text
       0 M  0 Version 1/0/0/59
    6073 E  0 GameMenuExceptionLogger : ** Exception logging started **
```

With `/Default` the wait comes before the first line, so the log doesn't show it.

### The fix

The call at `0x004055BB` now goes to `wait_for_process` at `0x00405900`, in unused space at the end of the code section, from [`A2Racer4Fixes_source/launcher_patch.asm`](A2Racer4Fixes_source/launcher_patch.asm). It hands the launcher's messages to its window procedure with `PeekMessageA`, `TranslateMessage` and `DispatchMessageA`, and waits with `MsgWaitForMultipleObjects` until the program ends or another message arrives. A `WM_QUIT` is posted again for the launcher's own loop, after which the code waits as before. The launcher doesn't import `MsgWaitForMultipleObjects`, so the code looks it up with `GetProcAddress`, and also waits as before if that fails. The section's size in memory grows from `0x48F7` to `0x5000` to cover the code. The file keeps its size.

| File offset | VA | Original | Patched |
|---|---|---|---|
| `0x0001F0` | | `F7 48 00 00` | `00 50 00 00`, the size of `.text` in memory |
| `0x0055BB` | `0x004055BB` | `FF 15 14 60 40 00` | `E8 40 03 00 00 90` |
| `0x005900` | `0x00405900` | 179 zero bytes | the code below |

179 bytes at `0x005900`:

```text
53 56 57 83 EC 1C 8B 5C 24 2C 68 8E 59 40 00 FF 15 60 60 40 00 85 C0 74
63 68 99 59 40 00 50 FF 15 50 60 40 00 85 C0 74 53 89 C6 89 E7 6A 01 6A
00 6A 00 6A 00 57 FF 15 10 61 40 00 85 C0 74 16 83 7F 04 12 74 2D 57 FF
15 08 61 40 00 57 FF 15 D4 60 40 00 EB D7 68 FF 00 00 00 6A FF 6A 00 8D
44 24 38 50 6A 01 FF D6 83 F8 01 74 C0 85 C0 74 14 EB 09 FF 77 08 FF 15
DC 60 40 00 6A FF 53 FF 15 14 60 40 00 83 C4 1C 5F 5E 5B C2 08 00 55 53
45 52 33 32 2E 44 4C 4C 00 4D 73 67 57 61 69 74 46 6F 72 4D 75 6C 74 69
70 6C 65 4F 62 6A 65 63 74 73 00
```

The window procedure (`FUN_00401440`) paints the window black, hides the cursor over it and closes it on `WM_CLOSE`. Everything else goes to `DefWindowProcA`. So the launcher's window looks and acts the same while it waits.

### Measurements

Under Wine 11.20 with Xvfb, through the launcher, with a test tool that starts a race, quits it after 35 seconds and then quits the menu:

| | Original launcher | Patched launcher |
|---|---|---|
| Menu on screen after the launcher starts | 6.8 s | 0.7 s |
| Menu on screen after `spel.dat` ends | 6.5 s | 0.5 s |
| Launcher ends after the menu is quit | yes | yes |

With the patched launcher the trace has no timeouts. A `WM_CLOSE` sent to the launcher's window during a race now closes that window at once. The launcher still ends once the race ends, as it did before when it handled that message after the race.

The same in a Windows 11 VM (QEMU with KVM, offline, virtio display at 1600x1200), where the race ran too:

| | Original launcher | Patched launcher |
|---|---|---|
| Menu on screen after the launcher starts | 0.8 s | 0.3 s |
| Menu on screen after `spel.dat` ends | 0.26 s | 0.20 s |
| Launcher ends after the menu is quit | yes | yes |

Windows 11 didn't wait with the original launcher either: its menu log had 31 to 47 ms between the two lines above. Two more runs of each launcher went through the same steps. The one difference: the launcher's black window now follows the display mode, at 800x600 while the menu runs, because it now handles the message for that. It is behind the menu and the race either way.

### What this doesn't establish

- Why Windows doesn't wait for the launcher's windows. In the VM it didn't, before or after the change.
- Windows versions other than 11. The author tested the build in-game before the release, on a system that isn't recorded.

## Patch part 16: a refused Direct3D device

On some PCs the race stops right at the start with "Unhandled exception!" in a box titled "Fout", with or without this patch. It was reported on Windows 11 with a Radeon RX 7900 XTX, and it has been seen over the years on PCs from the Windows XP era to Windows 10.

### Why

`WinMain` (`FUN_00458270`) runs the whole race inside one C++ `try`. Its `catch (CPhysicsException)` shows that exception's own text. Its `catch (...)` at `0x004583E5` shows "Unhandled exception!" and quits. Built with Visual C++ 6, that `catch (...)` also catches access violations, so the box doesn't say what failed.

`FUN_004BBD40` asks `IDirect3D2::CreateDevice` for the hardware device (`IID_IDirect3DHALDevice`) on the back buffer, and if that fails, for the software device (`IID_IDirect3DRGBDevice`). If both fail, it writes two lines to `debug.txt` and returns 0. Its callers, `FUN_004BB560` and `FUN_004C04B0`, ignore that. The software device can't stand in for a refused hardware device here, because the Z-buffer is already in video memory. The next use of the device is `EnumTextureFormats` in `FUN_004C1E10`, through the device pointer at `0x0073B4B4`, which is still 0. That is an access violation at `0x004C1E25`, which ends in the `catch (...)`.

With `CreateDevice` made to fail in a test copy (`FUN_004BBC50` returning `E_FAIL`), the original `spel.dat` and v1.5.4 both end exactly like that under Wine:

```text
(C:\Work\DX3D\D3dev.cpp):253 Could not create HAL device: unidentified error,1
(C:\Work\DX3D\D3dev.cpp):258 Could not create RGB device: undefined error condition
setting palette
enum texture formats
TXFORMAT : STARTING ENUM TEXTURE FORMATS
[0] Unhandled exception!
```

The first line shows a second bug: at `0x004BBDC5` the game passes the focus instead of the error, so the log never said why the hardware device was refused.

All this happens before the texture memory probe of part 4, and no other change of this patch lies on that path, so the original and the patched game ended the same way.

### The fix

- At `0x004BBDC5`, `hal_failed` keeps the hardware device's error at `0x751FB0` and passes it to the log line.
- Since v1.5.6, a refusal because the deeper Z-buffer of part 8 isn't in video memory is tried once more with a 16-bit Z-buffer first, see [Patch part 8](#patch-part-8-deeper-z-buffer).
- At `0x004BBE56`, where both devices were refused, `device_failed` stops the race with the game's own fatal error box (`FUN_004C4150`), using the format of that log line: "(C:\Work\DX3D\D3dev.cpp):253 Could not create HAL device: *error*,*code*". The code is the `HRESULT` as a signed number. For example, -2147467259 is `0x80004005`, `E_FAIL`.

This doesn't make a refused device work. It makes the message say why the device was refused.

### Measurements

Under Wine 11.20, with `CreateDevice` made to fail as above, v1.5.5 shows the box below and logs the same text. Without that change in the test copy, the race starts and runs as before. The author started a race with v1.5.5 on Windows 10 and on Wine 11.20 on Linux.

```text
(C:\Work\DX3D\D3dev.cpp):253 Could not create HAL device: undefined error condition,-2147467259
```

### What this doesn't establish

- Why Direct3D refused the hardware device on that RX 7900 XTX: nothing was measured on that PC. On Windows 11 with an RX 6700 XT the cause turned out to be the size of the display, above 2048 pixels, see [Patch part 17](#patch-part-17-displays-above-2048-pixels). That the RX 7900 XTX has such a display too is likely, but not confirmed.
- Whether every "Unhandled exception!" at the start of a race has this cause. The parts of the race that depend on the PC (display modes, Direct3D, sound, input, system queries and loading the race) were read for others. This is the only path found that fits the report.

## Patch part 17: displays above 2048 pixels

On Windows 11 the race stopped at its start on large displays: with "Unhandled exception!" up to v1.5.4, and from v1.5.5 with the box of part 16, saying "pointer is not a dd object". This was found and measured on Windows 11 Pro build 26300 with a Radeon RX 6700 XT and a 2560x1440 display.

### Why

Direct3D on that Windows refuses any render target wider or taller than 2048 pixels, with `DDERR_INVALIDOBJECT` (`0x88760082`). Standalone tests there:

| Test | Result |
|---|---|
| Full screen at 640x480, 1600x1200, 1920x1080 and 1920x1200, 32 bits, hardware device on the back buffer | created |
| Full screen at 2560x1440, 32 and 16 bits, on the back buffer and on the primary surface | refused |
| Off-screen 3D target of 2048x2048, 2048x1152, 1024x2048, 2047x1025 or 1449x1449 | created |
| Off-screen 3D target of 2049x1024, 1024x2049, 4096x256, 256x4096, 2560x1080, 2560x1440 or 3840x2160 | refused |
| Through `IDirect3D7`: 1920x1080, 2560x1440 | created, refused |

So the rule is a width and a height of at most 2048 each, whatever the number of pixels, the color depth, the Z-buffer depth or the interface. A Windows 11 VM without a graphics card, with Microsoft's own renderer on a virtio GPU, has the same limit: an off-screen 3D target of 2048x2048 is accepted, 2049x1024, 2560x1440 and 3840x2160 are refused with the same error. So the limit is in Windows 11, not in the graphics driver. The software device is refused the same way. The patch runs the race at the display's resolution, so on a 2560x1440 display both devices were refused, which is the path of part 16. The original game runs at 640x480 and never gets near the limit. Wine has no such limit.

Not the cause, each tested on that PC: the deeper Z-buffer of part 8 (16 and 32 bits gave the same), the 32-bit mode of part 10 (16 bits gave the same), the compatibility settings on `A2Racer4.exe` that the race inherits, the driver version and the texture formats.

The check itself is in Microsoft's Direct3D modules for the old interfaces: `d3dim.dll`, which `ddraw.dll` loads for `IDirect3D` to `IDirect3D3` and so for this game's `IDirect3D2`, and `d3dim700.dll` for `IDirect3D7`. Each holds it twice, in the same shape, where a device is created on a surface that has `DDSCAPS_3DDEVICE` and isn't a Z-buffer:

```text
B8 00 08 00 00    mov eax, 2048
39 45 9C          cmp [width], eax
0F 87 ..          ja refuse
39 45 98          cmp [height], eax
0F 87 ..          ja refuse
```

That is the whole limit: a constant, not a capability of the driver. The Windows 10 LTSC 2021 files (19044) have it, and Windows 11 behaves the same. Nothing in Microsoft's documentation says why. dxwrapper names it in its README, as the `LegacyD3DResolutionHack` option, taken from UCyborg's project of that name, and the owner found that dxwrapper with `Dd7to9` runs the race at 2560x1440 on an RX 6600 XT: that option replaces `ddraw.dll` altogether and draws through Direct3D 9, so Microsoft's modules with the check never run.

### The fix

`startup` calls `choose_resolution` with the resolution it found, from the display or fixed by the patcher. That first calls `probe`, which asks Direct3D whether it accepts a render target of that size, without a window and without changing the display mode: `DirectDrawCreate`, `SetCooperativeLevel(NULL, DDSCL_NORMAL)`, an off-screen surface with `DDSCAPS_OFFSCREENPLAIN | DDSCAPS_3DDEVICE | DDSCAPS_VIDEOMEMORY`, `QueryInterface` for `IDirect3D2` and `CreateDevice` for the hardware device on that surface. Then it releases all of it. One probe took about 50 ms on that PC.

Since v1.5.7, right after that `QueryInterface`, which is when `ddraw.dll` loads its Direct3D module, `probe` calls `unlock_d3d`. That looks up `VirtualProtect` in `kernel32.dll`, and for `d3dim.dll` and `d3dim700.dll`, when `GetModuleHandleA` says the module is loaded, goes through its code, from `BaseOfCode` for `SizeOfCode` bytes of its PE header, for every `B8 00 08 00 00 39`: `mov eax, 2048` followed by a `cmp` with `eax`. It makes each one `mov eax, -1`, which no width or height is above, through `VirtualProtect` with `PAGE_EXECUTE_READWRITE` and the old protection back after the write. That is what dxwrapper's `LegacyD3DResolutionHack` does, in the game's own process and only in memory: the files on disk don't change, and the change ends with the game. The probe that follows then accepts the display's size, so the race runs at it. Where the modules aren't loaded, as under Wine, or hold no such bytes, nothing is changed and the probe decides as before, so the fallback below still covers a Windows build that differs.

`hal_refused` of part 8 also handles `DDERR_INVALIDOBJECT`, the error of that check: it runs `unlock_d3d` again and, when that changed something, asks for the hardware device once more. That covers `ddraw.dll` loading its Direct3D module anew between the probe and the race, which wasn't seen.

- Accepted: nothing changes. That is every display up to 2048x2048, any size on Windows 10 and 11 once the check above is removed, and any size under Wine.
- Refused: it goes through the modes that `EnumDisplaySettingsA` lists, no larger than the display, best first, and takes the first one Direct3D accepts. Best is the nearest shape, by the error `|w × H − W × h| / h`, which is 0 for the display's own shape, and of those the largest. Each round looks for the smallest key above the one tried last, so no size is probed twice. 2560x1440 and 3840x2160 give 1920x1080.
- Nothing accepted, or no DirectDraw: the resolution stays as it was, and the race stops with the box of part 16.

The mode table, the 3D view and the HUD then follow the chosen size as before. This also applies to a fixed resolution from the patcher, and it happens in memory at every start.

That code is the second part of the added code, at the end of `.rdata`, because the first part has only 8 bytes left. The patcher raises the virtual size of `.rdata` to `0x17000`, up to `.data`, and marks the section executable: `spel.dat` has no NX flag, but with DEP set to cover all programs, code in a section that isn't executable would stop. See [All added and changed bytes](#all-added-and-changed-bytes).

### Measurements

- On that Windows 11 PC, with a build from before the Z-buffer retry of part 8: the probe refused 2560x1440, the race set 1920x1080 at 32 bits, the hardware device was created and the race ran, also with the compatibility settings the launcher there passes on. The author then started the game through the launcher there and found that the race looks right.
- Under Wine 11.20 (Staging) with software rendering, on a 1024x768 and a 2560x1440 desktop: the probe accepted the size and the race ran at it. A test copy whose `probe` refuses anything above 2048, as that Windows does, chose 1920x1080 on the 2560x1440 desktop, and the race ran at that size with the HUD placed for 16:9.
- In a Windows 11 VM with Microsoft's renderer on a virtio GPU at 2560x1440: v1.5.5 stopped with "Could not create HAL device: pointer is not a dd object", as reported. v1.5.6 chose 1920x1080 and set that mode. A fixed 2560x1440 from the patcher gave 1920x1080 as well. That VM refuses the hardware device for the deeper Z-buffer of part 8, so v1.5.6 tries again with 16 bits: the hardware device was created at 1920x1080 and the race ran there with the 3D view and the HUD in place.
- v1.5.7 in that VM: the probe accepted 2560x1440 after the unlock, and the race set 2560x1440. The hardware device was then refused for the Z-buffer, with 16 bits too: `D3DERR_ZBUFF_NEEDS_VIDEOMEMORY`, the VM's display adapter running out of video memory at that size, not the 2048 check, which had answered with another error. The race ran at 2560x1440 on the software device instead. With a fixed 2560x1080 from the patcher, the race set that mode, and the hardware device came after the retry with 16 bits, with no software fallback: past the check, a width above 2048 works on the hardware path there. At 1280x800 the hardware device came after the retry with 16 bits, as before.
- The assembled `unlock_d3d`, run under Wine against the Windows 10 `d3dim.dll` and `d3dim700.dll` loaded without running them: 4 places changed, 2 in each, and a second run finds none. Under Wine itself the modules don't exist, so the race starts as before.
- The unlock on a real graphics card: the owner found that dxwrapper's Direct3D 9 path runs the race at 2560x1440 on an RX 6600 XT, so the card has no such limit itself. This patch's unlock on that PC is the test that remains.
- In a Windows 98 SE VM, whose DirectX is a Wine-based wrapper with software rendering: the probe accepted 1600x900, the hardware device was created and the race's logic ran. That VM shows no 3D picture with any version, the original game included.

### What this doesn't establish

- Whether the hardware device, past the check, draws the race at 2560x1440 on a real graphics card: the VM has too little video memory for that size, though it did take 2560x1080, and dxwrapper's result on the RX 6600 XT went through Direct3D 9. Windows 10 has the check in its files; whether it refused the device there wasn't run.
- A fixed resolution above 2048 on real hardware. In the Windows 11 VM it went through the same code and gave 1920x1080.

## Patch part 18: the 8-bit palette

With "3D kaart" (3D card) off in the menu, the game runs the race in an 8-bit mode with a palette, on Direct3D's Ramp software renderer. On Windows 11 it stopped at once with "Pal.cpp(162) : could set entries (undefined error condition)", with this patch and with the original `spel.dat` alike.

### Why

On that Windows, the emulation of 8-bit modes makes `IDirectDrawPalette::SetEntries` return `E_FAIL` when the entries are the same as those of the previous call, on a palette that is set on a surface. `GetEntries` then shows that the palette holds exactly those colors. Any change, even of `peFlags` alone, succeeds. The game sends its palette twice while a race starts, in `FUN_00447D10` and in `FUN_004C04B0`, so the second call failed, and the game's wrapper around `SetEntries`, `FUN_004C9E70`, stops on any error.

Not the cause: the palette flags, which surfaces the palette is set on, the resolution, an existing Direct3D device, the time between the calls.

### The fix

- At `0x004C9EF7` the wrapper's call to `SetEntries` goes to `palette_set_entries`. That makes the same call. When it returns `E_FAIL`, it reads the entries back with `GetEntries`, and if the red, green and blue of each one match, it returns 0. Any other error, or a real difference, goes back to the game as before. This 6-byte call is the third part of the added code.
- The 8-bit entries of the mode table keep the game's own sizes, see part 1. At the display's size the race stopped with "gfx_sky.cpp(102) : blitting error": in this mode the sky and the loading pictures are 2D images made for 640x480. Software rendering gains nothing from more pixels either.
- So the 4:3 reference width of parts 2 and 5 can no longer come from the display at startup. `display_depth` of part 10 now jumps to `depth_and_reference` in the second part, which also stores `(H × 4 + 1) / 3` from the current mode at `0x005B379C`, right before the game sets the display mode. For the 16-bit and 24-bit modes that is the same value as before.

The first part of the added code changed in 50 bytes for this part and part 17, all in place: the call and `MODE_COUNT` in `startup`, `display_depth` and the order of `mode_entries`. For part 8, `create_zbuffer` and `hal_failed` became jumps to the second part, padded to their old size. No routine moved, so the rows that call into it are the same as in v1.5.5.

### Measurements

- On that Windows 11 PC with the 3D card off: `set display mode 640x480x8`, the Ramp device created, no error in 240 seconds, and the race reached.
- The race there draws all 3D in black, while the sky and the HUD do show, with this patch and without it. That points to Microsoft's Ramp renderer on that Windows with this game's palette: with the entries marked read-only, as the game marks them, the 3D stays black, and with them marked free it came out gray and noisy. A 16-bit Z-buffer made no difference, and the transparency hooks of part 6 never switch on in this mode. This is left as it is. On Windows the 3D card off could instead be sent to the hardware path, by turning `RESOLUTION` 0 and 1 into 3 before the game's switch in `FUN_00447870` reads it; that wasn't built.
- Under Wine the 3D card off doesn't run with any version: the Ramp device isn't created, and the original with only the CD check removed, v1.5.5 and v1.5.6 all stop with "Unhandled exception!" at `0x004C1E25`, as in part 16.
- In the Windows 11 VM with the 3D card off, the original game stopped with "could set entries (undefined error condition)" too. the v1.5.6 build from before the Z-buffer retry set 640x480 at 8 bits, created the Ramp device and loaded the race without that error, three times out of three on a fresh start, also with the probe of part 17 switched off and on a 1920x1080 desktop. Once, right after a race that had been ended by force, DirectDraw offered that v1.5.6 run only 32-bit modes and it stopped with "could not set display mode"; that didn't happen again.
- In the Windows 98 SE VM with the Wine-based DirectX wrapper the original game crashes while it creates the Ramp device. v1.5.6 gets past that and stops with "Unhandled exception!" at the first Z-buffer clear. That VM can't run this mode either way.

### What this doesn't establish

- Whether Windows 10 refuses unchanged entries too. Where `SetEntries` succeeds, nothing changes.
- The size of the countdown digits in this mode, which follows the reference width. It should be as in the original, at 640x480.
- When the Ramp device itself is refused, as under Wine, the race still stops with "Unhandled exception!": part 16 covers only the hardware and RGB devices.

## Patch part 19: the T key

During a race the T key makes the player's racer say a remark for passing someone. Playing as Barbarally it did nothing, with the original `spel.dat` and with every version of this patch up to v1.5.7.

### Why

The key is read in `FUN_0044EA60`: while a race runs, `CM_KEYB_T` on `Keyboard0` calls `FUN_0041BE70`, the radio at `0x005D3118`, with event 9. When the radio is idle, that takes the list at `radio + 0xEC + car × 16`, with the car from `[PLAYER] CAR` in `game.ini` at `0x006FBA5C`, and sets state `0x15`. The radio's tick `FUN_0041C150` then plays the next entry of that list and waits in state `0x16` until it ends. An empty list resets the radio at once, without a sound or a message.

A list is 16 bytes: how many entries it can hold, how many it has, the current one, and a pointer to the entries. The radio has three groups of 7: for collisions at `+0x7C` (samples `CCOnn_mm.WAV`), for passing at `+0xEC` (`CPAnn_mm.WAV`) and for being passed at `+0x15C` (`CBPnn_mm.WAV`), with `nn` the racer and `mm` a number. `FUN_0041BDE0` fills them when a race loads. For each racer and each group it counts `mm` up from 0, and `FUN_0041B690` (collisions) or `FUN_0041B9D0` (passing and being passed) adds the sample with that number when `FUN_004C64D0` finds its file. The loop for passing:

```text
0041be2a  33 ff           xor edi, edi
0041be2c  83 ff 10        cmp edi, 0x10
0041be2f  7d 11           jge 0x0041be42
0041be31  6a 01           push 1                  ; passing
0041be33  57              push edi                ; number
0041be34  56              push esi                ; racer
0041be35  8b cb           mov ecx, ebx            ; radio
0041be37  e8 94 fb ff ff  call 0x0041b9d0         ; 0 when added, -1 when there is no such sample
0041be3c  47              inc edi
0041be3d  83 f8 ff        cmp eax, -1
0041be40  75 ea           jne 0x0041be2c          ; stops at the first number without a sample
```

The samples in `rcs.img` don't all count from 00 without gaps:

| Racer | `CPA` samples | Found by the loop |
|---|---|---|
| 0, Edgar | 00 01 02 03 04 | 5 |
| 1, Tommy | 00 01 04 05 | 2 |
| 2, James | 00 03 04 07 | 1 |
| 3, Kat | 00 01 02 03 04 05 | 6 |
| 4, Barbarally | 03 04 05 | 0 |
| 5 and 6 | none | 0 |

So Barbarally's list was empty. All 22 of these samples are also lines of the communicator in `communi.ini`, which loads them by name and was never affected.

A second cause leaves the list out altogether. `FUN_0041BDE0` runs for the racers 0 to `NrOpponents` (`0x005D2AB0`, 4 from `intel.ini`). For the chase stages the menu writes `OPPONENTS=0` in `game.ini`, and `FUN_0042DE60` then sets that count to 0 before the radio is set up. There only racer 0 got lists, and T was silent for the other four.

### The fix

- At `0x0041BE40` (file `0x01BE40`) `75 EA` becomes `EB EA`: the jump back is unconditional, and the loop ends at its own limit of 16 numbers, which is also what a list holds. A missing sample costs one look in the archive's index and one failed `fopen`; `FUN_0041B9D0` cleans up after itself and reports nothing. Lists without gaps come out as before, in the same order.
- At `0x0041B60F` the call of `FUN_0041BDE0` in the radio's setup `FUN_0041B220` goes to `passing_voices`, in the second part of the added code. That calls `FUN_0041BDE0`, and when the player's car is below 7 and above `NrOpponents`, makes the player's passing list the way the loop does: `FUN_0041C660` for 16 entries, then `FUN_0041B9D0` for the numbers 0 to 15. It then writes one line with the seven counts to `debug.txt`: `COPRADIO: passing remarks of racers 0 to 6: 5 4 4 6 3 0 0`.

Left as they are:

- The collision and being-passed lists are cut short by the same test. The events that would play them, 6 and 8, are raised nowhere in the game, and neither is 7, an opponent's passing remark. So the collision lists are never played, and the being-passed lists only in the way of the next point.
- Event 9 doesn't check the car number. `game.ini` may hold a car from 0 to 10, and for 7 to 10 the T key would take the being-passed list of racers 0 to 3 for its own; those hold 0, 5, 0 and 1 samples behind their gap test. This is from the code only: with the files of version 1.01 a race with one of those cars stops while it loads, because `car_snd.ini` has no `GearA` sound for their car types. Davilex's car update adds car 7, the truck; its T key then takes Edgar's being-passed list, which is empty, so it stays silent. Unchanged.
- While a remark plays, the radio takes no other event, so a police megaphone line or the voice of a communicator message that starts in that second or two is skipped; the message's text still shows. That was already so for Edgar, Tommy, James and Kat, and now holds for Barbarally too.
- Cars 5 and 6 have no samples and stay silent.
- The game's sound system holds 450 types. A normal race had 385 after loading and now has 393, the 8 added remarks.

### Measurements

Under Wine 11.20 with software rendering, a race on the first stage with `car=4` in `game.ini`, a tool that presses T every 2.6 seconds and one that reads the radio's memory. "Before" is v1.5.7, whose code is the original's in all of this; the original `spel.dat` itself doesn't reach a race under Wine.

| | v1.5.7 | v1.5.8 |
|---|---|---|
| Passing remarks of racers 0 to 4 | 5, 2, 1, 6, 0 | 5, 4, 4, 6, 3 |
| Radio after T | state `0x15`, then 0 after 20 to 26 ms, 8 times out of 8 | `0x15`, `0x16` with a sample, then 0 |
| Samples played | none | three in turn, for 1.47, 1.18 and 2.05 s |
| Sound types | 385 of 450 | 393 of 450 |

The three times match the lengths of `cpa04_03.wav`, `cpa04_04.wav` and `cpa04_05.wav`: 1.46, 1.16 and 2.04 s.

The same race with `Opponents=0`:

| | v1.5.7 | v1.5.8 |
|---|---|---|
| Passing remarks, `car=4` | 5, 0, 0, 0, 0 | 5, 0, 0, 0, 3 |
| Radio after T, `car=4` | back to 0 at once | plays a sample |
| Passing remarks, `car=0` | | 5, 0, 0, 0, 0 |

Other cars in v1.5.8:

- `car=1`, Tommy: T plays his samples in turn, the first for 2.04 s.
- `car=5`: the counts stay 5, 4, 4, 6, 3, 0, 0, and T resets the radio at once, as before.
- `car=6` with `Opponents=0`: 5, 0, 0, 0, 0, 0, 0, and T resets the radio at once. Here `passing_voices` made an empty list for car 6.
- `car=8` set by hand in `game.ini` stops while the race loads, with "No sound type name found for GearA sound" in `debug.txt`, in v1.5.7 and v1.5.8 alike, before the radio is set up. The cars 7, 9 and 10 were not run.

### What this doesn't establish

- That the remarks are heard: nobody listened to these runs. The radio waits for as long as each sample lasts, which shows that the sound system played them.
- The original `spel.dat` at run time. Its code and data say the same as the v1.5.7 run shows.
- A real chase stage, 1, 3 or 4: the case without opponents was made with `Opponents=0` on the first stage.
- Real Windows: tested under Wine only.

## Patch part 20: the truck's section log

Found in the web port of the game (`A2-Racer-4` 1.3.4), where a player's Quick Race with the truck on the Country etappe ended with `Value out of range`. The fault is in the original `spel.dat`.

### Cause

The end of `FUN_004128A0` logs the player once per twentieth of the race:

```text
00412beb  call __ftol                     ; section, from the distance driven
00412bf0  mov  esi, eax
00412bf2  mov  eax, [0x6fba5c]            ; the player's car
00412bf7  lea  edx, [eax+eax*4]
00412bfa  lea  eax, [esi+edx*4]           ; car * 20 + section
00412bfd  cmp  dword [eax*4+0x5d2cb0], -1
00412c05  jne  0x412c3f
00412c07  mov  ecx, [0x6fbaa4]            ; position
00412c13  mov  [eax*4+0x5d2cb0], ecx
...                                       ; FUN_00426F60, FUN_00425300: the damage
00412c38  mov  [edx*4+0x5d2ee0], eax
```

- Both tables hold 7 racers of 20 sections: positions at `0x5D2CB0`, damage at `0x5D2EE0`, which ends at `0x5D3110`. No bound is checked.
- With Davilex's car update the player's car can be 7, the truck. Its index is 140 and up, so its position lands in racer 0's damage entries, and its damage at `0x5D3110` and up.
- The police radio's object starts at `0x5D3118` (part 19). Its first fields are sample lists of the form capacity, count, current entry, pointer; in the test run the first holds 8, 0, a number and a pointer. Sections 2 to 19 of the truck's damage are written over the object's first `0x48` bytes. The racers' lists of part 19, from `+0x7C`, are not reached.
- A radio event that then reads such a list takes a damage value for a count, an entry or a pointer. In the web port that is the game's own error `Value out of range`; on Windows it can also be an access violation. Inferred from the code: which of the two, and when, was not measured on Windows.

### The change

At `0x00412BFA`, 69 bytes, the same instructions with the index kept in `esi`, which the calls preserve. That saves the second calculation and leaves room for the bound:

```text
00412bfa  lea  esi, [esi+edx*4]
00412bfd  cmp  esi, 140
00412c03  jae  0x412c3f                   ; not one of the 7 racers: no entry
00412c05  cmp  dword [esi*4+0x5d2cb0], -1
00412c0d  jne  0x412c3f
00412c0f  mov  ecx, [0x6fbaa4]
00412c15  mov  edx, [0x6fba58]
00412c1b  mov  [esi*4+0x5d2cb0], ecx
00412c22  push edx
00412c23  mov  ecx, 0x5d3460
00412c28  call 0x426f60
00412c2d  mov  ecx, eax
00412c2f  call 0x425300
00412c34  mov  [esi*4+0x5d2ee0], eax
00412c3b  nop (4)
```

The compare is unsigned, so a negative index is left out too. No added code. The web port has the same bytes. Only the developers' `GAMEPLAY.TXT` report reads the log, so the truck is simply missing from a report that players don't get.

### Tested

Wine 11.20 with software rendering, a copy of the game with the car update's files, `car=7` and `etappe=9` (Country) in `game.ini`, gas held by a key tool, and `memwatch` on the memory around the end of the log:

| | v1.5.8 | v1.5.9 |
|---|---|---|
| `0x5D2EE4`, `0x5D2EE8`: racer 0's damage, sections 1 and 2 | `-1` to 0 at 1.3 s and 61.8 s | stay `-1` |
| `0x5D3114`: behind the log | 0 to `0x80` at 61.8 s | stays 0 |
| `0x5D3118`: the radio's first field | 8 to `0xC7` at 70.1 s | stays 8 |
| `0x5D311C` | 0 to `0xC7` at 87.0 s | stays 0 |

Both runs lasted 190 s and the truck drove in both, with damage on its meter in the v1.5.9 run.

### What this doesn't establish

- The crash on Windows or under Wine: no police chase was run after the overwrite. The web port's check, `tools/check-truck-log.mjs` there, shows the error on the same game code before the change and none after.
- Real Windows: tested under Wine only.
- Cars 8 to 10 can't be chosen and don't load (part 19); the bound covers them as well.

## Patch part 21: cars on a fixed path

Reported as [issue 5](https://github.com/NostalgiaRealm/A2-Racer-4-Fixes/issues/5): on the highway stage, past the announced road block, two police cars should jump off two ramps towards the player. One falls over beside its ramp and the other never reaches its ramp. The report took it for physics that need a moment to settle at a high frame rate. It is the original game's own behaviour, at any frame rate.

### The cars

A stage's `.pth` file holds its fixed paths: a trigger section, a type, a speed as a time, and two or more points. The game puts a car on the first point of each path while the race loads. The car drops onto the road, comes to rest and its body goes to sleep in the physics engine. When the player enters the trigger section, `FUN_00465D00` gives the car the callback `FUN_004161D0`, which drives it:

- the point to drive to is `0x709F24 + (point + path × 0x34) × 0x10`; within 30 units the next point is taken;
- steering is the angle between the car's nose and the direction to that point;
- gas goes up by 100 per second below the path's speed; above it the gas goes to 0 and the brake up by 200 per second;
- then `FUN_00415E40`, called at `0x00416568`, turns that into pushes, when the car is upright (`up.y` above 0.9): a thrust along the nose and a small sideways push for the steering, both through the car's force controller, a push at one rear corner against the car's sideways speed, and a push down by the speed.

These cars are plain boxes with a flat bottom, not wheeled cars. On the highway stage (`etappe8.pth`), paths 6 and 7 are the two ramp cars, both triggered at section 320, with two points each: the start, and a point 10 units above the top of the ramp.

### What goes wrong

Read from the running game with `tools/carlog.c`, at a 60 FPS limit:

- **The car of path 7.** While it settled after loading it turned 6° away from its path. When the trigger wakes it up, the steering pushes it sideways, and a body that has just woken up slides: in the first frame it has a sideways speed of 0.17 to 0.19 and no speed forward. The push at the rear corner works against that slide and turns the nose into it. The nose now points further from the point, the steering answers with more, and so on: in 0.75 s the sideways speed grows from 0.19 to 2.1 and the nose turns from 18° to 33°. The car leaves its path, climbs the bank and ends on its side 55 to 95 units from where it started, some 180 or more short of its ramp.
- **The car of path 6.** It starts nearly straight and reaches the foot of its ramp at its path speed, 21.9. At full gas these cars drive with the nose 9° to 13° up, because the thrust acts below the centre of mass. This one reaches its speed some 80 units before the ramp, the gas drops to 0, and the nose comes down to 0° to 2°. The front edge of the flat bottom then catches the foot of the ramp: the speed goes from 20 to 3 within a tenth of a second and the car goes over its nose, onto its roof beside the ramp. In runs where the nose was still 4° to 6° up it lost a quarter to half of its speed and still climbed; at 10° it lost none.

Neither is caused by the frame rate or by this patch:

| Build | Path 6 car | Path 7 car |
|---|---|---|
| v1.5.9, 30 FPS limit | stops at the foot, goes over | leaves its path |
| v1.5.9, 60 FPS limit | stops at the foot, goes over | leaves its path |
| v1.5.9, 240 FPS limit | stops at the foot, goes over | leaves its path |
| v1.5.9 with the physics of parts 9, 11 and 12 put back to the original's, 60 FPS limit | stops at the foot, goes over | leaves its path |

The same happened with the physics engine's precision forced to 53 and to 24 bits, and with the cars out of the player's sight. Triggered while still dropping, before the body sleeps, the path 7 car doesn't slide.

### The fix

The call at `0x00416568` goes to `path_guide`, in the second part of the added code, which ends by jumping to `FUN_00415E40`. For an upright car that still has a point to drive to, more than 1 unit away:

1. **Stay on the line.** It takes the part of the car's speed that runs across the line to the next point and pushes against it at the middle of the car, by the frame's share of part 9 (all of it per 1/25 s). A push there turns nothing. With `d` the horizontal direction to the point and `v` the speed: push = −mass × (v<sub>z</sub>d<sub>x</sub> − v<sub>x</sub>d<sub>z</sub>) / |d|² × (−d<sub>z</sub>, 0, d<sub>x</sub>).
2. **Nose up before a climb.** While the next point lies more than 20 units (2 m) above the car, the car drives 10 or faster with its gas under 50 (since v1.5.11, see below), and the nose is lower than 0.2 (11.5°), it pushes up at 15 units ahead of the middle and down by the same amount 15 units behind it: mass × 40 × (0.2 − the nose's height per unit of length), by the frame's share, of which the game's push routine `FUN_004A9830` applies a tenth. On the ramp the nose is above that and nothing is pushed. A path on level ground never gets this push.

This applies to every car that `FUN_004161D0` drives, on every stage. Traffic in the lanes, the police that chase the player and the opponents are driven by other code and are not changed.

### Measurements

Wine 11.20 with software rendering, 1024x768, highway stage with `startchunk=338`, which puts the player just before the two ramps, and a copy of `etappe8.pth` that triggers paths 6 and 7 one section further on, so the cars have come to rest first. `carlog` reads both cars every 20 ms. The top of the ramps is at height 188.

| | v1.5.9, 3 runs | v1.5.10, 7 runs |
|---|---|---|
| Path 6 car at the foot of its ramp | 22 to 1–4 | 20 to 22, keeps it |
| Path 6 car passes the top of its ramp | 0 of 3 | 7 of 7, highest point 192 to 196 |
| Path 7 car reaches its ramp | 0 of 3 | 7 of 7 |
| Path 7 car passes the top of its ramp | 0 of 3 | 7 of 7, highest point 194 to 207 |

The runs were at limits of 30 (2), 60 (2) and 240 (1) FPS with the new code in a v1.5.9 test copy, and 2 with the `spel.dat` that the v1.5.10 patcher writes, at its own limit of 240.

Another car of the same stage, path 5 with three points on level ground, at a 60 FPS limit: in v1.5.9 it ends 30 units beside the last point of its path with the steering still turned far, in v1.5.10 4.5 units from it with the steering near 0. It stops 4.1 s after the trigger in both.

### Corrected in v1.5.11: the ramps of the second stage

The web port's session ran all fixed paths of all stages in its headless race and found that v1.5.10 made cars on the second stage (`etappe1.pth`) go over that didn't before. Under Wine, at a 60 FPS limit, with the player driving into the trigger sections from `startchunk=50` and `162`:

| | Without part 21 | v1.5.10 | v1.5.11 |
|---|---|---|---|
| Path 0 car, on its wheels at the end | 2 of 2 | 0 of 2 | 2 of 2 |
| Path 2 car, on its wheels at the end | 2 of 2 | 1 of 2, both went over on the way | 1 of 2 |
| Path 6 car, on its wheels at the end | 1 of 2 | 1 of 2, both went over on the way | 1 of 2 |
| Height a car gains while it still stands | 0 | 8 to 12 units | 0 |

These cars start 60 to 280 units from a ramp whose top is 30 or more above them, so the nose push of step 2 worked from the moment they were triggered. It lifted a standing car 8 to 12 units off the road, and it kept pushing during the run-up at full gas, where the thrust already holds the nose up. The push was made for one case: a car that holds its speed on the level before a ramp, with the gas off and the nose down. So it now needs a speed of 10 or more (`path_roll`) and the gas under 50. The gas of a car that holds its speed goes to 0 and creeps up from there, a car that is still getting up to speed has it at 100.

Two narrower tries failed: with only the gas under 0 the highway's path 6 car stopped at the foot of its ramp again, 4 of 4, because its gas isn't 0 for long; with only the speed the path 0 and path 6 cars of the second stage went over in 4 of 4, pushed during their run-up.

The highway stage with v1.5.11, 4 runs: both cars reach the end of their path and pass the top of their ramp in 4 of 4, highest point 199 to 206 and 200 to 206.

The web port's session ran the same rule in a copy of the port, which runs the game's code as WebAssembly: 60 ticks per second, the paths started by hand, no player near. Cars that went over or never got to the end of their path, of 20 start moments, without part 21, with the v1.5.10 rule and with this one:

| Car | Without part 21 | v1.5.10 rule | v1.5.11 rule |
|---|---|---|---|
| Second stage, path 0 | 4 | 14 | 1 |
| Second stage, path 2 | 0 | 20 | 1 |
| Second stage, path 6 | 0 | 20 | 7 |
| Second stage, path 15 | 4 | 8 | 1 |
| Second stage, path 21 | 14 | 14 | 17 |
| Highway, path 6 | 20 | 4 | 5 |
| Highway, path 7, landings included | 10 | 11 | 13 |

Over all stages with paths, 650 cars: never at the end of their path 71, 23 and 19; over on the path 53, 31 and 27; over after the end 36, 68 and 44. Two cars are still worse off than without part 21: path 6 of the second stage (7 of 20 against 0), and path 2 of the third stage (7 of 10 against 0 with either rule), which the push towards the line sends into something 25 units past its last point.

### What this doesn't establish

- Under Wine the second stage has two runs per car and version, which is too few for rates: read that table as "the rearing up is gone", not as more. The rates come from the port, whose cars were started by hand and not by a player driving into their section. The other stages weren't run under Wine.
- Real Windows: tested under Wine only. Whether a body that wakes up slides the same way there wasn't measured. The web port, which runs the same game code as WebAssembly, doesn't show that slide in its headless test; why is unknown.
- How the cars land. After the jump, 10 of the 14 cars came to rest on their wheels and the others on their side or roof. That part is left to the physics.
- The other stages: only the highway stage was run. The other paths were read from the `.pth` files, not driven.
- Traffic that falls over, which the report also mentions in general: that is [part 22](#patch-part-22-traffic-that-trips-over-the-road).
- What the developers saw in 2000. The original at 25 FPS on Windows 98 wasn't run; the web port's test with the original pushes at 20, 25, 30 and 60 steps per second has each car fail at some of those rates and pass at others.

## Patch part 22: traffic that trips over the road

[Issue 5](https://github.com/NostalgiaRealm/A2-Racer-4-Fixes/issues/5) also said, in general, that traffic ends up fallen over, and took it for physics that need a moment to settle at a high frame rate. The author has seen it too, most of all on the Bodensee stage: a car of the normal traffic on its side or roof on a straight road, with nothing near it.

### Traffic and the road

- **Traffic** (callback `FUN_00421F50`) has no wheels. Its body is one convex shape around all points of its model (`FUN_004A79D0`, `FUN_004A9130`), which slides over the road on its lowest corners. `FUN_00428950` pushes it along on every frame, while the car is upright (`up.y` of 0.9 or more). Nothing puts a fallen car back: the checks and resets of parts 11 and 12 are for the player, the opponents and the police, and the game only gives a traffic slot a new place once its car is out of sight.
- **The road.** `FUN_004ABA30` builds one fixed body per section from the `.rmp` file: the road, the land beside it and the rails, two triangles per polygon. Every triangle goes to the physics engine (Ipion) as a part of its own, a flat plate with two sides and nothing next to it.

### What goes wrong

Measured on Bodensee with the player standing still at the start and traffic driving by itself, read from the game's memory on every physics step with `tools/carlog.c`.

A car that drives alone, hundreds of units from the player and from any other car, gets a jolt in **one physics step**: it loses 3 to 5 of its speed along its nose (of 17 to 22) and gets 2 to 2.8 upwards. It then rolls at some 3.6 rad/s and turns, the steering of its driver goes to its limit, and within 0.3 to 0.5 s it is either back on the road or over. Once `up.y` is under 0.9 the pushes stop and it stays where it is. Jolts come back at the same spots, and the road there is flat: triangles in one plane whose corners match exactly, with no rail within 40 units.

Recorded inside the engine, at the point where it has worked out a contact (`0x00505F33` in `FUN_00505CC0`), a car on the road has three or four contacts of the kind *corner on a triangle*, each with the direction straight up and a gap of 0.010 to 0.020 (the engine's unit is 10 of the game's). In the step of a jolt one more contact appears, of the kind ***corner against an edge***, at a gap of 0.0107, with the same road triangles around it:

| Contact | Direction (x, up, z) | Gap |
|---|---|---|
| corner on a triangle, 4 of them | 0.00, 1.00, 0.00 | 0.010 to 0.021 |
| corner against an edge, new in this step | −0.21, 0.96, 0.16, and −0.39, 0.88, 0.29 when worked out again in the same step | 0.0107, then 0.0161 |

For a corner against an edge (`FUN_005055C0`) the engine takes the direction from the edge's line to the corner. The corner is on its way from one triangle to the next, in the same plane, a hair above it. To the engine that next triangle is a loose plate, so the nearest part of it is its edge, and the car's corner runs into that edge from the side. The contacts that were recorded around jolts had a direction 53° to 67° off vertical, pointing back along the car's nose for 0.80 to 0.92 of their length. The car is stopped by an edge that isn't there.

A corner against an edge is rare next to the other kinds, which is why most cars pass most seams. Two more kinds of jolt showed up that are no fault: a real fold in the road (section 325 of Bodensee, where a corner of the road lies 12 units lower than its neighbours) and a car that cuts a bend and touches the steep land beside it (sections 65 and 346).

It is not the frame rate, and not this patch. Twelve races of two minutes each, with different start sections:

| Build | Car-seconds | Jolts | Per 1000 car-seconds | Cars that fell over |
|---|---|---|---|---|
| v1.5.10, 240 FPS limit | 3337 | 25 | 7.5 | 1 of 97 |
| v1.5.10, 30 FPS limit | 4891 | 40 | 8.2 | 8 of 145 |
| v1.5.10 at 30 FPS with the pushes and contact code of parts 9, 11, 12 and 21 put back to the original's | 5307 | 57 | 10.7 | 12 of 164 |

A jolt here is a lone car that loses 3.5 or more of its speed within two samples of 50 ms.

### The fix

At `0x00505F33` all four kinds of contact come together, with the direction and the place worked out. The two instructions there (`8B 4D 08`, `D9 81 A0 00 00 00`) become a jump to `seam_normal`, in the second part of the added code, which runs them at its end and goes on at `0x00505F3C`.

For a contact where the first body touches with a corner (byte `+0x16` of the contact is 0), the second with an edge (byte `+0x2A` is 1), and the second body can't move (bits `0x0C` of the first byte of its core), it:

1. gets the three corners of the triangle that the edge belongs to, in the world, with the engine's own `FUN_0050A110`, and from them the direction straight out of that triangle;
2. leaves the contact as it is when that triangle is steeper than 45° (the up or down part of its direction is under 0.7, `seam_floor`): a wall, a steep bank, or the riser of a step;
3. leaves it as it is too when the corner is under the plane of that triangle: then the edge sticks up in front of the corner, and is a real one;
4. otherwise puts that direction in place of the direction from the edge, pointing down, as for a body that lies on the triangle. The engine's directions run from the first body to the second and its y axis points down;
5. takes the part along that direction out of the first friction direction. The engine brings that back to length 1 right after, and makes the second one from the two.

The gap stays the distance to the edge. The engine drops a contact at a gap of 0.045, so this changes nothing further than 4.5 mm from a triangle. Contacts between two bodies that both move, and the other kinds of contact, are untouched. It holds for every body: traffic, police, opponents, the player's body and loose objects. Wheels are balls to the engine and never come here with a corner.

Simpler versions were tried first in the running game and dropped:

- **Every triangle, on the side of the body's centre.** Jolts went from 7.5 to 1.1 per 1000 car-seconds, but it made new falls. Section 374 of Bodensee has a step of 2 units in the road with an upright sliver of a triangle as its riser: a car's flat bottom rides up over the top edge of that sliver, and with the sliver's own direction that edge became a wall. And a car placed across the seam of sections 107 and 108 stood still for 3 s at full gas and then sank through the road.
- **The side of the body's centre** also fails at a crest. Where a flat stretch ends in a drop of 20° (section 399 to 400), the centre of a car that comes to the edge is below the plane of the triangle that goes down, so the contact pointed up: the car went from 17.5 to 3.6 in one step.
- **Ground triangles only, without the check of step 3.** Jolts 2.4 and 1.9 per 1000 car-seconds at 240 and 30 FPS. Not shown to be wrong by a measurement: the check was added by reasoning. At the seam of sections 399 and 400 an edge of the land lies 0.3 to 0.7 units above the road, and cars run into it hard, in v1.5.10 as well. Without the check a corner that comes to such an edge from below would slip under that triangle.

### Measurements

Wine 11.20 with software rendering, 1024x768, Bodensee, the player standing still, the same twelve start sections as above.

| Build | Car-seconds | Jolts | Per 1000 car-seconds | Cars that fell over |
|---|---|---|---|---|
| v1.5.10, 240 FPS limit | 3337 | 25 | 7.5 | 1 of 97 |
| v1.5.11, 240 FPS limit | 5149 | 14 | 2.7 | 4 of 161 |
| v1.5.10, 30 FPS limit | 4891 | 40 | 8.2 | 8 of 145 |
| v1.5.11, 30 FPS limit | 5114 | 7 | 1.4 | 3 of 166 |

In v1.5.10 the jolts of these 24 races, and of 24 more of 75 s, were spread over some 60 sections of the stage. In v1.5.11 the 21 that are left are at 14 sections, and each one that was looked at has a cause in the level itself:

- sections 345 and 346, 8 of the 21: cars cut the bend and touch the steep land on the inside;
- section 325: the fold in the road;
- sections 374 and 375: a step of 2 units in the road;
- a crest where the road goes from 5° up to 11° down (sections 406 to 405), where a car lost 12 of its speed in one step with only upright contacts in the recording;
- once a loose object beside the road, and once the player's car.

**Cars still fall over.** The jolts went down to a quarter, the cars that fell by less: 9 of 242 in v1.5.10 against 7 of 327 in v1.5.11, which is too few to be sure of. Of the 7, 2 fell at the bank of section 346, 1 at the step of section 374, 1 against the player, 2 on the flat stretch of sections 427 and 438 where the cause wasn't found, and 1 was put by the game on a spot in section 360 from where it steers off the road within 3 s; the same happens at a spot in section 410, in v1.5.10 as well.

The flat stretch was run again to see whether the new code causes those falls. It doesn't: from start section 390 a car spins out there some 33 to 38 s into the race in about half of the races, 5 cars in 2323 car-seconds in v1.5.10 and 5 in 1313 in v1.5.11. Why wasn't looked into.

These numbers are from a test copy with the code of this part as released; the file that the v1.5.11 patcher writes differs from it only in part 21, and gave 2 jolts in 1323 car-seconds (1.5 per 1000) in four more races.

The recording with every contact per physics step was repeated with the new code, four races of 150 s around section 400: two hard hits, the crest and the loose object above, and no jolt at a flat seam.

### What this doesn't establish

- Real Windows: tested under Wine only.
- The player driving through the traffic. Two races with the gas held down gave nothing to compare: a blind driver crashes in both versions. The other stages weren't run for this part.
- The original game at 25 FPS on Windows 98 wasn't run. The row with the original pushes still has this patch's clock.
- Cars can still fall over, as the measurements show. This takes away the jolts at flat seams and at crests and dips where the corner is above the next triangle, nothing else. A car that does fall still stays there until it is out of sight.
- Crests. A corner that comes to a triangle that drops away is under that triangle's plane until it is past the edge, so the contact is left as it was there. A drop of a few degrees is covered within a few millimetres of the edge, a sharp crest is not.
- Why a jolt is that strong. About half of the jolts in v1.5.10 had no tilted contact in the recording at all. Most of those are gone as well, so they come from the same contact, but the step in which the engine turns it into that much speed wasn't traced.


## Patch part 23: supersampling

Optional, since v1.6.0: the patcher asks and writes `2` at `0x175FF8`. With 0 there the game runs as before, through a few extra instructions per frame.

### Why not MSAA

The race is a DirectX 5 program: it makes its 3D device with `IDirect3D2::CreateDevice` (`FUN_004BBC50`) and uses `IDirect3DDevice2`. DirectX 5 has no call to ask for multisampling. DirectX 6 added a hint on the render target (`DDSCAPS2_HINTANTIALIASING`) and a render state: Windows 10, Wine and D7VK don't offer the hint, and with both set the edges stayed hard on all three (`tools/d3dprobe`, parts A and C). What a DirectX 5 game can do is draw larger than the screen and scale down.

### What the game does

`FUN_004C55C0` sets the display mode from the current-mode entry (`0x005B3798`, `0x005B379C`), and `FUN_004C4FA0` then makes the screen with one back buffer and gets that back buffer with `GetAttachedSurface` into `0x007408B0`. Everything the race draws goes to the surface at `0x007408B0`: the Z-buffer is attached to it, the 3D device is made on it, and the HUD is drawn on it. `FUN_004C41E0` shows it with `Flip`.

### The fix

The game is told that the screen is twice as wide and twice as high as the display mode. Four hooks keep the two apart:

| Routine | Where | What it does |
|---|---|---|
| `supersample_size` | `startup`, in place of its call of `choose_resolution` | Keeps the size `choose_resolution` gave as the display mode. With a level of 2, no `ddraw.dll` in the game's folder and a render target of twice that size accepted by `probe` (part 17), the doubled size goes into the mode table. |
| `supersample_mode` | `0x004C58BB`, the call of `SetDisplayMode` | Passes the kept size instead of the game's. In the 8-bit mode, which has its own 640x480 (part 18), it passes the game's and turns supersampling off. |
| `supersample_surface` | `0x004C5206`, the call of `GetAttachedSurface` | Keeps the real back buffer at `0x00751FD0`, and gives the game a surface of the doubled size in its place, made by the game's own `FUN_004C4B00` as an off-screen 3D surface in video memory. |
| `supersample_flip` | `0x004C429F`, the call of `Flip` | First copies the large surface onto the real back buffer with `Blt`, whole to whole. |

`local_ddraw` compares the folder of the loaded `ddraw.dll` with the folder of the game. A `ddraw.dll` there is a replacement (D7VK, dgVoodoo, DxWrapper) that draws the picture its own way. Through D7VK the scaled copy came out as a second, half-size picture in the corner, so with one of those supersampling stays off.

This code is the fourth part of the added code. It sits in `FUN_004518E0`, file offset `0x0518E0`, 1081 bytes of a function that nothing calls: no call or jump anywhere in the file leads into it, and no pointer to it exists. 323 bytes of it are used.

### Measurements

Plain Wine 11.23 with software OpenGL, a 1024x768 display, so drawn at 2048x1536. The start of the first stage, standing still, with files made by the patcher. The mean difference between neighbouring pixels:

| Part of the picture | Off | Supersampling |
|---|---|---|
| Road in the distance | 4.03 | 3.37 |
| Pavement on the left | 6.17 | 5.49 |
| Building on the right | 11.00 | 10.02 |

The layout is the same, HUD included, and the edges of the roofs are smooth. With D7VK's `ddraw.dll` in the folder the numbers are those of D7VK without the patch's supersampling (4.63 for the road in both).

`tools/d3dprobe` copies a board of black and white pixels to half the size the same way: under Wine and on Windows 10 all 1024 pixels come out grey, so both blend the four pixels into one.

On the author's Windows 10 laptop supersampling works in the race. No measurements were taken there.

### Anisotropic filtering, left out

A second option was built for v1.6.0 and removed before the release: the game made a DirectX 6 device (`IDirect3D3::CreateDevice`), used it through `IDirect3DDevice2`, and set `D3DTSS_MAXANISOTROPY` and `D3DTSS_MINFILTER` on stage 0 after the game's own filter states. Under Wine that took the grain off the road in the distance. On the Windows 10 laptop it did nothing at 16x, although the probe there read the setting back as set. Why was not looked into.

### What this doesn't establish

- Windows beyond that one laptop: other versions, other graphics cards, and the speed.
- The 8-bit mode, which doesn't run under Wine in any version (part 18): that supersampling stays off there was not seen.
- Other replacements than D7VK. dgVoodoo and DxWrapper weren't run; the check is for any `ddraw.dll` in the game's folder.
- Under Wine, more than a start and 12 seconds of driving on the first stage. The finish screens and the pause menu weren't looked at.

## Patch part 24: the communicator

From [issue 3](https://github.com/NostalgiaRealm/A2-Racer-4-Fixes/issues/3): a screenshot of a race on Windows 11 with the police car on the second stage, where the communicator shows a message and the sender's health bar, and the photo window shows only its glass.

### How the photo is shown

The communicator (`[0x71278C]`) is updated once per frame by `FUN_0048ABE0`, which calls `FUN_0048A230` for the messages.

| Field | Meaning |
|---|---|
| `+0x34` | panel: 2 on screen, 3 away, `0x1000003` sliding in (1.2 s), `0x1000002` sliding away (3 s) |
| `+0x218` | the photo waits for the panel |
| `+0x238` | the health bar is shown |
| `+0x250` | photo element of the current message, 0 if none |
| `+0x2C4`, `+0x2C8` | current message and the time it ends |
| `+0x2D0`, `+0x360` | queue of 12-byte entries (message, last moment to show it, car), and its count |

When the current message has ended, `FUN_0048A230` asks `FUN_0048A010` for the next one. With a message it hides the old photo, stores the new one in `+0x250`, writes the text and sets `+0x218`. Then, in the same call or a later one: `if (+0x218 && +0x34 == 2)` it shows the photo, plays the voice and clears `+0x218`. So the photo is shown **once per message**.

The photos are not children of the panel's group (`Parent = Screen` in `overlayN.ini`), so nothing that shows the panel shows them.

Every write to the visible flag of the photo, found by reading every use of `+0x250` and of the photo each sender holds (`FUN_0049D230`):

| Where | What |
|---|---|
| `0x48A35E` | hides the old photo when a message is taken |
| `0x48A6E6` | no message: hides it and clears `+0x250` |
| `0x48A701` block | the one place that shows it |
| `0x48AD5A` | hides it while the dashboard is off, see below |
| `0x48EFE5` (`FUN_0048EF80`) | hides it on the finish table and at start-up |
| `0x48FEEA` (`FUN_0048FC90`) | dead: needs `+0x3C0`, which only the uncalled `FUN_0048FC70` sets |

### Fault 1: the dashboard key

The 5 key (`CM_KEYB_5`, `0x44D823` in `FUN_0044CF90`) steps `[0x712784]` from 0 to 1 and back. `FUN_0048ABE0` at `0x48AD2A`:

```text
if ([0x712784] == 1 && !([0x5AB3C0] & 0x100)) {     ; OVERLAYELEMENTS, 0 or 15 in game.ini
    panel->SetVisible(0);
    if (+0x250) photo->SetVisible(0);
} else {
    panel->SetVisible(1);                           ; every frame, with all its children
    if (!+0x238) hide the health bar                ; so the bar follows its flag every frame
    ...
}
```

After the second press the panel, the text and the health bar are back, and the photo stays hidden until the next message, because `+0x218` was cleared when it was first shown. The keys 1 to 4 and 6 to 0 choose the camera, so 5 is pressed by accident as well.

**Fix:** `mov al, [esi+0x238]` at `0x48AD68`, right after the panel is shown, is replaced with a call to `photo_back` in the second part, which shows the photo under the game's own conditions and then does the replaced instruction:

```nasm
photo_back:
    mov ecx, [esi+0x250]                ; the photo of the current message
    test ecx, ecx
    jz .out
    cmp byte [esi+0x218], 0             ; still waiting: the game shows it when the panel is in
    jne .out
    cmp dword [esi+0x34], 2             ; the panel is on screen
    jne .out
    push 1
    mov eax, [ecx]
    call [eax+0x20]                     ; SetVisible
.out:
    mov al, [esi+0x238]
    ret
```

It runs every frame, so it also brings the photo back after anything else that would only hide the element.

### Fault 2: a message while the panel slides away

`FUN_0048A010`, with `moveaway = true` and `moveawaytime = 0` in `communi.ini`:

```text
if (queue not empty) {
    if (+0x34 == 3) start the slide in, +0x34 = 0x1000003;
    return the first message;                       ; also while +0x34 == 0x1000002
}
if (+0x34 == 2) start the slide away, +0x34 = 0x1000002;     ; the frame after a message ended
return 0;
```

A message that arrives while the panel slides away is taken, and its text goes onto the moving panel. Its photo waits for state 2, which doesn't come: the slide ends in state 3, and `FUN_0048A010` is not called again while a message is current. The message stays current and out of sight for its whole time (11 s in `communi.ini`), its voice is never played, and other messages wait behind it.

**Fix:** the `jnz 0x48A0D8` for "queue not empty" at `0x48A021` now goes to `msg_wait` in the second part. While the panel slides away it leaves through the function's "no message" exit at `0x48A098`, so the message stays in the queue. At state 3 it is taken as before and slides in. A message may wait 10 s in the queue (`communi.ini`), the slide takes 3.

```nasm
msg_wait:
    cmp dword [esi+0x34], 0x1000002     ; the panel is sliding away
    mov eax, 0x48a098
    je .go
    mov eax, 0x48a0d8
.go:
    jmp eax
```

### Tested

Wine 11.23 with software rendering at 1024x768, `car=6` and `etappe=2` in `game.ini`, a screenshot per second, and `commsg` (in the project's tools), which writes one message into the queue and prints the fields above on every change. Times in ms from the first message.

Fault 1, one message, 5 pressed at 5.7 s and at 7.8 s:

| | v1.6.0 | v1.6.1 |
|---|---|---|
| message on screen, at 1.2 s | photo visible | photo visible |
| after the first press | hidden | hidden |
| after the second press, panel back | **hidden** until the message ended at 11.0 s | visible |

Fault 2, a second message 12.0 s after the first, which ended at 11.0 s:

| | v1.6.0 | v1.6.1 |
|---|---|---|
| second message taken | at 12.0 s, panel in `0x1000002` | at 14.0 s, panel in 3 |
| panel | away at 14.0 s, stays away | slides in, on screen at 15.2 s |
| photo | never shown | visible from 15.2 s |
| message ends | at 23.0 s, unseen | at 25.0 s, then the panel slides away |

The screenshots agree: in v1.6.0 the window is empty after the second press, and no second message appears.

### What this doesn't establish

- **What happened in the race of the issue.** Its screenshot (panel in place, text, health bar, no photo) is what fault 1 gives, and the list above holds every place that hides the photo, so in the game's own logic only the 5 key leads to it during a race. Whether that key was pressed there is not known. Fault 2 shows a text without a photo only for the moment the panel leaves, without a health bar.
- **The drawing side.** A photo that is visible to the game and not drawn by the graphics driver would not be fixed by this. The photo lies 0.001 in front of its glass (mesh z 2.99998 against 3.001, about 3e-6 in depth), with `ZFUNC` left at its default, and is drawn correctly under Wine. This was not examined on Windows 11 or on a Radeon RX 7900 XTX.
- **High frame rates.** Neither fault depends on the frame rate, going by the code. Runs above about 60 frames per second were not done.
- **Test mode.** With `testmode` and `testmessages` on in `communi.ini`, `FUN_0048F250` sends the current test message again every frame, so the photo always comes back there. Test mode can't show either fault.
- Real Windows: tested under Wine only.

Found on the way and not changed: the red police warning light on the speedometer dims by 7 per frame (`0x489D1E`, `0x489DD9`), so it goes out faster at a high frame rate.

## All added and changed bytes

This has every change from the parts above, apart from the bytes that parts 2 to 5 describe themselves, the changes to `menu.exe` in parts 7 and 14, and the changes to `A2Racer4.exe` in part 15.

The added code is built from [`A2Racer4Fixes_source/spel_patch.asm`](A2Racer4Fixes_source/spel_patch.asm). It goes in unused space at the end of `.text`, file offset `0x175500`, VA `0x00575500`, and the section's virtual size is raised so that space is certainly mapped. That space must be all zero before patching. Both section sizes are raised: `.text` to `0x175000`, and `.data` from `0x1C4408` to `0x1C5000`, for the variables at `0x751F00` and up. A `spel.dat` patched by v1.2.0 to v1.5.5 has older code there, and one patched by v1.1.1 or older has other bytes where this patch checks, so in both cases the patcher starts from the copy in `4x3_backup`.

2800 bytes at `0x175500`:

```text
83 7C 24 04 03 75 60 A1 26 B8 73 00 83 F8 FF 74 56 69 C0 B0 00 00 00 03
05 D8 B7 73 00 83 78 54 10 75 44 C7 44 24 04 04 00 00 00 6A 00 6A 18 A1
B4 B4 73 00 50 8B 08 FF 51 5C 6A 05 6A 19 A1 B4 B4 73 00 50 8B 08 FF 51
5C 6A 01 6A 0F A1 B4 B4 73 00 50 8B 08 FF 51 5C 6A 00 6A 29 A1 B4 B4 73
00 50 8B 08 FF 51 5C B8 90 2B 4C 00 FF E0 01 F0 5E 5B EB 04 5B 01 F0 5E
85 C0 74 06 0B 05 A8 09 74 00 C3 BA 01 00 00 00 EB 0C 8B 54 24 0C 85 D2
0F 94 C2 0F B6 D2 52 FF 74 24 10 6A 1B FF 74 24 10 8B 04 24 8B 08 FF 51
5C 5A 50 A1 2E B8 73 00 3B 05 26 B8 73 00 75 35 52 6A 0F FF 74 24 10 8B
04 24 8B 08 FF 51 5C 83 3D 05 B5 73 00 02 75 1D 8B 44 24 10 F7 D8 19 C0
83 E0 02 83 C0 02 50 6A 15 FF 74 24 10 8B 04 24 8B 08 FF 51 5C 58 C2 0C
00 A1 2E B8 73 00 3B 05 26 B8 73 00 75 4A 50 54 6A 0F A1 B4 B4 73 00 50
8B 08 FF 51 58 6A 00 6A 0F A1 B4 B4 73 00 50 8B 08 FF 51 5C FF 74 24 14
FF 74 24 14 FF 74 24 14 FF 74 24 14 8B 04 24 8B 08 FF 51 30 5A 50 52 6A
0F A1 B4 B4 73 00 50 8B 08 FF 51 5C 58 C2 10 00 8B 44 24 04 8B 08 FF 61
30 60 68 27 5F 57 00 FF 15 A0 60 57 00 89 C6 85 F6 74 12 68 47 5F 57 00
56 FF 15 FC 60 57 00 85 C0 74 02 FF D0 8B 1D F0 5F 57 00 8B 2D F4 5F 57
00 85 DB 75 61 81 EC 9C 00 00 00 89 E7 B9 27 00 00 00 31 C0 F3 AB 66 C7
44 24 24 9C 00 85 F6 74 2B 68 32 5F 57 00 56 FF 15 FC 60 57 00 85 C0 74
1B 54 6A FF 6A 00 FF D0 85 C0 74 10 8B 5C 24 6C 8B 6C 24 70 85 DB 74 04
85 ED 75 14 6A 00 FF 15 F4 61 57 00 89 C3 6A 01 FF 15 F4 61 57 00 89 C5
81 C4 9C 00 00 00 E8 F5 C1 ED FF B9 09 00 00 00 AD 89 18 89 68 04 E2 F8
8D 04 AD 01 00 00 00 31 D2 B9 03 00 00 00 F7 F1 A3 38 1F 75 00 61 E9 CD
29 EE FF 50 A1 98 37 5B 00 8D 04 40 50 DB 04 24 A1 9C 37 5B 00 C1 E0 02
89 04 24 DA 34 24 58 D9 C0 D9 E0 D9 5E 14 DC C0 D9 5E 1C 58 C3 FF 74 24
0C FF 74 24 0C FF 74 24 0C E8 22 B8 F0 FF 84 C0 74 2D 50 8B 44 24 08 8B
40 04 85 C0 74 20 E8 4F 00 00 00 85 C0 74 17 50 E8 15 00 00 00 59 0F AF
C1 50 DB 04 24 58 8B 4C 24 10 D8 01 D9 19 58 C2 0C 00 A1 98 37 5B 00 8D
04 40 8B 0D 9C 37 5B 00 8D 14 8D 00 00 00 00 29 D0 69 C0 40 1F 00 00 6B
C9 63 89 CA D1 EA 85 C0 79 02 F7 DA 01 D0 99 F7 F9 C3 56 57 89 C6 83 EC
40 89 E2 6A 40 52 68 34 A0 5A 00 56 E8 47 E5 F4 FF 83 C4 10 89 E0 BF 5A
5F 57 00 E8 6A 00 00 00 74 58 89 F0 BF 73 5F 57 00 E8 5C 00 00 00 74 4A
89 F0 BF 8A 5F 57 00 E8 4E 00 00 00 74 3C 89 F0 BF 99 5F 57 00 E8 40 00
00 00 74 2E 89 E0 BF 66 5F 57 00 E8 32 00 00 00 74 27 89 F0 BF A8 5F 57
00 E8 2F 00 00 00 74 19 89 F0 BF B7 5F 57 00 E8 21 00 00 00 74 0B 31 C0
EB 0A B8 01 00 00 00 EB 03 83 C8 FF 83 C4 40 5F 5E C3 E8 06 00 00 00 75
03 80 38 00 C3 57 8A 0F 84 C9 74 17 8A 28 80 FD 61 72 08 80 FD 7A 77 03
80 ED 20 38 CD 75 04 40 47 EB E3 5F C3 E9 0D 6F 01 00 90 90 90 90 90 90
90 90 90 90 90 90 90 90 90 90 90 90 90 90 90 90 90 90 90 90 90 90 90 90
90 90 90 90 90 90 90 90 90 90 90 90 90 90 90 90 90 90 90 90 90 90 90 90
90 90 90 90 90 90 90 90 90 90 90 90 90 90 90 90 90 90 90 90 90 90 90 90
90 90 90 90 90 FF 74 24 04 FF 15 58 60 57 00 85 C0 74 3B 8B 4C 24 04 A1
10 1F 75 00 0B 05 14 1F 75 00 75 0F 8B 01 A3 10 1F 75 00 8B 41 04 A3 14
1F 75 00 8B 01 8B 51 04 2B 05 10 1F 75 00 1B 15 14 1F 75 00 89 01 89 51
04 B8 01 00 00 00 C2 04 00 FF 15 50 62 57 00 83 3D 1C 1F 75 00 00 75 0F
A3 18 1F 75 00 C7 05 1C 1F 75 00 01 00 00 00 2B 05 18 1F 75 00 C3 D9 C0
DC 25 20 1F 75 00 D8 76 04 D9 5E 0C DD 15 20 1F 75 00 D8 76 04 D9 5E 08
C3 D9 44 24 04 8B 44 24 04 89 41 78 DC 05 28 1F 75 00 DD 15 28 1F 75 00
D9 51 74 83 EC 08 DD 1C 24 8B 49 14 B8 80 83 4F 00 FF D0 C2 04 00 50 51
B9 B0 28 71 00 B8 00 68 4A 00 FF D0 D8 0D 03 5F 57 00 D9 E8 D8 D1 DF E0
9E 73 02 D9 C9 DD D8 59 58 C3 D8 3D 18 63 57 00 E8 D1 FF FF FF DE C9 C3
E8 C9 FF FF FF D9 C0 D8 4C 24 04 D9 5C 24 04 D9 C0 D8 4C 24 08 D9 5C 24
08 D8 4C 24 0C D9 5C 24 0C 56 89 CE 8B 46 10 68 F6 97 4A 00 C3 89 44 24
10 D9 44 24 0C D9 E0 D8 81 84 00 00 00 D9 99 84 00 00 00 D9 44 24 08 D8
81 80 00 00 00 D9 99 80 00 00 00 D9 44 24 10 D8 81 88 00 00 00 D9 99 88
00 00 00 68 BE 5C 4A 00 C3 51 B8 80 96 4F 00 FF D0 59 31 C0 89 01 89 41
04 89 41 08 C3 B9 30 1F 75 00 EB 05 B9 34 1F 75 00 D8 01 D9 C0 B8 24 85
55 00 FF D0 50 DA 24 24 58 D9 19 C3 51 B9 3C 1F 75 00 E8 E2 FF FF FF 59
C3 E9 82 6C 01 00 90 90 90 90 90 90 90 90 90 90 90 90 90 90 90 90 90 90
90 90 90 90 8B 44 24 5C 83 78 0C 20 74 19 FF 74 24 08 FF 74 24 08 E8 25
27 F5 FF 83 C4 08 66 89 07 83 C7 02 C2 08 00 FF 74 24 04 E8 40 24 F5 FF
83 C4 04 89 07 83 C7 04 C2 08 00 FF 74 24 04 B8 70 31 40 00 FF D0 60 8B
74 24 24 31 D2 31 C9 8B 44 8E 34 8B 40 08 83 78 28 00 74 07 89 C8 D1 E8
40 09 C2 41 83 F9 04 72 E6 89 D7 89 E8 2D 7C EA 5C 00 31 D2 B9 94 02 00
00 F7 F1 83 F8 13 72 05 B8 13 00 00 00 8D 34 85 40 1F 75 00 8B 0D 50 5E
71 00 01 D9 D9 81 BC 00 00 00 DC C8 D9 81 C0 00 00 00 DC C8 DE C1 D9 81
C4 00 00 00 DC C8 DE C1 D8 1D 17 5F 57 00 DF E0 9E 73 5F 83 FF 03 75 1D
8B 41 24 69 C0 A9 00 00 00 03 05 D0 B0 73 00 D9 40 24 D8 1D 1B 5F 57 00
DF E0 9E 73 3D B9 B0 28 71 00 B8 00 68 4A 00 FF D0 D8 06 D9 16 D8 1D 1F
5F 57 00 DF E0 9E 72 28 6A 00 8B 0D 50 5E 71 00 FF 74 19 34 89 D8 31 D2
B9 F0 00 00 00 F7 F1 50 B8 A0 E5 40 00 FF D0 83 C4 0C C7 06 00 00 00 00
61 C2 04 00 C6 41 60 01 81 EC B0 00 00 00 E9 29 01 F9 FF 51 6A 01 B8 10
29 4F 00 FF D0 59 81 EC D8 00 00 00 E9 7D D5 F7 FF D9 C0 D8 64 24 40 D9
E1 D8 1D 23 5F 57 00 DF E0 9E 76 21 D9 EE D8 D9 DF E0 9E 74 12 8B 44 24
6C 6B C0 50 03 05 B8 5E 71 00 F6 00 04 75 06 DD D8 D9 44 24 40 D8 05 10
63 57 00 C3 52 8B 44 3A 3C 85 C0 78 1E 3B 05 BC 5E 71 00 7F 16 89 F8 31
D2 B9 F0 00 00 00 F7 F1 50 B8 20 70 4A 00 FF D0 83 C4 04 5A 8B 4C 3A 10
8D 54 24 48 C3 A1 50 5E 71 00 8B 44 38 10 8B 40 08 8B 80 A4 00 00 00 31
D2 89 90 94 00 00 00 89 90 98 00 00 00 89 90 9C 00 00 00 89 50 74 89 50
78 89 50 7C 89 90 84 00 00 00 89 90 88 00 00 00 89 90 8C 00 00 00 81 7C
24 60 0A D7 44 00 75 07 D9 1D 00 1B 5D 00 C3 DD D8 C3 46 81 C5 94 09 00
00 3B 35 04 5F 71 00 7C 04 31 F6 31 ED C3 4E 81 ED 94 09 00 00 79 0D 8B
35 04 5F 71 00 4E 69 EE 94 09 00 00 C3 E8 D4 FC FF FF 31 C9 D9 E8 D8 A4
8D 88 00 00 00 D9 84 8D 88 00 00 00 D8 CA DC C1 DE F1 D9 1C 8D 98 1F 75
00 41 83 F9 03 72 DD DD D8 C3 A1 A4 1F 75 00 05 B9 79 37 9E A3 A4 1F 75
00 C1 E8 10 50 DB 04 24 58 D8 0D 0B 5F 57 00 DE C1 E9 2E 28 FE FF B8 20
4D 44 00 EB 21 B8 80 4F 44 00 EB 1A B8 30 67 44 00 EB 13 B8 F0 D8 43 00
EB 0C B8 70 B6 45 00 EB 05 B8 D0 B9 45 00 80 3D 90 1F 75 00 00 74 02 FF
E0 C3 80 3D 90 1F 75 00 00 0F 85 D9 22 F0 FF C2 08 00 80 3D 90 1F 75 00
00 0F 85 19 3F EF FF 31 C0 C2 04 00 E8 AF 0A F3 FF D8 15 07 5F 57 00 DF
E0 9E 73 08 DD D8 D9 05 07 5F 57 00 C3 E8 96 0A F3 FF D8 0D 58 63 57 00
EB 0B E8 89 0A F3 FF D8 0D 08 63 57 00 D9 E8 DE E1 C3 E8 F7 FB FF FF D8
7C 24 04 D8 61 04 D8 54 24 04 DF E0 9E 76 04 D9 54 24 04 DD D8 E9 DE D0
E8 FF E8 D7 FB FF FF D8 4B 30 51 D9 1C 24 59 8B 53 28 C3 D9 81 CC 00 00
00 E8 C0 FB FF FF DE C9 DE C1 C3 FF 74 24 08 FF 74 24 08 E8 10 A5 EE FF
83 C4 08 E8 A6 FB FF FF DE C9 C3 E8 9E FB FF FF D8 0D 0F 5F 57 00 D9 E8
DE E1 DE C9 C3 81 F9 C8 00 00 00 73 03 8D 42 64 A3 40 BA 6F 00 C3 FF 15
98 61 57 00 8B 0D AC 1F 75 00 85 C9 75 09 8D 48 FF 89 0D AC 1F 75 00 29
C8 C3 B9 B0 28 71 00 E8 DC 09 F3 FF D8 05 A8 1F 75 00 D9 15 A8 1F 75 00
D8 1D 07 5F 57 00 DF E0 9E 0F 93 C0 0F B6 C0 72 07 83 25 A8 1F 75 00 00
C3 83 39 00 74 46 51 83 EC 08 54 FF 15 58 60 57 00 8B 4C 24 08 DF 2C 24
DF 2D 00 1F 75 00 DE E9 D8 71 04 D8 1D 13 5F 57 00 DF E0 9E 73 11 A1 00
1F 75 00 0B 05 04 1F 75 00 74 04 F3 90 EB CB 58 A3 00 1F 75 00 58 A3 04
1F 75 00 59 E8 67 08 F3 FF B9 B0 28 71 00 E8 5D 09 F3 FF D8 05 94 1F 75
00 D8 15 07 5F 57 00 DF E0 9E 0F 93 05 90 1F 75 00 72 15 D8 25 07 5F 57
00 D8 15 07 5F 57 00 DF E0 9E 72 04 DD D8 D9 EE D9 1D 94 1F 75 00 C3 E9
1B 69 01 00 90 90 90 90 90 A1 B0 1F 75 00 50 50 E8 A3 53 F4 FF 59 50 68
FD 00 00 00 68 A8 21 5B 00 68 38 22 5B 00 E8 4D E2 F4 FF 00 00 C8 41 0A
D7 23 3D 00 00 80 37 0A D7 23 3C 89 88 88 3B 00 00 10 40 00 00 00 3F 00
00 40 40 00 00 C8 41 55 53 45 52 33 32 2E 44 4C 4C 00 45 6E 75 6D 44 69
73 70 6C 61 79 53 65 74 74 69 6E 67 73 41 00 53 65 74 50 72 6F 63 65 73
73 44 50 49 41 77 61 72 65 00 53 50 45 45 44 4F 4D 45 54 45 52 00 43 4F
4D 4D 55 4E 49 43 41 54 4F 52 00 53 54 52 49 4E 47 5F 52 41 43 45 5F 54
49 4D 45 5F 56 41 4C 55 45 00 53 54 52 49 4E 47 5F 43 55 52 5F 4C 41 50
00 53 54 52 49 4E 47 5F 43 55 52 5F 50 4F 53 00 4F 56 4C 5F 50 4F 52 54
52 41 49 54 53 5F 00 50 4C 41 59 45 52 5F 00 90 98 37 5B 00 64 38 5B 00
78 38 5B 00 8C 38 5B 00 A0 38 5B 00 B4 38 5B 00 04 39 5B 00 18 39 5B 00
2C 39 5B 00 EC 37 5B 00 00 38 5B 00 14 38 5B 00
```

After it, at `0x175FF0`, come two 32-bit values: a fixed width and height, or `0` and `0` to follow the display. At `0x175FF8` follows a third, outside that code: the supersampling level of [part 23](#patch-part-23-supersampling), `0` or `2`.

The display size check of part 17, the palette check of part 18, the Z-buffer retry of part 8, the list of part 19, the path cars of part 21 and the road seams of part 22 no longer fit there. They go in unused space at the end of `.rdata`, file offset `0x18C470`, VA `0x0058C470`, which is all zero in the original. The rows for `0x000220` and `0x00023C` in the table raise the virtual size of `.rdata` from `0x16464` to `0x17000`, so that space is certainly mapped, and make the section executable. NASM pads that code with zero bytes to a multiple of 4; at 2136 bytes it needs none.

2644 bytes at `0x18C470`:

```text
55 53 E8 75 01 00 00 85 C0 0F 85 67 01 00 00 68 27 5F 57 00 FF 15 A0 60
57 00 85 C0 0F 84 54 01 00 00 68 32 5F 57 00 50 FF 15 FC 60 57 00 85 C0
0F 84 40 01 00 00 81 EC BC 00 00 00 89 84 24 9C 00 00 00 89 E7 B9 27 00
00 00 31 C0 F3 AB 66 C7 44 24 24 9C 00 89 84 24 A0 00 00 00 89 D8 0F AF
C5 89 84 24 A4 00 00 00 83 8C 24 A8 00 00 00 FF 83 A4 24 B8 00 00 00 00
8D 04 24 50 FF B4 24 BC 00 00 00 6A 00 FF 94 24 A8 00 00 00 85 C0 0F 84
92 00 00 00 FF 84 24 B8 00 00 00 8B 54 24 6C 8B 4C 24 70 85 C9 74 D1 39
DA 77 CD 39 E9 77 C9 89 D0 0F AF C5 89 DE 0F AF F1 29 F0 89 C6 C1 FE 1F
31 F0 29 F0 52 31 D2 F7 F1 5A 89 D6 0F AF F1 3B 84 24 A0 00 00 00 77 0B
72 9E 3B B4 24 A4 00 00 00 73 95 83 BC 24 A8 00 00 00 FF 74 18 3B 84 24
A8 00 00 00 72 0F 77 80 3B B4 24 AC 00 00 00 0F 86 73 FF FF FF 89 84 24
A8 00 00 00 89 B4 24 AC 00 00 00 89 94 24 B0 00 00 00 89 8C 24 B4 00 00
00 E9 52 FF FF FF 8B 84 24 A8 00 00 00 83 F8 FF 74 3E 89 84 24 A0 00 00
00 8B 84 24 AC 00 00 00 89 84 24 A4 00 00 00 FF B4 24 B4 00 00 00 FF B4
24 B4 00 00 00 E8 22 00 00 00 85 C0 0F 84 06 FF FF FF 8B 9C 24 B0 00 00
00 8B AC 24 B4 00 00 00 81 C4 BC 00 00 00 BE C0 5F 57 00 C3 53 56 57 81
EC 80 00 00 00 89 E7 B9 20 00 00 00 31 C0 F3 AB 8D 44 24 6C 6A 00 50 6A
00 FF 15 08 60 57 00 85 C0 0F 85 A9 00 00 00 8B 5C 24 6C 6A 08 6A 00 53
8B 03 FF 50 50 C7 04 24 6C 00 00 00 C7 44 24 04 07 00 00 00 8B 84 24 94
00 00 00 89 44 24 08 8B 84 24 90 00 00 00 89 44 24 0C C7 44 24 68 40 60
00 00 6A 00 8D 44 24 74 50 8D 44 24 08 50 53 8B 03 FF 50 18 85 C0 75 52
8D 44 24 74 50 68 50 8D 57 00 53 8B 03 FF 10 85 C0 75 35 E8 2E 03 00 00
8B 74 24 74 8D 44 24 78 50 FF 74 24 74 68 D0 C6 58 00 56 8B 06 FF 50 20
85 C0 75 0E FF 44 24 7C 8B 4C 24 78 51 8B 01 FF 50 08 56 8B 06 FF 50 08
8B 4C 24 70 51 8B 01 FF 50 08 53 8B 03 FF 50 08 8B 44 24 7C 81 C4 80 00
00 00 5F 5E 5B C2 08 00 E0 3D E6 84 AA 46 CF 11 81 6F 00 00 C0 20 15 6E
A1 9C 37 5B 00 8D 04 85 01 00 00 00 31 D2 B9 03 00 00 00 F7 F1 A3 38 1F
75 00 FF 15 AC 60 57 00 8B 15 A0 37 5B 00 83 FA 10 75 09 3C 06 72 05 BA
20 00 00 00 C3 53 56 57 55 89 E5 81 EC 00 04 00 00 8B 5D 14 FF 75 20 FF
75 1C FF 75 18 6A 00 53 8B 03 FF 50 18 3D 05 40 00 80 75 3A 89 E7 57 FF
75 1C FF 75 18 6A 00 53 8B 03 FF 50 10 85 C0 75 20 8B 75 20 8B 4D 1C E3
14 8B 06 33 07 25 FF FF FF 00 75 0D 83 C6 04 83 C7 04 49 75 EC 31 C0 EB
05 B8 05 40 00 80 89 EC 5D 5F 5E 5B C2 10 00 56 8B 74 24 0C C7 05 B4 1F
75 00 10 00 00 00 80 3D B8 1F 75 00 00 75 31 FF 15 AC 60 57 00 3C 06 72
27 C7 46 18 18 00 00 00 E8 31 00 00 00 85 C0 74 20 C7 46 18 20 00 00 00
E8 21 00 00 00 85 C0 74 10 C7 46 18 10 00 00 00 E8 11 00 00 00 5E C2 10
00 8B 4E 18 89 0D B4 1F 75 00 5E C2 10 00 FF 74 24 18 FF 74 24 18 FF 74
24 18 FF 74 24 18 8B 04 24 8B 08 FF 51 18 C3 A3 B0 1F 75 00 3D 82 00 76
88 74 7F 3D EA 02 76 88 0F 85 32 01 00 00 83 3D B4 1F 75 00 10 0F 86 25
01 00 00 8B 8E 70 02 00 00 8B 15 AC 08 74 00 85 C9 74 16 8B 15 B0 08 74
00 49 74 0D 8B 15 90 08 74 00 49 0F 85 FF 00 00 00 52 50 50 E8 47 EA F2
FF 83 C4 04 50 68 FD 00 00 00 68 A8 21 5B 00 68 38 22 5B 00 E8 3F 77 F3
FF 83 C4 14 68 45 C9 58 00 E8 32 77 F3 FF 83 C4 04 5A FF 35 74 B7 73 00
6A 00 52 8B 02 FF 50 20 EB 43 E8 27 01 00 00 85 C0 0F 84 B1 00 00 00 A1
B0 1F 75 00 50 50 E8 F5 E9 F2 FF 83 C4 04 50 68 FD 00 00 00 68 A8 21 5B
00 68 38 22 5B 00 E8 ED 76 F3 FF 83 C4 14 68 74 C9 58 00 E8 E0 76 F3 FF
83 C4 04 EB 3D 8B 0D 74 B7 73 00 51 8B 01 FF 50 08 83 25 74 B7 73 00 00
83 25 7C B7 73 00 00 C6 05 B8 1F 75 00 01 FF 35 9C 37 5B 00 FF 35 98 37
5B 00 6A 10 FF B6 70 02 00 00 E8 11 3D F3 FF 83 C4 10 83 EC 10 A1 40 8D
57 00 89 04 24 A1 44 8D 57 00 89 44 24 04 A1 48 8D 57 00 89 44 24 08 A1
4C 8D 57 00 89 44 24 0C 89 F1 E8 21 F3 F2 FF A3 B0 1F 75 00 85 C0 75 08
83 C4 04 E9 94 F5 F2 FF 59 50 50 FF E1 68 61 72 64 77 61 72 65 20 64 65
76 69 63 65 20 61 67 61 69 6E 2C 20 77 69 74 68 20 61 20 31 36 2D 62 69
74 20 7A 2D 62 75 66 66 65 72 0A 00 68 61 72 64 77 61 72 65 20 64 65 76
69 63 65 20 61 67 61 69 6E 2C 20 77 69 74 68 20 74 68 65 20 32 30 34 38
20 70 69 78 65 6C 20 6C 69 6D 69 74 20 72 65 6D 6F 76 65 64 0A 00 60 31
ED 68 69 CA 58 00 FF 15 A0 60 57 00 85 C0 74 29 68 76 CA 58 00 50 FF 15
FC 60 57 00 85 C0 74 19 A3 BC 1F 75 00 68 85 CA 58 00 E8 10 00 00 00 68
8F CA 58 00 E8 06 00 00 00 89 6C 24 1C 61 C3 FF 74 24 04 FF 15 A0 60 57
00 85 C0 74 69 89 C3 8B 73 3C 01 DE 8B 7E 2C 01 DF 8B 76 1C 83 FE 06 72
55 80 3F B8 75 4C 81 7F 01 00 08 00 00 75 43 80 7F 05 39 75 3D 6A 00 89
E0 50 6A 40 6A 04 8D 47 01 50 FF 15 BC 1F 75 00 85 C0 74 1D 83 4F 01 FF
6A 00 89 E0 50 FF 74 24 08 6A 04 8D 47 01 50 FF 15 BC 1F 75 00 83 C4 04
45 83 C4 04 83 C6 FB 83 C7 05 47 4E EB A6 C2 04 00 4B 45 52 4E 45 4C 33
32 2E 44 4C 4C 00 56 69 72 74 75 61 6C 50 72 6F 74 65 63 74 00 44 33 44
49 4D 2E 44 4C 4C 00 44 33 44 49 4D 37 30 30 2E 44 4C 4C 00 E8 3F F3 E8
FF 56 57 8B 35 5C BA 6F 00 83 FE 07 73 2E 3B 35 B0 2A 5D 00 7E 26 89 F1
C1 E1 04 8D 8C 0B EC 00 00 00 6A 10 E8 97 FB E8 FF 31 FF 6A 01 57 56 89
D9 E8 FA EE E8 FF 47 83 FF 10 7C EF BE 07 00 00 00 4E 89 F0 C1 E0 04 FF
B4 18 F0 00 00 00 85 F6 75 EF 68 02 CB 58 00 E8 A4 74 F3 FF 83 C4 20 5F
5E C3 43 4F 50 52 41 44 49 4F 3A 20 70 61 73 73 69 6E 67 20 72 65 6D 61
72 6B 73 20 6F 66 20 72 61 63 65 72 73 20 30 20 74 6F 20 36 3A 20 25 64
20 25 64 20 25 64 20 25 64 20 25 64 20 25 64 20 25 64 0A 00 56 57 53 55
8B 74 24 14 8B 7C 24 18 69 F6 F0 00 00 00 03 35 50 5E 71 00 8B 47 F0 69
C0 40 03 00 00 8B 4F EC 3B 88 1C 9F 70 00 0F 8D 58 01 00 00 C1 E1 04 8D
AC 08 24 9F 70 00 8B 5E 24 69 DB A9 00 00 00 03 1D D0 B0 73 00 81 7B 24
66 66 66 3F 0F 8C 32 01 00 00 83 EC 18 8D 4B 10 51 8D 8E BC 00 00 00 51
8D 4C 24 08 51 B9 A0 42 4B 00 FF D1 83 C4 0C D9 45 00 D8 63 50 D9 45 08
D8 63 58 D9 C0 DC C8 D9 C2 DC C8 DE C1 D8 15 18 63 57 00 DF E0 9E 73 0E
83 C4 18 DD D8 DD D8 DD D8 E9 E6 00 00 00 D9 04 24 D8 CA D9 44 24 08 D8
CC DE E1 D8 F1 D8 B6 B0 00 00 00 D8 0D 58 63 57 00 E8 78 8D FE FF DE C9
D9 E0 D9 C0 D8 CC D9 5C 24 08 D8 CA D9 E0 D9 1C 24 31 C0 89 44 24 04 89
44 24 0C 89 44 24 10 89 44 24 14 DD D8 DD D8 DD D8 8B 47 04 31 FF 3D 00
00 48 42 7D 4E D9 86 C4 00 00 00 D8 1D E2 CC 58 00 DF E0 9E 72 3D D9 45
04 D8 63 54 D8 1D D6 CC 58 00 DF E0 9E 72 2C D9 05 DA CC 58 00 D8 63 34
D9 E4 DF E0 9E 76 1A D8 0D DE CC 58 00 D8 B6 B0 00 00 00 E8 FE 8C FE FF
DE C9 50 D9 1C 24 5F EB 02 DD D8 89 F1 B8 30 98 4A 00 FF D0 85 FF 74 34
68 00 00 70 C1 6A 00 6A 00 6A 00 8D 87 00 00 00 80 50 6A 00 89 F1 B8 30
98 4A 00 FF D0 68 00 00 70 41 6A 00 6A 00 6A 00 57 6A 00 89 F1 B8 30 98
4A 00 FF D0 5D 5B 5F 5E 68 40 5E 41 00 C3 00 00 A0 41 CD CC 4C 3E 00 00
20 42 00 00 20 41 80 7F 16 00 0F 85 84 01 00 00 80 7F 2A 01 0F 85 7A 01
00 00 8B 47 24 8B 80 A4 00 00 00 F6 00 0C 0F 84 68 01 00 00 60 83 EC 6C
8B 9C 24 C0 00 00 00 83 E3 F0 8D AC 24 E0 00 00 00 31 F6 8D 04 76 8D 04
C4 50 55 8D 44 B3 04 50 B8 10 A1 50 00 FF D0 83 C4 0C 46 83 FE 03 72 E3
8B 74 24 70 31 C9 DD 44 CC 18 DC 24 CC D9 5C 8C 48 DD 44 CC 30 DC 24 CC
D9 5C 8C 54 41 83 F9 03 72 E4 D9 44 24 4C D8 4C 24 5C D9 44 24 50 D8 4C
24 58 DE E9 D9 5C 24 60 D9 44 24 50 D8 4C 24 54 D9 44 24 48 D8 4C 24 5C
DE E9 D9 5C 24 64 D9 44 24 48 D8 4C 24 58 D9 44 24 4C D8 4C 24 54 DE E9
D9 5C 24 68 D9 44 24 60 DC C8 D9 44 24 64 DC C8 DE C1 D9 44 24 68 DC C8
DE C1 D9 FA D9 E4 DF E0 9E 0F 86 A7 00 00 00 D9 44 24 64 D8 F1 D9 C0 D9
E1 D8 1D 83 CE 58 00 DF E0 9E 0F 82 8C 00 00 00 D9 E4 DF E0 DD D8 D9 E8
DE F1 9E 73 02 D9 E0 DD 46 20 DC 24 24 D8 4C 24 60 DD 46 28 DC 64 24 08
D8 4C 24 64 DE C1 DD 46 30 DC 64 24 10 D8 4C 24 68 DE C1 D8 C9 D9 E4 DF
E0 DD D8 9E 77 50 31 C9 D9 44 8C 60 D8 C9 D9 1C 8E 41 83 F9 03 72 F1 DD
D8 D9 86 80 00 00 00 D8 0E D9 86 84 00 00 00 D8 4E 04 DE C1 D9 86 88 00
00 00 D8 4E 08 DE C1 31 C9 D9 04 8E D8 C9 D8 AC 8E 80 00 00 00 D9 9C 8E
80 00 00 00 41 83 F9 03 72 E7 EB 02 DD D8 DD D8 83 C4 6C 61 8B 4D 08 D9
81 A0 00 00 00 68 3C 5F 50 00 C3 33 33 33 3F 8B 8E 50 02 00 00 85 C9 74
16 80 BE 18 02 00 00 00 75 0D 83 7E 34 02 75 07 6A 01 8B 01 FF 50 20 8A
86 38 02 00 00 C3 81 7E 34 02 00 00 01 B8 98 A0 48 00 74 05 B8 D8 A0 48
00 FF E0 00
```

| File offset | Original | Patched | What |
|---|---|---|---|
| `0x0582AA` | `E8 31 FE FF FF` | `E8 A2 D3 11 00` | startup call |
| `0x07FDCF` | `E8 9C 11 00 00` | `E8 69 59 0F 00` | HUD position read |
| `0x07FF43` | `E8 28 10 00 00` | `E8 F5 57 0F 00` | HUD position read |
| `0x080610` | `E8 5B 09 00 00` | `E8 28 51 0F 00` | HUD position read |
| `0x0C287D` | `8E` | `8D` | alpha format choice |
| `0x0C058A` | `E8 01 26 00 00` | `E8 71 4F 0B 00` | texture format choice |
| `0x0C7FF9` | `03 C6 5E 5B C3` | `E9 70 D5 0A 00` | 24-bit color conversion |
| `0x0C82C9` | `5B 03 C6 5E C3` | `E9 A6 D2 0A 00` | palette color conversion |
| `0x03DEF9` | `8B 08 FF 51 5C` | `E8 85 76 13 00` | alpha blend switch |
| `0x03E04A` | `8B 08 FF 51 5C` | `E8 34 75 13 00` | alpha blend switch |
| `0x040224` | `8B 08 FF 51 5C` | `E8 5A 53 13 00` | alpha blend switch |
| `0x04031A` | `8B 10 FF 52 5C` | `E8 64 52 13 00` | alpha blend switch |
| `0x04275C` | `8B 08 FF 51 5C` | `E8 29 2E 13 00` | alpha blend switch |
| `0x042B4E` | `8B 08 FF 51 5C` | `E8 30 2A 13 00` | alpha blend switch |
| `0x043D8E` | `8B 10 FF 52 5C` | `E8 F0 17 13 00` | alpha blend switch |
| `0x043E9C` | `8B 10 FF 52 5C` | `E8 E2 16 13 00` | alpha blend switch |
| `0x04523A` | `8B 08 FF 51 5C` | `E8 4B 03 13 00` | alpha blend switch |
| `0x0453F9` | `8B 10 FF 52 5C` | `E8 85 01 13 00` | alpha blend switch |
| `0x0470C3` | `8B 08 FF 51 5C` | `E8 BB E4 12 00` | alpha blend switch |
| `0x047276` | `8B 10 FF 52 5C` | `E8 08 E3 12 00` | alpha blend switch |
| `0x05DD24` | `8B 08 FF 51 5C` | `E8 5A 78 11 00` | alpha blend switch |
| `0x05DD98` | `8B 10 FF 52 5C` | `E8 E6 77 11 00` | alpha blend switch |
| `0x085F29` | `8B 08 FF 51 5C` | `E8 55 F6 0E 00` | alpha blend switch |
| `0x08614A` | `8B 08 FF 51 5C` | `E8 34 F4 0E 00` | alpha blend switch |
| `0x0B5E4D` | `8B 08 50 FF 51 5C` | `50 E8 37 F7 0B 00` | alpha blend switch |
| `0x0B5E6C` | `8B 10 50 FF 52 5C` | `50 E8 11 F7 0B 00` | alpha blend switch |
| `0x0C0F80` | `8B 11 50 6A 01 51 FF 52 30` | `50 6A 01 51 E8 68 46 0B 00` | viewport clear |
| `0x0C0679` | `8B 08 52 50 FF 51 18` | `52 50 E8 ED 51 0B 00` | Z-buffer creation |
| `0x0A6710` | `FF 15 58 60 57 00` | `E8 B0 F1 0C 00 90` | timer counter |
| `0x0A6850` | `FF 15 58 60 57 00` | `E8 70 F0 0C 00 90` | timer counter |
| `0x0A673B` | `FF 15 50 62 57 00` | `E8 D1 F1 0C 00 90` | timer ticks |
| `0x0A687E` | `FF 15 50 62 57 00` | `E8 8E F0 0C 00 90` | timer ticks |
| `0x04CB9E` | `E8 5D 9B 05 00` | `E8 A6 92 12 00` | frame limit |
| `0x0A6751` | `D8 76 04 D9 C0 D8 66` | `E8 E0 F1 0C 00 EB 07` | timer step |
| `0x0A6894` | `D8 76 04 D9 C0 D8 66` | `E8 9D F0 0C 00 EB 07` | timer step |
| `0x0A45D0` | `D9 44 24 04 D8` | `E9 7C 13 0D 00` | world time |
| `0x02898F` | `D8 3D 18 63 57 00` | `E8 0E D0 14 00 90` | traffic mass |
| `0x016002` | `D8 3D 18 63 57 00` | `E8 9B F9 15 00 90` | traffic mass |
| `0x0A97F0` | `56 8B F1 8B 46 10` | `E9 BB C1 0C 00 90` | trailer push |
| `0x0A5C9E` | `D9 44 24 0C 8B` | `E9 3A FD 0C 00` | driving force |
| `0x0A5D9C` | `E8 DF 38 05 00` | `E8 78 FC 0C 00` | driving force |
| `0x06F2C6` | `E8 59 92 0E 00` | `E8 62 67 10 00` | gas pedal |
| `0x06F308` | `E8 17 92 0E 00` | `E8 27 67 10 00` | brake pedal |
| `0x030F36` | `E8 E9 75 12 00` | `E8 11 4B 14 00` | trailer fade |
| `0x030F5D` | `E8 C2 75 12 00` | `E8 EA 4A 14 00` | trailer fade |
| `0x030FA4` | `E8 7B 75 12 00` | `E8 A3 4A 14 00` | trailer fade |
| `0x0310E6` | `E8 39 74 12 00` | `E8 61 49 14 00` | trailer fade |
| `0x0C58AB` | `8B 15 A0 37 5B 00` | `E8 A9 01 0B 00 90` | display depth |
| `0x0C03C0` | `E8 EB 7D 00 00 83 C4` | `E8 AF 56 0B 00 EB 07` | image pixel |
| `0x028F30` | `E8 3B A2 FD FF` | `E8 76 CB 14 00` | hung car |
| `0x105CC6` | `81 EC B0 00 00 00` | `E9 C9 FE 06 00 90` | contact check |
| `0x0F3130` | `81 EC D8 00 00 00` | `E9 6E 2A 08 00 90` | object move |
| `0x00E7C0` | `8B 4C 17 10 8D 54 24 44` | `E8 2F 74 16 00 90 90 90` | reset waypoint |
| `0x00E818` | `D9 1D 00 1B 5D 00` | `E8 08 74 16 00 90` | reset time and rotation |
| `0x00E838` | `46 81 C5 94 09 00 00` | `E8 3D 74 16 00 90 90` | reset next section |
| `0x00E841` | `4E 81 ED 94 09 00 00` | `E8 48 74 16 00 90 90` | reset previous section |
| `0x00E7B6` | `D8 05 10 63 57 00` | `E8 FE 73 16 00 90` | reset height |
| `0x0B18D4` | `E8 C7 26 01 00` | `E8 CC 43 0C 00` | camera damping |
| `0x0B195F` | `D8 8D 88 00 00 00` | `D8 0D 98 1F 75 00` | camera damping |
| `0x0B1974` | `D8 8D 8C 00 00 00` | `D8 0D 9C 1F 75 00` | camera damping |
| `0x0B198D` | `D8 8D 90 00 00 00` | `D8 0D A0 1F 75 00` | camera damping |
| `0x0A83A1` | `E8 7E 01 0B 00` | `E8 2C D9 0C 00` | car lighting |
| `0x0A83B1` | `E8 6E 01 0B 00` | `E8 1C D9 0C 00` | car lighting |
| `0x0A83BD` | `E8 62 01 0B 00` | `E8 10 D9 0C 00` | car lighting |
| `0x093D41` | `E8 DE 47 0C 00` | `E8 8C 1F 0E 00` | portrait outline |
| `0x044EA6` | `E8 75 FE FF FF` | `E8 4B 0E 13 00` | skid mark length |
| `0x04516B` | `E8 10 FE FF FF` | `E8 8D 0B 13 00` | skid mark fade |
| `0x0467E2` | `E8 49 FF FF FF` | `E8 1D F5 12 00` | smoke fade |
| `0x03D962` | `E8 89 FF FF FF` | `E8 A4 83 13 00` | smoke fade |
| `0x04685D` | `E8 9E FF 05 00 D8 0D 90 67 57 00` | `E8 03 F5 12 00 90 90 90 90 90 90` | smoke drift |
| `0x03D9D3` | `E8 28 8E 06 00 D8 0D E4 66 57 00` | `E8 9A 83 13 00 90 90 90 90 90 90` | smoke drift |
| `0x046AC3` | `E8 38 FD 05 00` | `E8 84 F2 12 00` | smoke rise |
| `0x03DB45` | `E8 B6 8C 06 00` | `E8 02 82 13 00` | smoke rise |
| `0x051E0F` | `E8 5C 98 00 00` | `E8 FE 3E 12 00` | mud spray |
| `0x0553EF` | `E8 DC 65 00 00` | `E8 25 09 12 00` | water spray |
| `0x0513DC` | `D8 81 CC 00 00 00` | `E8 D2 49 12 00 90` | pickup spin |
| `0x05153B` | `E8 D0 6A 02 00` | `E8 EA 47 12 00` | pickup fade |
| `0x05366A` | `E8 F1 65 01 00` | `E8 CB 26 12 00` | animation |
| `0x053693` | `E8 C8 65 01 00` | `E8 A2 26 12 00` | animation |
| `0x069D3C` | `E8 BF CA 03 00` | `E8 0B C0 10 00` | animation |
| `0x03B1AE` | `B8 01 00 00 00` | `E8 67 AC 13 00` | speed camera flash |
| `0x007EA4` | `E8 D7 AF FF FF` | `E8 D9 DE 16 00` | police brake |
| `0x007FFE` | `E8 7D AE FF FF` | `E8 7F DD 16 00` | police brake |
| `0x0080EB` | `E8 90 AD FF FF` | `E8 92 DC 16 00` | police brake |
| `0x008ECC` | `E8 AF 9F FF FF` | `E8 B1 CE 16 00` | police brake |
| `0x01F7F9` | `E8 02 70 08 00` | `E8 4E 65 15 00` | Supercop pedal |
| `0x0204B3` | `E8 48 63 08 00` | `E8 94 58 15 00` | Supercop pedal |
| `0x01F29A` | `8B 4B 30 8B 53 28` | `E8 03 6B 15 00 90` | Supercop patrol |
| `0x04E9D5` | `A3 40 BA 6F 00` | `E8 13 74 12 00` | turbo tank |
| `0x05CCE8` | `D8 0D D8 68 57 00` | `E8 EE 90 11 00 90` | mail drift |
| `0x05CCFC` | `D8 0D D8 68 57 00` | `E8 DA 90 11 00 90` | mail drift |
| `0x05B0B1` | `E8 2A 52 00 00` | `E8 0D AD 11 00` | debris spin |
| `0x05B0C6` | `E8 15 52 00 00` | `E8 F8 AC 11 00` | debris spin |
| `0x05B0DB` | `E8 00 52 00 00` | `E8 E3 AC 11 00` | debris spin |
| `0x05C736` | `E8 A5 3B 00 00` | `E8 88 96 11 00` | debris spin |
| `0x05C74B` | `E8 90 3B 00 00` | `E8 73 96 11 00` | debris spin |
| `0x05C760` | `E8 7B 3B 00 00` | `E8 5E 96 11 00` | debris spin |
| `0x05D006` | `E8 D5 32 00 00` | `E8 B8 8D 11 00` | debris spin |
| `0x05D01B` | `E8 C0 32 00 00` | `E8 A3 8D 11 00` | debris spin |
| `0x05D030` | `E8 AB 32 00 00` | `E8 8E 8D 11 00` | debris spin |
| `0x061271` | `E8 6A F0 FF FF` | `E8 4D 4B 11 00` | debris spin |
| `0x061286` | `E8 55 F0 FF FF` | `E8 38 4B 11 00` | debris spin |
| `0x06129B` | `E8 40 F0 FF FF` | `E8 23 4B 11 00` | debris spin |
| `0x062421` | `E8 BA DE FF FF` | `E8 9D 39 11 00` | debris spin |
| `0x062436` | `E8 A5 DE FF FF` | `E8 88 39 11 00` | debris spin |
| `0x06244B` | `E8 90 DE FF FF` | `E8 73 39 11 00` | debris spin |
| `0x026566` | `8E` | `86` | damage smoke at long uptime |
| `0x04E85D` | `8C` | `82` | tyre smoke at long uptime |
| `0x04E9D0` | `8C` | `82` | turbo at long uptime |
| `0x08AC02` | `FF 15 98 61 57 00` | `E8 F7 B1 0E 00 90` | communicator clock |
| `0x01F8DB` | `E8 20 6F 08 00` | `E8 6C 64 15 00` | Supercop pedal |
| `0x020E15` | `E8 E6 59 08 00` | `E8 32 4F 15 00` | Supercop pedal |
| `0x0BBDC5` | `8B 44 24 64 50 50` | `E8 0D A1 0B 00 90` | Direct3D device error |
| `0x0BBE56` | `33 C0 8B 4C 24 54` | `E9 86 A0 0B 00 90` | no Direct3D device |
| `0x01BE40` | `75 EA` | `EB EA` | passing remarks |
| `0x01B60F` | `E8 CC 07 00 00` | `E8 88 14 17 00` | passing remarks |
| `0x016568` | `E8 D3 F8 FF FF` | `E8 D7 65 17 00` | path cars |
| `0x105F33` | `8B 4D 08 D9 81 A0 00 00 00` | `E9 AE 6D 08 00 90 90 90 90` | road seams |
| `0x08AD68` | `8A 86 38 02 00 00` | `E8 1A 21 10 00 90` | communicator photo |
| `0x08A021` | `0F 85 B1 00 00 00` | `0F 85 87 2E 10 00` | communicator message wait |
| `0x012BFA` | `8D 04 96 83 3C 85 B0 2C 5D 00 FF 75 38 8B 0D A4 BA 6F 00 8B 15 58 BA 6F 00 89 0C 85 B0 2C 5D 00 52 B9 60 34 5D 00 E8 3B 43 01 00 8B C8 E8 D4 26 01 00 8B 0D 5C BA 6F 00 8D 0C 89 8D 14 8E 89 04 95 E0 2E 5D 00` | `8D 34 96 81 FE 8C 00 00 00 73 3A 83 3C B5 B0 2C 5D 00 FF 75 30 8B 0D A4 BA 6F 00 8B 15 58 BA 6F 00 89 0C B5 B0 2C 5D 00 52 B9 60 34 5D 00 E8 33 43 01 00 8B C8 E8 CC 26 01 00 89 04 B5 E0 2E 5D 00 90 90 90 90` | section log |
| `0x0C9EF7` | `6A 00 50 FF 51 18` | `50 E8 18 28 0C 00` | palette entries |
| `0x0518E0` | `55 8B EC 83 E4 F8 81 EC CC 00 00 00 8B 45 08 53 56 8B 35 D0 B0 73 00 8D 04 40 57 8D 14 80 A1 50 5E 71 00 C1 E2 04 8B 4C 02 24 03 F1 8D 04 CD 00 00 00 00 2B C1 8D 04 40 8B 0C C6 8D 04 C6 49 74 27 49 75 24 8B 48 04 8B 35 68 B1 73 00 8B 78 08 8D 34 CE 8B 4C 31 04 8B 35 20 B1 73 00 8B 0C B9 C1 E1 04 8B 1C 31 EB 06 8B 98 99 00 00 00 C7 44 24 1C 00 00 00 40 8B 4C 24 1C 05 80 00 00 00 C7 44 24 20 00 00 00 40 C7 44 24 24 00 00 00 40 8D BC 24 98 00 00 00 89 08 8B 4C 24 20 89 48 04 8B 4C 24 24 89 48 08 A1 50 5E 71 00 8B 35 D0 B0 73 00 8B 4C 02 24 03 F1 8D 04 CD 00 00 00 00 2B C1 B9 10 00 00 00 8D 04 40 8D 74 C6 10 F3 A5 8B 0D 50 5E 71 00 33 FF 8B 4C 0A 24 8D 04 CD 00 00 00 00 2B C1 8D 14 40 A1 D0 B0 73 00 03 C1 8D 4C D0 50 8B 54 D0 50 89 54 24 5C 8B 15 68 35 6C 00 8B 41 04 89 44 24 60 8B 04 95 18 35 6C 00 8B 49 08 8B 15 50 9B 71 00 89 4C 24 64 8D 0C 40 C1 E1 04 2B C8 8D 44 CA 08 8B 4C CA 08 89 4C 24 68 8B 50 04 89 54 24 6C 8B 40 08 89 44 24 70 8D 04 DD 00 00 00 00` | `E8 8B AB 13 00 89 1D C4 1F 75 00 89 2D C8 1F 75 00 A1 F8 5F 57 00 83 F8 02 72 2C E8 28 00 00 00 74 25 A1 F8 5F 57 00 89 E9 0F AF C8 0F AF C3 51 50 51 50 E8 D4 AC 13 00 85 C0 58 59 74 09 89 C3 89 CD A3 CC 1F 75 00 C3 56 57 81 EC 08 02 00 00 89 E6 8D BC 24 04 01 00 00 68 04 01 00 00 56 6A 00 FF 15 20 61 57 00 68 78 19 45 00 FF 15 A0 60 57 00 68 04 01 00 00 57 50 FF 15 20 61 57 00 91 E3 08 49 80 3C 0F 5C 75 F7 41 39 C9 F3 A6 8D A4 24 08 02 00 00 5F 5E C3 44 44 52 41 57 2E 44 4C 4C 00 5A 80 3D A0 37 5B 00 08 75 15 83 25 CC 1F 75 00 00 FF 35 9C 37 5B 00 FF 35 98 37 5B 00 EB 0C FF 35 C8 1F 75 00 FF 35 C4 1F 75 00 50 52 FF 61 54 68 B0 08 74 00 52 50 FF 51 30 85 C0 75 32 39 05 CC 1F 75 00 74 2A A1 B0 08 74 00 A3 D0 1F 75 00 68 40 60 00 00 FF 35 9C 37 5B 00 FF 35 98 37 5B 00 E8 18 31 07 00 83 C4 0C A3 B0 08 74 00 31 C0 C2 04 00 8B 15 D0 1F 75 00 85 D2 74 1B 50 6A 00 68 00 00 00 01 6A 00 FF 35 B0 08 74 00 6A 00 52 8B 0A FF 51 14 58 8B 08 6A 01 6A 00 50 FF 51 2C C3` | supersampling code |
| `0x0C58BB` | `8B 15 9C 37 5B 00 52 8B 15 98 37 5B 00 52 50 FF 51 54` | `E8 C2 C0 F8 FF 90 90 90 90 90 90 90 90 90 90 90 90 90` | display mode size |
| `0x0C5206` | `52 50 FF 51 30` | `E8 A7 C7 F8 FF` | larger back buffer |
| `0x0C429F` | `6A 01 6A 00 50 FF 51 2C` | `E8 51 D7 F8 FF 90 90 90` | scaled flip |
| `0x000248` | `08 44 1C 00` | `00 50 1C 00` | data section size |
| `0x0001F8` | `4A 44 17 00` | `00 50 17 00` | code section size |
| `0x000220` | `64 64 01 00` | `00 70 01 00` | .rdata section size |
| `0x00023C` | `40 00 00 40` | `40 00 00 60` | .rdata executable |
| `0x0CD478` | `68 70` | `EB B6` | CD check |

## Manual patching on Windows

### Recommended tools

Use one or more of:

- HxD
- 010 Editor
- x32dbg
- Ghidra
- IDA Free
- CFF Explorer
- PE-bear

### Step 1: back up the original file

Copy the original file:

```text
spel.dat
```

to something like:

```text
spel_original_backup.dat
```

Never patch the only copy.

### Step 2: confirm it is a PE executable

Open `spel.dat` in CFF Explorer, PE-bear, Ghidra, or a hex editor.

You should see:

```text
MZ
PE
```

This confirms that the `.dat` file is really a Windows executable.

### Step 3: add the code

Write the code and the two zero values from [All added and changed bytes](#all-added-and-changed-bytes) at file offset `0x175500`, the second block of code at `0x18C470`, and apply every row of the table there. This covers everything except parts 2 to 5: the startup code, the HUD position reads, the transparency fix, the deeper Z-buffer, the physics and frame rate fixes, the 32-bit display mode, the uptime fixes, both section sizes and the CD check in `spel.dat`.

### Step 4: redirect the aspect division and the HUD

Apply the changes from [Patch part 2](#patch-part-2-43-aspect-denominator) and [Patch part 5](#patch-part-5-hud-proportions).

### Step 5: set up the horizontal view

Apply the changes from [Patch part 3](#patch-part-3-horizontal-clip-range).

### Step 6: fix the texture memory crash

At file offset:

```text
0x0BC0F0
```

replace:

```text
B8 00 10 00 00 E8 06 D3 09 00 53
```

with:

```text
C7 81 A1 02 00 00 00 00 00 04 C3
```

This step also works on its own, for example on an original 4:3 `spel.dat`.

### Step 7: save as `spel.dat`

Save the patched file and rename it to:

```text
spel.dat
```

Then place it in the game directory.

### Step 8: change `menu.exe`

Back up `menu.exe` and apply its three changes: the CD check from [Patch part 7](#patch-part-7-cd-check-removal), and at file offsets `0x05E94B` and `0x05EACB` the uptime changes from [Patch part 14](#patch-part-14-a-long-windows-uptime), `79` to `EB` and `71` to `EB`.

### Step 9: change `A2Racer4.exe`

Back up `A2Racer4.exe` and apply the three changes from [Patch part 15](#patch-part-15-the-launchers-wait).

### Step 10: check the overlay `.ini` files

They must be the game's own files. A file an older version of this fix changed is moved a second time. Restore it from `4x3_backup` or the game CD.

## Manual patching on Linux

### Recommended tools

Useful Linux tools:

```text
python3
xxd
hexdump
objdump
Ghidra
radare2 / rizin
Bless Hex Editor
okteta
```

### Step 1: back up the original

```bash
cp spel.dat spel_original_backup.dat
```

### Step 2: inspect the viewport setup

You can disassemble the relevant range with:

```bash
objdump -D -Mintel \
  --start-address=0x4c0e30 \
  --stop-address=0x4c0eb0 \
  spel.dat
```

In the original file, look for:

```asm
004c0e47: db 05 9c 37 5b 00     fild   DWORD PTR ds:0x5b379c
004c0e57: da 35 98 37 5b 00     fidiv  DWORD PTR ds:0x5b3798
...
004c0e8a: c7 46 14 00 00 80 bf  mov    DWORD PTR [esi+0x14],0xbf800000
004c0e96: c7 46 1c 00 00 00 40  mov    DWORD PTR [esi+0x1c],0x40000000
```

After patching, this should become:

```asm
004c0e57: da 35 38 1f 75 00     fidiv  DWORD PTR ds:0x751f38
...
004c0e8a: e8 ..                 call   set_horizontal_view
004c0e8f: 90 90                 nop
004c0e96: 90 90 90 90 90 90 90  nop
```

### Step 3: patch with Python

Save this as `patch_spel.py`:

```python
#!/usr/bin/env python3
from pathlib import Path
import struct
import sys

input_path = Path(sys.argv[1])
output_path = Path(sys.argv[2])
fixed = sys.argv[3].lower().split("x") if len(sys.argv) > 3 else ["0", "0"]
width, height = int(fixed[0]), int(fixed[1])

data = bytearray(input_path.read_bytes())

if data[:2] != b"MZ":
    raise RuntimeError("Not a PE executable")

CODE_OFFSET = 0x175500
CODE = bytes.fromhex("""
83 7C 24 04 03 75 60 A1 26 B8 73 00 83 F8 FF 74 56 69 C0 B0 00 00 00 03
05 D8 B7 73 00 83 78 54 10 75 44 C7 44 24 04 04 00 00 00 6A 00 6A 18 A1
B4 B4 73 00 50 8B 08 FF 51 5C 6A 05 6A 19 A1 B4 B4 73 00 50 8B 08 FF 51
5C 6A 01 6A 0F A1 B4 B4 73 00 50 8B 08 FF 51 5C 6A 00 6A 29 A1 B4 B4 73
00 50 8B 08 FF 51 5C B8 90 2B 4C 00 FF E0 01 F0 5E 5B EB 04 5B 01 F0 5E
85 C0 74 06 0B 05 A8 09 74 00 C3 BA 01 00 00 00 EB 0C 8B 54 24 0C 85 D2
0F 94 C2 0F B6 D2 52 FF 74 24 10 6A 1B FF 74 24 10 8B 04 24 8B 08 FF 51
5C 5A 50 A1 2E B8 73 00 3B 05 26 B8 73 00 75 35 52 6A 0F FF 74 24 10 8B
04 24 8B 08 FF 51 5C 83 3D 05 B5 73 00 02 75 1D 8B 44 24 10 F7 D8 19 C0
83 E0 02 83 C0 02 50 6A 15 FF 74 24 10 8B 04 24 8B 08 FF 51 5C 58 C2 0C
00 A1 2E B8 73 00 3B 05 26 B8 73 00 75 4A 50 54 6A 0F A1 B4 B4 73 00 50
8B 08 FF 51 58 6A 00 6A 0F A1 B4 B4 73 00 50 8B 08 FF 51 5C FF 74 24 14
FF 74 24 14 FF 74 24 14 FF 74 24 14 8B 04 24 8B 08 FF 51 30 5A 50 52 6A
0F A1 B4 B4 73 00 50 8B 08 FF 51 5C 58 C2 10 00 8B 44 24 04 8B 08 FF 61
30 60 68 27 5F 57 00 FF 15 A0 60 57 00 89 C6 85 F6 74 12 68 47 5F 57 00
56 FF 15 FC 60 57 00 85 C0 74 02 FF D0 8B 1D F0 5F 57 00 8B 2D F4 5F 57
00 85 DB 75 61 81 EC 9C 00 00 00 89 E7 B9 27 00 00 00 31 C0 F3 AB 66 C7
44 24 24 9C 00 85 F6 74 2B 68 32 5F 57 00 56 FF 15 FC 60 57 00 85 C0 74
1B 54 6A FF 6A 00 FF D0 85 C0 74 10 8B 5C 24 6C 8B 6C 24 70 85 DB 74 04
85 ED 75 14 6A 00 FF 15 F4 61 57 00 89 C3 6A 01 FF 15 F4 61 57 00 89 C5
81 C4 9C 00 00 00 E8 F5 C1 ED FF B9 09 00 00 00 AD 89 18 89 68 04 E2 F8
8D 04 AD 01 00 00 00 31 D2 B9 03 00 00 00 F7 F1 A3 38 1F 75 00 61 E9 CD
29 EE FF 50 A1 98 37 5B 00 8D 04 40 50 DB 04 24 A1 9C 37 5B 00 C1 E0 02
89 04 24 DA 34 24 58 D9 C0 D9 E0 D9 5E 14 DC C0 D9 5E 1C 58 C3 FF 74 24
0C FF 74 24 0C FF 74 24 0C E8 22 B8 F0 FF 84 C0 74 2D 50 8B 44 24 08 8B
40 04 85 C0 74 20 E8 4F 00 00 00 85 C0 74 17 50 E8 15 00 00 00 59 0F AF
C1 50 DB 04 24 58 8B 4C 24 10 D8 01 D9 19 58 C2 0C 00 A1 98 37 5B 00 8D
04 40 8B 0D 9C 37 5B 00 8D 14 8D 00 00 00 00 29 D0 69 C0 40 1F 00 00 6B
C9 63 89 CA D1 EA 85 C0 79 02 F7 DA 01 D0 99 F7 F9 C3 56 57 89 C6 83 EC
40 89 E2 6A 40 52 68 34 A0 5A 00 56 E8 47 E5 F4 FF 83 C4 10 89 E0 BF 5A
5F 57 00 E8 6A 00 00 00 74 58 89 F0 BF 73 5F 57 00 E8 5C 00 00 00 74 4A
89 F0 BF 8A 5F 57 00 E8 4E 00 00 00 74 3C 89 F0 BF 99 5F 57 00 E8 40 00
00 00 74 2E 89 E0 BF 66 5F 57 00 E8 32 00 00 00 74 27 89 F0 BF A8 5F 57
00 E8 2F 00 00 00 74 19 89 F0 BF B7 5F 57 00 E8 21 00 00 00 74 0B 31 C0
EB 0A B8 01 00 00 00 EB 03 83 C8 FF 83 C4 40 5F 5E C3 E8 06 00 00 00 75
03 80 38 00 C3 57 8A 0F 84 C9 74 17 8A 28 80 FD 61 72 08 80 FD 7A 77 03
80 ED 20 38 CD 75 04 40 47 EB E3 5F C3 E9 0D 6F 01 00 90 90 90 90 90 90
90 90 90 90 90 90 90 90 90 90 90 90 90 90 90 90 90 90 90 90 90 90 90 90
90 90 90 90 90 90 90 90 90 90 90 90 90 90 90 90 90 90 90 90 90 90 90 90
90 90 90 90 90 90 90 90 90 90 90 90 90 90 90 90 90 90 90 90 90 90 90 90
90 90 90 90 90 FF 74 24 04 FF 15 58 60 57 00 85 C0 74 3B 8B 4C 24 04 A1
10 1F 75 00 0B 05 14 1F 75 00 75 0F 8B 01 A3 10 1F 75 00 8B 41 04 A3 14
1F 75 00 8B 01 8B 51 04 2B 05 10 1F 75 00 1B 15 14 1F 75 00 89 01 89 51
04 B8 01 00 00 00 C2 04 00 FF 15 50 62 57 00 83 3D 1C 1F 75 00 00 75 0F
A3 18 1F 75 00 C7 05 1C 1F 75 00 01 00 00 00 2B 05 18 1F 75 00 C3 D9 C0
DC 25 20 1F 75 00 D8 76 04 D9 5E 0C DD 15 20 1F 75 00 D8 76 04 D9 5E 08
C3 D9 44 24 04 8B 44 24 04 89 41 78 DC 05 28 1F 75 00 DD 15 28 1F 75 00
D9 51 74 83 EC 08 DD 1C 24 8B 49 14 B8 80 83 4F 00 FF D0 C2 04 00 50 51
B9 B0 28 71 00 B8 00 68 4A 00 FF D0 D8 0D 03 5F 57 00 D9 E8 D8 D1 DF E0
9E 73 02 D9 C9 DD D8 59 58 C3 D8 3D 18 63 57 00 E8 D1 FF FF FF DE C9 C3
E8 C9 FF FF FF D9 C0 D8 4C 24 04 D9 5C 24 04 D9 C0 D8 4C 24 08 D9 5C 24
08 D8 4C 24 0C D9 5C 24 0C 56 89 CE 8B 46 10 68 F6 97 4A 00 C3 89 44 24
10 D9 44 24 0C D9 E0 D8 81 84 00 00 00 D9 99 84 00 00 00 D9 44 24 08 D8
81 80 00 00 00 D9 99 80 00 00 00 D9 44 24 10 D8 81 88 00 00 00 D9 99 88
00 00 00 68 BE 5C 4A 00 C3 51 B8 80 96 4F 00 FF D0 59 31 C0 89 01 89 41
04 89 41 08 C3 B9 30 1F 75 00 EB 05 B9 34 1F 75 00 D8 01 D9 C0 B8 24 85
55 00 FF D0 50 DA 24 24 58 D9 19 C3 51 B9 3C 1F 75 00 E8 E2 FF FF FF 59
C3 E9 82 6C 01 00 90 90 90 90 90 90 90 90 90 90 90 90 90 90 90 90 90 90
90 90 90 90 8B 44 24 5C 83 78 0C 20 74 19 FF 74 24 08 FF 74 24 08 E8 25
27 F5 FF 83 C4 08 66 89 07 83 C7 02 C2 08 00 FF 74 24 04 E8 40 24 F5 FF
83 C4 04 89 07 83 C7 04 C2 08 00 FF 74 24 04 B8 70 31 40 00 FF D0 60 8B
74 24 24 31 D2 31 C9 8B 44 8E 34 8B 40 08 83 78 28 00 74 07 89 C8 D1 E8
40 09 C2 41 83 F9 04 72 E6 89 D7 89 E8 2D 7C EA 5C 00 31 D2 B9 94 02 00
00 F7 F1 83 F8 13 72 05 B8 13 00 00 00 8D 34 85 40 1F 75 00 8B 0D 50 5E
71 00 01 D9 D9 81 BC 00 00 00 DC C8 D9 81 C0 00 00 00 DC C8 DE C1 D9 81
C4 00 00 00 DC C8 DE C1 D8 1D 17 5F 57 00 DF E0 9E 73 5F 83 FF 03 75 1D
8B 41 24 69 C0 A9 00 00 00 03 05 D0 B0 73 00 D9 40 24 D8 1D 1B 5F 57 00
DF E0 9E 73 3D B9 B0 28 71 00 B8 00 68 4A 00 FF D0 D8 06 D9 16 D8 1D 1F
5F 57 00 DF E0 9E 72 28 6A 00 8B 0D 50 5E 71 00 FF 74 19 34 89 D8 31 D2
B9 F0 00 00 00 F7 F1 50 B8 A0 E5 40 00 FF D0 83 C4 0C C7 06 00 00 00 00
61 C2 04 00 C6 41 60 01 81 EC B0 00 00 00 E9 29 01 F9 FF 51 6A 01 B8 10
29 4F 00 FF D0 59 81 EC D8 00 00 00 E9 7D D5 F7 FF D9 C0 D8 64 24 40 D9
E1 D8 1D 23 5F 57 00 DF E0 9E 76 21 D9 EE D8 D9 DF E0 9E 74 12 8B 44 24
6C 6B C0 50 03 05 B8 5E 71 00 F6 00 04 75 06 DD D8 D9 44 24 40 D8 05 10
63 57 00 C3 52 8B 44 3A 3C 85 C0 78 1E 3B 05 BC 5E 71 00 7F 16 89 F8 31
D2 B9 F0 00 00 00 F7 F1 50 B8 20 70 4A 00 FF D0 83 C4 04 5A 8B 4C 3A 10
8D 54 24 48 C3 A1 50 5E 71 00 8B 44 38 10 8B 40 08 8B 80 A4 00 00 00 31
D2 89 90 94 00 00 00 89 90 98 00 00 00 89 90 9C 00 00 00 89 50 74 89 50
78 89 50 7C 89 90 84 00 00 00 89 90 88 00 00 00 89 90 8C 00 00 00 81 7C
24 60 0A D7 44 00 75 07 D9 1D 00 1B 5D 00 C3 DD D8 C3 46 81 C5 94 09 00
00 3B 35 04 5F 71 00 7C 04 31 F6 31 ED C3 4E 81 ED 94 09 00 00 79 0D 8B
35 04 5F 71 00 4E 69 EE 94 09 00 00 C3 E8 D4 FC FF FF 31 C9 D9 E8 D8 A4
8D 88 00 00 00 D9 84 8D 88 00 00 00 D8 CA DC C1 DE F1 D9 1C 8D 98 1F 75
00 41 83 F9 03 72 DD DD D8 C3 A1 A4 1F 75 00 05 B9 79 37 9E A3 A4 1F 75
00 C1 E8 10 50 DB 04 24 58 D8 0D 0B 5F 57 00 DE C1 E9 2E 28 FE FF B8 20
4D 44 00 EB 21 B8 80 4F 44 00 EB 1A B8 30 67 44 00 EB 13 B8 F0 D8 43 00
EB 0C B8 70 B6 45 00 EB 05 B8 D0 B9 45 00 80 3D 90 1F 75 00 00 74 02 FF
E0 C3 80 3D 90 1F 75 00 00 0F 85 D9 22 F0 FF C2 08 00 80 3D 90 1F 75 00
00 0F 85 19 3F EF FF 31 C0 C2 04 00 E8 AF 0A F3 FF D8 15 07 5F 57 00 DF
E0 9E 73 08 DD D8 D9 05 07 5F 57 00 C3 E8 96 0A F3 FF D8 0D 58 63 57 00
EB 0B E8 89 0A F3 FF D8 0D 08 63 57 00 D9 E8 DE E1 C3 E8 F7 FB FF FF D8
7C 24 04 D8 61 04 D8 54 24 04 DF E0 9E 76 04 D9 54 24 04 DD D8 E9 DE D0
E8 FF E8 D7 FB FF FF D8 4B 30 51 D9 1C 24 59 8B 53 28 C3 D9 81 CC 00 00
00 E8 C0 FB FF FF DE C9 DE C1 C3 FF 74 24 08 FF 74 24 08 E8 10 A5 EE FF
83 C4 08 E8 A6 FB FF FF DE C9 C3 E8 9E FB FF FF D8 0D 0F 5F 57 00 D9 E8
DE E1 DE C9 C3 81 F9 C8 00 00 00 73 03 8D 42 64 A3 40 BA 6F 00 C3 FF 15
98 61 57 00 8B 0D AC 1F 75 00 85 C9 75 09 8D 48 FF 89 0D AC 1F 75 00 29
C8 C3 B9 B0 28 71 00 E8 DC 09 F3 FF D8 05 A8 1F 75 00 D9 15 A8 1F 75 00
D8 1D 07 5F 57 00 DF E0 9E 0F 93 C0 0F B6 C0 72 07 83 25 A8 1F 75 00 00
C3 83 39 00 74 46 51 83 EC 08 54 FF 15 58 60 57 00 8B 4C 24 08 DF 2C 24
DF 2D 00 1F 75 00 DE E9 D8 71 04 D8 1D 13 5F 57 00 DF E0 9E 73 11 A1 00
1F 75 00 0B 05 04 1F 75 00 74 04 F3 90 EB CB 58 A3 00 1F 75 00 58 A3 04
1F 75 00 59 E8 67 08 F3 FF B9 B0 28 71 00 E8 5D 09 F3 FF D8 05 94 1F 75
00 D8 15 07 5F 57 00 DF E0 9E 0F 93 05 90 1F 75 00 72 15 D8 25 07 5F 57
00 D8 15 07 5F 57 00 DF E0 9E 72 04 DD D8 D9 EE D9 1D 94 1F 75 00 C3 E9
1B 69 01 00 90 90 90 90 90 A1 B0 1F 75 00 50 50 E8 A3 53 F4 FF 59 50 68
FD 00 00 00 68 A8 21 5B 00 68 38 22 5B 00 E8 4D E2 F4 FF 00 00 C8 41 0A
D7 23 3D 00 00 80 37 0A D7 23 3C 89 88 88 3B 00 00 10 40 00 00 00 3F 00
00 40 40 00 00 C8 41 55 53 45 52 33 32 2E 44 4C 4C 00 45 6E 75 6D 44 69
73 70 6C 61 79 53 65 74 74 69 6E 67 73 41 00 53 65 74 50 72 6F 63 65 73
73 44 50 49 41 77 61 72 65 00 53 50 45 45 44 4F 4D 45 54 45 52 00 43 4F
4D 4D 55 4E 49 43 41 54 4F 52 00 53 54 52 49 4E 47 5F 52 41 43 45 5F 54
49 4D 45 5F 56 41 4C 55 45 00 53 54 52 49 4E 47 5F 43 55 52 5F 4C 41 50
00 53 54 52 49 4E 47 5F 43 55 52 5F 50 4F 53 00 4F 56 4C 5F 50 4F 52 54
52 41 49 54 53 5F 00 50 4C 41 59 45 52 5F 00 90 98 37 5B 00 64 38 5B 00
78 38 5B 00 8C 38 5B 00 A0 38 5B 00 B4 38 5B 00 04 39 5B 00 18 39 5B 00
2C 39 5B 00 EC 37 5B 00 00 38 5B 00 14 38 5B 00
""")
if data[CODE_OFFSET:CODE_OFFSET + len(CODE)] not in (bytes(len(CODE)), CODE):
    raise RuntimeError("Unexpected bytes where the code goes. Wrong executable version?")
data[CODE_OFFSET:CODE_OFFSET + len(CODE)] = CODE
# A fixed resolution, or 0 and 0 to follow the display.
data[CODE_OFFSET + len(CODE):CODE_OFFSET + len(CODE) + 8] = struct.pack("<II", width, height)
# Supersampling: 2 instead of 0 here turns it on (part 23).
data[CODE_OFFSET + len(CODE) + 8:CODE_OFFSET + len(CODE) + 12] = struct.pack("<I", 0)

RDATA_OFFSET = 0x18C470
RDATA = bytes.fromhex("""
55 53 E8 75 01 00 00 85 C0 0F 85 67 01 00 00 68 27 5F 57 00 FF 15 A0 60
57 00 85 C0 0F 84 54 01 00 00 68 32 5F 57 00 50 FF 15 FC 60 57 00 85 C0
0F 84 40 01 00 00 81 EC BC 00 00 00 89 84 24 9C 00 00 00 89 E7 B9 27 00
00 00 31 C0 F3 AB 66 C7 44 24 24 9C 00 89 84 24 A0 00 00 00 89 D8 0F AF
C5 89 84 24 A4 00 00 00 83 8C 24 A8 00 00 00 FF 83 A4 24 B8 00 00 00 00
8D 04 24 50 FF B4 24 BC 00 00 00 6A 00 FF 94 24 A8 00 00 00 85 C0 0F 84
92 00 00 00 FF 84 24 B8 00 00 00 8B 54 24 6C 8B 4C 24 70 85 C9 74 D1 39
DA 77 CD 39 E9 77 C9 89 D0 0F AF C5 89 DE 0F AF F1 29 F0 89 C6 C1 FE 1F
31 F0 29 F0 52 31 D2 F7 F1 5A 89 D6 0F AF F1 3B 84 24 A0 00 00 00 77 0B
72 9E 3B B4 24 A4 00 00 00 73 95 83 BC 24 A8 00 00 00 FF 74 18 3B 84 24
A8 00 00 00 72 0F 77 80 3B B4 24 AC 00 00 00 0F 86 73 FF FF FF 89 84 24
A8 00 00 00 89 B4 24 AC 00 00 00 89 94 24 B0 00 00 00 89 8C 24 B4 00 00
00 E9 52 FF FF FF 8B 84 24 A8 00 00 00 83 F8 FF 74 3E 89 84 24 A0 00 00
00 8B 84 24 AC 00 00 00 89 84 24 A4 00 00 00 FF B4 24 B4 00 00 00 FF B4
24 B4 00 00 00 E8 22 00 00 00 85 C0 0F 84 06 FF FF FF 8B 9C 24 B0 00 00
00 8B AC 24 B4 00 00 00 81 C4 BC 00 00 00 BE C0 5F 57 00 C3 53 56 57 81
EC 80 00 00 00 89 E7 B9 20 00 00 00 31 C0 F3 AB 8D 44 24 6C 6A 00 50 6A
00 FF 15 08 60 57 00 85 C0 0F 85 A9 00 00 00 8B 5C 24 6C 6A 08 6A 00 53
8B 03 FF 50 50 C7 04 24 6C 00 00 00 C7 44 24 04 07 00 00 00 8B 84 24 94
00 00 00 89 44 24 08 8B 84 24 90 00 00 00 89 44 24 0C C7 44 24 68 40 60
00 00 6A 00 8D 44 24 74 50 8D 44 24 08 50 53 8B 03 FF 50 18 85 C0 75 52
8D 44 24 74 50 68 50 8D 57 00 53 8B 03 FF 10 85 C0 75 35 E8 2E 03 00 00
8B 74 24 74 8D 44 24 78 50 FF 74 24 74 68 D0 C6 58 00 56 8B 06 FF 50 20
85 C0 75 0E FF 44 24 7C 8B 4C 24 78 51 8B 01 FF 50 08 56 8B 06 FF 50 08
8B 4C 24 70 51 8B 01 FF 50 08 53 8B 03 FF 50 08 8B 44 24 7C 81 C4 80 00
00 00 5F 5E 5B C2 08 00 E0 3D E6 84 AA 46 CF 11 81 6F 00 00 C0 20 15 6E
A1 9C 37 5B 00 8D 04 85 01 00 00 00 31 D2 B9 03 00 00 00 F7 F1 A3 38 1F
75 00 FF 15 AC 60 57 00 8B 15 A0 37 5B 00 83 FA 10 75 09 3C 06 72 05 BA
20 00 00 00 C3 53 56 57 55 89 E5 81 EC 00 04 00 00 8B 5D 14 FF 75 20 FF
75 1C FF 75 18 6A 00 53 8B 03 FF 50 18 3D 05 40 00 80 75 3A 89 E7 57 FF
75 1C FF 75 18 6A 00 53 8B 03 FF 50 10 85 C0 75 20 8B 75 20 8B 4D 1C E3
14 8B 06 33 07 25 FF FF FF 00 75 0D 83 C6 04 83 C7 04 49 75 EC 31 C0 EB
05 B8 05 40 00 80 89 EC 5D 5F 5E 5B C2 10 00 56 8B 74 24 0C C7 05 B4 1F
75 00 10 00 00 00 80 3D B8 1F 75 00 00 75 31 FF 15 AC 60 57 00 3C 06 72
27 C7 46 18 18 00 00 00 E8 31 00 00 00 85 C0 74 20 C7 46 18 20 00 00 00
E8 21 00 00 00 85 C0 74 10 C7 46 18 10 00 00 00 E8 11 00 00 00 5E C2 10
00 8B 4E 18 89 0D B4 1F 75 00 5E C2 10 00 FF 74 24 18 FF 74 24 18 FF 74
24 18 FF 74 24 18 8B 04 24 8B 08 FF 51 18 C3 A3 B0 1F 75 00 3D 82 00 76
88 74 7F 3D EA 02 76 88 0F 85 32 01 00 00 83 3D B4 1F 75 00 10 0F 86 25
01 00 00 8B 8E 70 02 00 00 8B 15 AC 08 74 00 85 C9 74 16 8B 15 B0 08 74
00 49 74 0D 8B 15 90 08 74 00 49 0F 85 FF 00 00 00 52 50 50 E8 47 EA F2
FF 83 C4 04 50 68 FD 00 00 00 68 A8 21 5B 00 68 38 22 5B 00 E8 3F 77 F3
FF 83 C4 14 68 45 C9 58 00 E8 32 77 F3 FF 83 C4 04 5A FF 35 74 B7 73 00
6A 00 52 8B 02 FF 50 20 EB 43 E8 27 01 00 00 85 C0 0F 84 B1 00 00 00 A1
B0 1F 75 00 50 50 E8 F5 E9 F2 FF 83 C4 04 50 68 FD 00 00 00 68 A8 21 5B
00 68 38 22 5B 00 E8 ED 76 F3 FF 83 C4 14 68 74 C9 58 00 E8 E0 76 F3 FF
83 C4 04 EB 3D 8B 0D 74 B7 73 00 51 8B 01 FF 50 08 83 25 74 B7 73 00 00
83 25 7C B7 73 00 00 C6 05 B8 1F 75 00 01 FF 35 9C 37 5B 00 FF 35 98 37
5B 00 6A 10 FF B6 70 02 00 00 E8 11 3D F3 FF 83 C4 10 83 EC 10 A1 40 8D
57 00 89 04 24 A1 44 8D 57 00 89 44 24 04 A1 48 8D 57 00 89 44 24 08 A1
4C 8D 57 00 89 44 24 0C 89 F1 E8 21 F3 F2 FF A3 B0 1F 75 00 85 C0 75 08
83 C4 04 E9 94 F5 F2 FF 59 50 50 FF E1 68 61 72 64 77 61 72 65 20 64 65
76 69 63 65 20 61 67 61 69 6E 2C 20 77 69 74 68 20 61 20 31 36 2D 62 69
74 20 7A 2D 62 75 66 66 65 72 0A 00 68 61 72 64 77 61 72 65 20 64 65 76
69 63 65 20 61 67 61 69 6E 2C 20 77 69 74 68 20 74 68 65 20 32 30 34 38
20 70 69 78 65 6C 20 6C 69 6D 69 74 20 72 65 6D 6F 76 65 64 0A 00 60 31
ED 68 69 CA 58 00 FF 15 A0 60 57 00 85 C0 74 29 68 76 CA 58 00 50 FF 15
FC 60 57 00 85 C0 74 19 A3 BC 1F 75 00 68 85 CA 58 00 E8 10 00 00 00 68
8F CA 58 00 E8 06 00 00 00 89 6C 24 1C 61 C3 FF 74 24 04 FF 15 A0 60 57
00 85 C0 74 69 89 C3 8B 73 3C 01 DE 8B 7E 2C 01 DF 8B 76 1C 83 FE 06 72
55 80 3F B8 75 4C 81 7F 01 00 08 00 00 75 43 80 7F 05 39 75 3D 6A 00 89
E0 50 6A 40 6A 04 8D 47 01 50 FF 15 BC 1F 75 00 85 C0 74 1D 83 4F 01 FF
6A 00 89 E0 50 FF 74 24 08 6A 04 8D 47 01 50 FF 15 BC 1F 75 00 83 C4 04
45 83 C4 04 83 C6 FB 83 C7 05 47 4E EB A6 C2 04 00 4B 45 52 4E 45 4C 33
32 2E 44 4C 4C 00 56 69 72 74 75 61 6C 50 72 6F 74 65 63 74 00 44 33 44
49 4D 2E 44 4C 4C 00 44 33 44 49 4D 37 30 30 2E 44 4C 4C 00 E8 3F F3 E8
FF 56 57 8B 35 5C BA 6F 00 83 FE 07 73 2E 3B 35 B0 2A 5D 00 7E 26 89 F1
C1 E1 04 8D 8C 0B EC 00 00 00 6A 10 E8 97 FB E8 FF 31 FF 6A 01 57 56 89
D9 E8 FA EE E8 FF 47 83 FF 10 7C EF BE 07 00 00 00 4E 89 F0 C1 E0 04 FF
B4 18 F0 00 00 00 85 F6 75 EF 68 02 CB 58 00 E8 A4 74 F3 FF 83 C4 20 5F
5E C3 43 4F 50 52 41 44 49 4F 3A 20 70 61 73 73 69 6E 67 20 72 65 6D 61
72 6B 73 20 6F 66 20 72 61 63 65 72 73 20 30 20 74 6F 20 36 3A 20 25 64
20 25 64 20 25 64 20 25 64 20 25 64 20 25 64 20 25 64 0A 00 56 57 53 55
8B 74 24 14 8B 7C 24 18 69 F6 F0 00 00 00 03 35 50 5E 71 00 8B 47 F0 69
C0 40 03 00 00 8B 4F EC 3B 88 1C 9F 70 00 0F 8D 58 01 00 00 C1 E1 04 8D
AC 08 24 9F 70 00 8B 5E 24 69 DB A9 00 00 00 03 1D D0 B0 73 00 81 7B 24
66 66 66 3F 0F 8C 32 01 00 00 83 EC 18 8D 4B 10 51 8D 8E BC 00 00 00 51
8D 4C 24 08 51 B9 A0 42 4B 00 FF D1 83 C4 0C D9 45 00 D8 63 50 D9 45 08
D8 63 58 D9 C0 DC C8 D9 C2 DC C8 DE C1 D8 15 18 63 57 00 DF E0 9E 73 0E
83 C4 18 DD D8 DD D8 DD D8 E9 E6 00 00 00 D9 04 24 D8 CA D9 44 24 08 D8
CC DE E1 D8 F1 D8 B6 B0 00 00 00 D8 0D 58 63 57 00 E8 78 8D FE FF DE C9
D9 E0 D9 C0 D8 CC D9 5C 24 08 D8 CA D9 E0 D9 1C 24 31 C0 89 44 24 04 89
44 24 0C 89 44 24 10 89 44 24 14 DD D8 DD D8 DD D8 8B 47 04 31 FF 3D 00
00 48 42 7D 4E D9 86 C4 00 00 00 D8 1D E2 CC 58 00 DF E0 9E 72 3D D9 45
04 D8 63 54 D8 1D D6 CC 58 00 DF E0 9E 72 2C D9 05 DA CC 58 00 D8 63 34
D9 E4 DF E0 9E 76 1A D8 0D DE CC 58 00 D8 B6 B0 00 00 00 E8 FE 8C FE FF
DE C9 50 D9 1C 24 5F EB 02 DD D8 89 F1 B8 30 98 4A 00 FF D0 85 FF 74 34
68 00 00 70 C1 6A 00 6A 00 6A 00 8D 87 00 00 00 80 50 6A 00 89 F1 B8 30
98 4A 00 FF D0 68 00 00 70 41 6A 00 6A 00 6A 00 57 6A 00 89 F1 B8 30 98
4A 00 FF D0 5D 5B 5F 5E 68 40 5E 41 00 C3 00 00 A0 41 CD CC 4C 3E 00 00
20 42 00 00 20 41 80 7F 16 00 0F 85 84 01 00 00 80 7F 2A 01 0F 85 7A 01
00 00 8B 47 24 8B 80 A4 00 00 00 F6 00 0C 0F 84 68 01 00 00 60 83 EC 6C
8B 9C 24 C0 00 00 00 83 E3 F0 8D AC 24 E0 00 00 00 31 F6 8D 04 76 8D 04
C4 50 55 8D 44 B3 04 50 B8 10 A1 50 00 FF D0 83 C4 0C 46 83 FE 03 72 E3
8B 74 24 70 31 C9 DD 44 CC 18 DC 24 CC D9 5C 8C 48 DD 44 CC 30 DC 24 CC
D9 5C 8C 54 41 83 F9 03 72 E4 D9 44 24 4C D8 4C 24 5C D9 44 24 50 D8 4C
24 58 DE E9 D9 5C 24 60 D9 44 24 50 D8 4C 24 54 D9 44 24 48 D8 4C 24 5C
DE E9 D9 5C 24 64 D9 44 24 48 D8 4C 24 58 D9 44 24 4C D8 4C 24 54 DE E9
D9 5C 24 68 D9 44 24 60 DC C8 D9 44 24 64 DC C8 DE C1 D9 44 24 68 DC C8
DE C1 D9 FA D9 E4 DF E0 9E 0F 86 A7 00 00 00 D9 44 24 64 D8 F1 D9 C0 D9
E1 D8 1D 83 CE 58 00 DF E0 9E 0F 82 8C 00 00 00 D9 E4 DF E0 DD D8 D9 E8
DE F1 9E 73 02 D9 E0 DD 46 20 DC 24 24 D8 4C 24 60 DD 46 28 DC 64 24 08
D8 4C 24 64 DE C1 DD 46 30 DC 64 24 10 D8 4C 24 68 DE C1 D8 C9 D9 E4 DF
E0 DD D8 9E 77 50 31 C9 D9 44 8C 60 D8 C9 D9 1C 8E 41 83 F9 03 72 F1 DD
D8 D9 86 80 00 00 00 D8 0E D9 86 84 00 00 00 D8 4E 04 DE C1 D9 86 88 00
00 00 D8 4E 08 DE C1 31 C9 D9 04 8E D8 C9 D8 AC 8E 80 00 00 00 D9 9C 8E
80 00 00 00 41 83 F9 03 72 E7 EB 02 DD D8 DD D8 83 C4 6C 61 8B 4D 08 D9
81 A0 00 00 00 68 3C 5F 50 00 C3 33 33 33 3F 8B 8E 50 02 00 00 85 C9 74
16 80 BE 18 02 00 00 00 75 0D 83 7E 34 02 75 07 6A 01 8B 01 FF 50 20 8A
86 38 02 00 00 C3 81 7E 34 02 00 00 01 B8 98 A0 48 00 74 05 B8 D8 A0 48
00 FF E0 00
""")
if data[RDATA_OFFSET:RDATA_OFFSET + len(RDATA)] not in (bytes(len(RDATA)), RDATA):
    raise RuntimeError("Unexpected bytes where the .rdata code goes. Wrong executable version?")
data[RDATA_OFFSET:RDATA_OFFSET + len(RDATA)] = RDATA

for offset, old, new in [
    (0x0582AA, "E8 31 FE FF FF", "E8 A2 D3 11 00"),
    (0x07FDCF, "E8 9C 11 00 00", "E8 69 59 0F 00"),
    (0x07FF43, "E8 28 10 00 00", "E8 F5 57 0F 00"),
    (0x080610, "E8 5B 09 00 00", "E8 28 51 0F 00"),
    (0x0C287D, "8E", "8D"),
    (0x0C058A, "E8 01 26 00 00", "E8 71 4F 0B 00"),
    (0x0C7FF9, "03 C6 5E 5B C3", "E9 70 D5 0A 00"),
    (0x0C82C9, "5B 03 C6 5E C3", "E9 A6 D2 0A 00"),
    (0x03DEF9, "8B 08 FF 51 5C", "E8 85 76 13 00"),
    (0x03E04A, "8B 08 FF 51 5C", "E8 34 75 13 00"),
    (0x040224, "8B 08 FF 51 5C", "E8 5A 53 13 00"),
    (0x04031A, "8B 10 FF 52 5C", "E8 64 52 13 00"),
    (0x04275C, "8B 08 FF 51 5C", "E8 29 2E 13 00"),
    (0x042B4E, "8B 08 FF 51 5C", "E8 30 2A 13 00"),
    (0x043D8E, "8B 10 FF 52 5C", "E8 F0 17 13 00"),
    (0x043E9C, "8B 10 FF 52 5C", "E8 E2 16 13 00"),
    (0x04523A, "8B 08 FF 51 5C", "E8 4B 03 13 00"),
    (0x0453F9, "8B 10 FF 52 5C", "E8 85 01 13 00"),
    (0x0470C3, "8B 08 FF 51 5C", "E8 BB E4 12 00"),
    (0x047276, "8B 10 FF 52 5C", "E8 08 E3 12 00"),
    (0x05DD24, "8B 08 FF 51 5C", "E8 5A 78 11 00"),
    (0x05DD98, "8B 10 FF 52 5C", "E8 E6 77 11 00"),
    (0x085F29, "8B 08 FF 51 5C", "E8 55 F6 0E 00"),
    (0x08614A, "8B 08 FF 51 5C", "E8 34 F4 0E 00"),
    (0x0B5E4D, "8B 08 50 FF 51 5C", "50 E8 37 F7 0B 00"),
    (0x0B5E6C, "8B 10 50 FF 52 5C", "50 E8 11 F7 0B 00"),
    (0x0C0F80, "8B 11 50 6A 01 51 FF 52 30", "50 6A 01 51 E8 68 46 0B 00"),
    (0x0C0679, "8B 08 52 50 FF 51 18", "52 50 E8 ED 51 0B 00"),
    (0x0A6710, "FF 15 58 60 57 00", "E8 B0 F1 0C 00 90"),
    (0x0A6850, "FF 15 58 60 57 00", "E8 70 F0 0C 00 90"),
    (0x0A673B, "FF 15 50 62 57 00", "E8 D1 F1 0C 00 90"),
    (0x0A687E, "FF 15 50 62 57 00", "E8 8E F0 0C 00 90"),
    (0x04CB9E, "E8 5D 9B 05 00", "E8 A6 92 12 00"),
    (0x0A6751, "D8 76 04 D9 C0 D8 66", "E8 E0 F1 0C 00 EB 07"),
    (0x0A6894, "D8 76 04 D9 C0 D8 66", "E8 9D F0 0C 00 EB 07"),
    (0x0A45D0, "D9 44 24 04 D8", "E9 7C 13 0D 00"),
    (0x02898F, "D8 3D 18 63 57 00", "E8 0E D0 14 00 90"),
    (0x016002, "D8 3D 18 63 57 00", "E8 9B F9 15 00 90"),
    (0x0A97F0, "56 8B F1 8B 46 10", "E9 BB C1 0C 00 90"),
    (0x0A5C9E, "D9 44 24 0C 8B", "E9 3A FD 0C 00"),
    (0x0A5D9C, "E8 DF 38 05 00", "E8 78 FC 0C 00"),
    (0x06F2C6, "E8 59 92 0E 00", "E8 62 67 10 00"),
    (0x06F308, "E8 17 92 0E 00", "E8 27 67 10 00"),
    (0x030F36, "E8 E9 75 12 00", "E8 11 4B 14 00"),
    (0x030F5D, "E8 C2 75 12 00", "E8 EA 4A 14 00"),
    (0x030FA4, "E8 7B 75 12 00", "E8 A3 4A 14 00"),
    (0x0310E6, "E8 39 74 12 00", "E8 61 49 14 00"),
    (0x0C58AB, "8B 15 A0 37 5B 00", "E8 A9 01 0B 00 90"),
    (0x0C03C0, "E8 EB 7D 00 00 83 C4", "E8 AF 56 0B 00 EB 07"),
    (0x028F30, "E8 3B A2 FD FF", "E8 76 CB 14 00"),
    (0x105CC6, "81 EC B0 00 00 00", "E9 C9 FE 06 00 90"),
    (0x0F3130, "81 EC D8 00 00 00", "E9 6E 2A 08 00 90"),
    (0x00E7C0, "8B 4C 17 10 8D 54 24 44", "E8 2F 74 16 00 90 90 90"),
    (0x00E818, "D9 1D 00 1B 5D 00", "E8 08 74 16 00 90"),
    (0x00E838, "46 81 C5 94 09 00 00", "E8 3D 74 16 00 90 90"),
    (0x00E841, "4E 81 ED 94 09 00 00", "E8 48 74 16 00 90 90"),
    (0x00E7B6, "D8 05 10 63 57 00", "E8 FE 73 16 00 90"),
    (0x0B18D4, "E8 C7 26 01 00", "E8 CC 43 0C 00"),
    (0x0B195F, "D8 8D 88 00 00 00", "D8 0D 98 1F 75 00"),
    (0x0B1974, "D8 8D 8C 00 00 00", "D8 0D 9C 1F 75 00"),
    (0x0B198D, "D8 8D 90 00 00 00", "D8 0D A0 1F 75 00"),
    (0x0A83A1, "E8 7E 01 0B 00", "E8 2C D9 0C 00"),
    (0x0A83B1, "E8 6E 01 0B 00", "E8 1C D9 0C 00"),
    (0x0A83BD, "E8 62 01 0B 00", "E8 10 D9 0C 00"),
    (0x093D41, "E8 DE 47 0C 00", "E8 8C 1F 0E 00"),
    (0x044EA6, "E8 75 FE FF FF", "E8 4B 0E 13 00"),
    (0x04516B, "E8 10 FE FF FF", "E8 8D 0B 13 00"),
    (0x0467E2, "E8 49 FF FF FF", "E8 1D F5 12 00"),
    (0x03D962, "E8 89 FF FF FF", "E8 A4 83 13 00"),
    (0x04685D, "E8 9E FF 05 00 D8 0D 90 67 57 00", "E8 03 F5 12 00 90 90 90 90 90 90"),
    (0x03D9D3, "E8 28 8E 06 00 D8 0D E4 66 57 00", "E8 9A 83 13 00 90 90 90 90 90 90"),
    (0x046AC3, "E8 38 FD 05 00", "E8 84 F2 12 00"),
    (0x03DB45, "E8 B6 8C 06 00", "E8 02 82 13 00"),
    (0x051E0F, "E8 5C 98 00 00", "E8 FE 3E 12 00"),
    (0x0553EF, "E8 DC 65 00 00", "E8 25 09 12 00"),
    (0x0513DC, "D8 81 CC 00 00 00", "E8 D2 49 12 00 90"),
    (0x05153B, "E8 D0 6A 02 00", "E8 EA 47 12 00"),
    (0x05366A, "E8 F1 65 01 00", "E8 CB 26 12 00"),
    (0x053693, "E8 C8 65 01 00", "E8 A2 26 12 00"),
    (0x069D3C, "E8 BF CA 03 00", "E8 0B C0 10 00"),
    (0x03B1AE, "B8 01 00 00 00", "E8 67 AC 13 00"),
    (0x007EA4, "E8 D7 AF FF FF", "E8 D9 DE 16 00"),
    (0x007FFE, "E8 7D AE FF FF", "E8 7F DD 16 00"),
    (0x0080EB, "E8 90 AD FF FF", "E8 92 DC 16 00"),
    (0x008ECC, "E8 AF 9F FF FF", "E8 B1 CE 16 00"),
    (0x01F7F9, "E8 02 70 08 00", "E8 4E 65 15 00"),
    (0x0204B3, "E8 48 63 08 00", "E8 94 58 15 00"),
    (0x01F29A, "8B 4B 30 8B 53 28", "E8 03 6B 15 00 90"),
    (0x04E9D5, "A3 40 BA 6F 00", "E8 13 74 12 00"),
    (0x05CCE8, "D8 0D D8 68 57 00", "E8 EE 90 11 00 90"),
    (0x05CCFC, "D8 0D D8 68 57 00", "E8 DA 90 11 00 90"),
    (0x05B0B1, "E8 2A 52 00 00", "E8 0D AD 11 00"),
    (0x05B0C6, "E8 15 52 00 00", "E8 F8 AC 11 00"),
    (0x05B0DB, "E8 00 52 00 00", "E8 E3 AC 11 00"),
    (0x05C736, "E8 A5 3B 00 00", "E8 88 96 11 00"),
    (0x05C74B, "E8 90 3B 00 00", "E8 73 96 11 00"),
    (0x05C760, "E8 7B 3B 00 00", "E8 5E 96 11 00"),
    (0x05D006, "E8 D5 32 00 00", "E8 B8 8D 11 00"),
    (0x05D01B, "E8 C0 32 00 00", "E8 A3 8D 11 00"),
    (0x05D030, "E8 AB 32 00 00", "E8 8E 8D 11 00"),
    (0x061271, "E8 6A F0 FF FF", "E8 4D 4B 11 00"),
    (0x061286, "E8 55 F0 FF FF", "E8 38 4B 11 00"),
    (0x06129B, "E8 40 F0 FF FF", "E8 23 4B 11 00"),
    (0x062421, "E8 BA DE FF FF", "E8 9D 39 11 00"),
    (0x062436, "E8 A5 DE FF FF", "E8 88 39 11 00"),
    (0x06244B, "E8 90 DE FF FF", "E8 73 39 11 00"),
    (0x026566, "8E", "86"),
    (0x04E85D, "8C", "82"),
    (0x04E9D0, "8C", "82"),
    (0x08AC02, "FF 15 98 61 57 00", "E8 F7 B1 0E 00 90"),
    (0x01F8DB, "E8 20 6F 08 00", "E8 6C 64 15 00"),
    (0x020E15, "E8 E6 59 08 00", "E8 32 4F 15 00"),
    (0x0BBDC5, "8B 44 24 64 50 50", "E8 0D A1 0B 00 90"),
    (0x0BBE56, "33 C0 8B 4C 24 54", "E9 86 A0 0B 00 90"),
    (0x01BE40, "75 EA", "EB EA"),
    (0x01B60F, "E8 CC 07 00 00", "E8 88 14 17 00"),
    (0x016568, "E8 D3 F8 FF FF", "E8 D7 65 17 00"),
    (0x105F33, "8B 4D 08 D9 81 A0 00 00 00", "E9 AE 6D 08 00 90 90 90 90"),
    (0x08AD68, "8A 86 38 02 00 00", "E8 1A 21 10 00 90"),
    (0x08A021, "0F 85 B1 00 00 00", "0F 85 87 2E 10 00"),
    (0x012BFA, "8D 04 96 83 3C 85 B0 2C 5D 00 FF 75 38 8B 0D A4 BA 6F 00 8B 15 58 BA 6F 00 89 0C 85 B0 2C 5D 00 52 B9 60 34 5D 00 E8 3B 43 01 00 8B C8 E8 D4 26 01 00 8B 0D 5C BA 6F 00 8D 0C 89 8D 14 8E 89 04 95 E0 2E 5D 00", "8D 34 96 81 FE 8C 00 00 00 73 3A 83 3C B5 B0 2C 5D 00 FF 75 30 8B 0D A4 BA 6F 00 8B 15 58 BA 6F 00 89 0C B5 B0 2C 5D 00 52 B9 60 34 5D 00 E8 33 43 01 00 8B C8 E8 CC 26 01 00 89 04 B5 E0 2E 5D 00 90 90 90 90"),
    (0x0C9EF7, "6A 00 50 FF 51 18", "50 E8 18 28 0C 00"),
    (0x0518E0, "55 8B EC 83 E4 F8 81 EC CC 00 00 00 8B 45 08 53 56 8B 35 D0 B0 73 00 8D 04 40 57 8D 14 80 A1 50 5E 71 00 C1 E2 04 8B 4C 02 24 03 F1 8D 04 CD 00 00 00 00 2B C1 8D 04 40 8B 0C C6 8D 04 C6 49 74 27 49 75 24 8B 48 04 8B 35 68 B1 73 00 8B 78 08 8D 34 CE 8B 4C 31 04 8B 35 20 B1 73 00 8B 0C B9 C1 E1 04 8B 1C 31 EB 06 8B 98 99 00 00 00 C7 44 24 1C 00 00 00 40 8B 4C 24 1C 05 80 00 00 00 C7 44 24 20 00 00 00 40 C7 44 24 24 00 00 00 40 8D BC 24 98 00 00 00 89 08 8B 4C 24 20 89 48 04 8B 4C 24 24 89 48 08 A1 50 5E 71 00 8B 35 D0 B0 73 00 8B 4C 02 24 03 F1 8D 04 CD 00 00 00 00 2B C1 B9 10 00 00 00 8D 04 40 8D 74 C6 10 F3 A5 8B 0D 50 5E 71 00 33 FF 8B 4C 0A 24 8D 04 CD 00 00 00 00 2B C1 8D 14 40 A1 D0 B0 73 00 03 C1 8D 4C D0 50 8B 54 D0 50 89 54 24 5C 8B 15 68 35 6C 00 8B 41 04 89 44 24 60 8B 04 95 18 35 6C 00 8B 49 08 8B 15 50 9B 71 00 89 4C 24 64 8D 0C 40 C1 E1 04 2B C8 8D 44 CA 08 8B 4C CA 08 89 4C 24 68 8B 50 04 89 54 24 6C 8B 40 08 89 44 24 70 8D 04 DD 00 00 00 00", "E8 8B AB 13 00 89 1D C4 1F 75 00 89 2D C8 1F 75 00 A1 F8 5F 57 00 83 F8 02 72 2C E8 28 00 00 00 74 25 A1 F8 5F 57 00 89 E9 0F AF C8 0F AF C3 51 50 51 50 E8 D4 AC 13 00 85 C0 58 59 74 09 89 C3 89 CD A3 CC 1F 75 00 C3 56 57 81 EC 08 02 00 00 89 E6 8D BC 24 04 01 00 00 68 04 01 00 00 56 6A 00 FF 15 20 61 57 00 68 78 19 45 00 FF 15 A0 60 57 00 68 04 01 00 00 57 50 FF 15 20 61 57 00 91 E3 08 49 80 3C 0F 5C 75 F7 41 39 C9 F3 A6 8D A4 24 08 02 00 00 5F 5E C3 44 44 52 41 57 2E 44 4C 4C 00 5A 80 3D A0 37 5B 00 08 75 15 83 25 CC 1F 75 00 00 FF 35 9C 37 5B 00 FF 35 98 37 5B 00 EB 0C FF 35 C8 1F 75 00 FF 35 C4 1F 75 00 50 52 FF 61 54 68 B0 08 74 00 52 50 FF 51 30 85 C0 75 32 39 05 CC 1F 75 00 74 2A A1 B0 08 74 00 A3 D0 1F 75 00 68 40 60 00 00 FF 35 9C 37 5B 00 FF 35 98 37 5B 00 E8 18 31 07 00 83 C4 0C A3 B0 08 74 00 31 C0 C2 04 00 8B 15 D0 1F 75 00 85 D2 74 1B 50 6A 00 68 00 00 00 01 6A 00 FF 35 B0 08 74 00 6A 00 52 8B 0A FF 51 14 58 8B 08 6A 01 6A 00 50 FF 51 2C C3"),
    (0x0C58BB, "8B 15 9C 37 5B 00 52 8B 15 98 37 5B 00 52 50 FF 51 54", "E8 C2 C0 F8 FF 90 90 90 90 90 90 90 90 90 90 90 90 90"),
    (0x0C5206, "52 50 FF 51 30", "E8 A7 C7 F8 FF"),
    (0x0C429F, "6A 01 6A 00 50 FF 51 2C", "E8 51 D7 F8 FF 90 90 90"),
    (0x000248, "08 44 1C 00", "00 50 1C 00"),
    (0x0001F8, "4A 44 17 00", "00 50 17 00"),
    (0x000220, "64 64 01 00", "00 70 01 00"),
    (0x00023C, "40 00 00 40", "40 00 00 60"),
    (0x0CD478, "68 70", "EB B6"),
    # Use the 4:3 reference width for the viewport and the HUD.
    (0x0C0E57, "DA 35 98 37 5B 00", "DA 35 38 1F 75 00"),
    (0x07CDD1, "DA 35 98 37 5B 00", "DA 35 38 1F 75 00"),
    (0x07FE55, "DB 05 98 37 5B 00", "DB 05 38 1F 75 00"),
    (0x080534, "DB 05 98 37 5B 00", "DB 05 38 1F 75 00"),
    # Texture memory crash fix: skip the probe and report 64 MB.
    (0x0BC0F0, "B8 00 10 00 00 E8 06 D3 09 00 53", "C7 81 A1 02 00 00 00 00 00 04 C3"),
]:
    old, new = bytes.fromhex(old), bytes.fromhex(new)
    if data[offset:offset + len(old)] != old and data[offset:offset + len(new)] != new:
        raise RuntimeError(f"Unexpected bytes at 0x{offset:X}. Wrong executable version?")
    data[offset:offset + len(new)] = new

# The horizontal view comes from the added code. v1.2.0 and older changed the
# values in these instructions, so only their first bytes are checked.
for offset, opcode, new in [
    (0x0C0E8A, "C7 46 14", "E8 84 48 0B 00 90 90"),
    (0x0C0E96, "C7 46 1C", "90 90 90 90 90 90 90"),
]:
    new = bytes.fromhex(new)
    if data[offset:offset + 3] != bytes.fromhex(opcode) and data[offset:offset + len(new)] != new:
        raise RuntimeError(f"Unexpected bytes at 0x{offset:X}. Wrong executable version?")
    data[offset:offset + len(new)] = new

output_path.write_bytes(data)
print(f"Patched {input_path} -> {output_path}")
```

Run it like this. Add a resolution such as `2560x1440` at the end to fix it instead of following the display:

```bash
python3 patch_spel.py spel.dat spel_patched.dat
```

Then install:

```bash
cp spel_patched.dat /path/to/A2Racer4/spel.dat
```

### Step 4: verify the patch

```bash
objdump -D -Mintel --start-address=0x4c0e57 --stop-address=0x4c0e9d spel_patched.dat
```

Check that the `fidiv` line points to `0x751f38`, that a `call` sits at `0x4c0e8a`, and that `0x4c0e96` holds `nop`s.

Check the crash fix as well:

```bash
objdump -D -Mintel --start-address=0x4bc0f0 --stop-address=0x4bc0fb spel_patched.dat
```

It should store `0x4000000` at `[ecx+0x2a1]` and return.

### Step 5: change `menu.exe`

Back up `menu.exe` and change it as in Step 8 for Windows:

```python
from pathlib import Path

menu = Path("menu.exe")
data = bytearray(menu.read_bytes())
for offset, old, new in [
    (0x0A5154, "E8 7F FE FF FF 84 C0 74 08", "90 90 90 90 90 90 90 90 90"),
    (0x05E94B, "79", "EB"),
    (0x05EACB, "71", "EB"),
]:
    old, new = bytes.fromhex(old), bytes.fromhex(new)
    if data[offset:offset + len(new)] == new:
        continue
    if data[offset:offset + len(old)] != old:
        raise RuntimeError(f"Unexpected bytes at 0x{offset:X}. Wrong menu.exe version?")
    data[offset:offset + len(old)] = new
menu.write_bytes(data)
```

### Step 6: change `A2Racer4.exe`

Back up `A2Racer4.exe` and change it as in Step 9 for Windows. `launcher_patch.bin` is the code from [`A2Racer4Fixes_source/launcher_patch.asm`](A2Racer4Fixes_source/launcher_patch.asm), built with `nasm -f bin -o launcher_patch.bin launcher_patch.asm`, or the 179 bytes from Patch part 15 saved as a file:

```python
from pathlib import Path

launcher = Path("A2Racer4.exe")
code = Path("launcher_patch.bin").read_bytes()
data = bytearray(launcher.read_bytes())
for offset, old, new in [
    (0x0001F0, bytes.fromhex("F7 48 00 00"), bytes.fromhex("00 50 00 00")),
    (0x0055BB, bytes.fromhex("FF 15 14 60 40 00"), bytes.fromhex("E8 40 03 00 00 90")),
    (0x005900, bytes(len(code)), code),
]:
    if data[offset:offset + len(new)] == new:
        continue
    if data[offset:offset + len(old)] != old:
        raise RuntimeError(f"Unexpected bytes at 0x{offset:X}. Wrong A2Racer4.exe version?")
    data[offset:offset + len(old)] = new
launcher.write_bytes(data)
```

### Step 7: check the overlay `.ini` files

As Step 10 for Windows.

## Values for other resolutions

The added code calculates these: the reference denominator at startup, the clip values when it sets up the viewport, and the HUD shift each time it reads a `Position`:

| Resolution | Reference denominator | dvClipX | dvClipWidth | HUD shift |
|---|---|---:|---:|---:|
| 1280×1024 | 1365 | -0.9375 | 1.875 | -20 |
| 1600×1200 | 1600 | -1.0 | 2.0 | 0 |
| 1680×1050 | 1400 | -1.2 | 2.4 | +65 |
| 1920×1080 | 1440 | -1.3333 | 2.6667 | +108 |
| 2560×1440 | 1920 | -1.3333 | 2.6667 | +108 |
| 3440×1440 | 1920 | -1.7917 | 3.5833 | +256 |
| 5120×1440 | 1920 | -2.6667 | 5.3333 | +539 |

## Overlay files

The HUD uses separate configuration files, `overlay*.ini`, on a 640×480 canvas. Since v1.3.0 they stay as the game ships them. The three calls that read a `Position` (`0x0047FDCF`, `0x0047FF43` and `0x00480610`) go through `read_position` in the added code, which changes only the `x` it just read:

```text
shift = (0.75 × W / H - 1) × 320 / 0.99, rounded
```

- **Add the shift:** every section with `Parent = Speedometer`, and `STRING_RACE_TIME_VALUE`, `STRING_CUR_LAP` and `STRING_CUR_POS`.
- **Subtract the shift:** every section with `Parent = Communicator`, and every `OVL_PORTRAITS_*` and `PLAYER_*`.
- **Leave alone:** everything else, including `Scale`.

## Troubleshooting

### The screen goes black and the game crashes when a race starts

That is the texture memory probe overflowing on a modern graphics card (more than ~128 MB of VRAM). Check that the bytes at `0x0BC0F0` are `C7 81 A1 02 00 00 00 00 00 04 C3`; see [Patch part 4](#patch-part-4-texture-memory-crash-fix).

### Objects have black edges or black boxes around them

That is the game's color key on a current driver. Check the changes in [Patch part 6](#patch-part-6-transparency-fix).

### The game asks for the CD

Check both changes in [Patch part 7](#patch-part-7-cd-check-removal). The menu and the race each have their own check.

### The menu stops with an error at startup

If Windows has been running for 25 to 50 days, check the two `menu.exe` changes in [Patch part 14](#patch-part-14-a-long-windows-uptime). Restarting Windows, with Fast Startup off, also helps.

### The race stops with "Unhandled exception!"

Most likely Direct3D refused the race's 3D device, see [Patch part 16](#patch-part-16-a-refused-direct3d-device). Since v1.5.5 the box says "Could not create HAL device" with the reason instead. On Windows 11 with a display above 2048 pixels, see [Patch part 17](#patch-part-17-displays-above-2048-pixels). To log every step, set `DEBUGON=1` under `[HELPDESK]` in `raser.ini`. The game then writes `debug.txt` in its folder. If the game is in `C:\Program Files` or `C:\Program Files (x86)`, Windows may keep its own copies of `raser.ini` and `debug.txt` under `%LOCALAPPDATA%\VirtualStore`.

### The race stops with "pointer is not a dd object"

Direct3D refused the display's size, and no smaller mode either. Check the second block of code at `0x18C470` and the rows for `0x000220` and `0x00023C` in [All added and changed bytes](#all-added-and-changed-bytes), see [Patch part 17](#patch-part-17-displays-above-2048-pixels). A fixed resolution from the patcher goes through the same check.

### With the 3D card off, the race stops with "could set entries"

Check the row for `0x0C9EF7`, see [Patch part 18](#patch-part-18-the-8-bit-palette). On Windows 11 the race then runs, but its 3D stays black with this setting, with or without the patch. Turn the 3D card on.

### Under Wine the menu stays black for a few seconds

Check the three `A2Racer4.exe` changes in [Patch part 15](#patch-part-15-the-launchers-wait). They only help when the game starts through `A2Racer4.exe`.

### The game stops with "could not set display mode"

The display's current resolution is not available at 32-bit color, or at 16-bit color on Windows XP and older. Run the patcher again and type a fixed resolution that is.

### Cars lift up or lose all speed

Check the rows for the timer, the world time, the traffic mass, the driving force, the pedals, the hung car, the contact check and the object move in [All added and changed bytes](#all-added-and-changed-bytes). See [Patch part 12](#patch-part-12-contacts-that-outlive-their-triangle), [Patch part 9](#patch-part-9-car-physics) and [Patch part 11](#patch-part-11-cars-that-get-hung-up). A collision can still throw a car, and the Enter reset can drop your car on top of another one.

### The countdown before the race is missing

Check that the instructions at file offsets `0x0C0E57`, `0x07CDD1`, `0x07FE55` and `0x080534` point to `0x00751F38`. See [Patch part 2](#patch-part-2-43-aspect-denominator).

### Surfaces flicker where they meet

The Z-buffer is still 16 bits. Check that the call at file offset `0x0C0679` goes to `create_zbuffer`. Windows XP and older keep 16 bits on purpose, see [Patch part 8](#patch-part-8-deeper-z-buffer).

### The game still opens in the old resolution

Check that the call at file offset `0x0582AA` goes to `startup`, and that the two values after the added code are `0` or the resolution you want.

### The 3D image is stretched

Check the `fidiv` patch at `0x0C0E57`. It must divide by the 4:3 reference denominator at `0x00751F38`, not by the actual width.

### The 3D image is zoomed or cropped

Check that file offset `0x0C0E8A` holds the call to `set_horizontal_view` followed by `90 90`, and `0x0C0E96` seven `90`. See [Patch part 3](#patch-part-3-horizontal-clip-range).

### The HUD is stretched or misplaced

Elements too far out or too far in mean the `overlay*.ini` files are not the game's own, so they move twice. Elements where they would be at 4:3 mean the three "HUD position read" rows are missing. A squashed HUD means the three HUD changes in [Patch part 5](#patch-part-5-hud-proportions) are missing.

### Finish-result text position does not move through `.ini`

The finish positions are placed by the game itself, in `FUN_00493A40`. Their `Position` in `overlay*.ini` is 0,0 and `Visible` is false, and the patch doesn't move them. Where the game puts them at other screen shapes wasn't checked.
