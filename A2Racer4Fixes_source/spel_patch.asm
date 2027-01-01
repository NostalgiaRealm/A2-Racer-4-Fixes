; Code added to spel.dat, in unused space at the end of the code section. Source
; for the bytes in A2Racer4Fixes.go and win32/A2Racer4Fixes_32bit.c.
;   nasm -f bin -o spel_patch.bin spel_patch.asm
;
; Screen resolution: at startup the game takes the resolution of the display,
; or the one fixed by the patcher, and fills in everything that depends on it.
; This happens in memory only, so no file changes when the display changes.
;
; Transparency:
; The game marks transparent texels with a color key on 16-bit textures. On some
; current drivers that shows black around objects. This code switches textures to
; a 16-bit format with alpha, clears alpha only on transparent texels, discards
; them with the alpha test and turns the color key off. Key and alpha test together
; broke all 3D on a Radeon 760M.
;
; Car physics:
; The physics world steps at a fixed 66 Hz, but the game sets forces once per frame,
; and it kept its time in a float. See the code at the end for what that broke.
;
; Frame rate:
; The AI, the camera and many effects also count per frame what they mean per second.
; From 25 frames per second up they now do what they did at 25.
;
; Direct3D device:
; When Direct3D refused both the hardware and the software device, the game went on
; without one and stopped with "Unhandled exception!". It now says why. When the hardware
; device is refused because the deeper Z-buffer isn't in video memory, it tries once more
; with the game's own 16-bit Z-buffer.
;
; Passing remarks:
; The T key makes the player's racer say a remark for passing someone. Barbarally never
; said one, and Tommy and James only some of theirs. See "Passing remarks" in the second part.
;
; Communicator photo:
; After the dashboard was switched off and on with the 5 key, the message on screen had
; lost its photo. See "Communicator photo" in the second part.
;
; Communicator, message while the panel leaves:
; A message that arrived in the 3 seconds the panel slides away was never shown. See the
; note of the same name in the second part.
;
; Section log (no added code, see the patcher's "section log" row at 0x412BFA):
; The end of FUN_004128A0 logs the player's position and damage per twentieth of the race
; in two tables of 7 racers. The truck of the car update is car 7, and its damage landed
; in the police radio's lists behind the tables. An index of 7 * 20 or more is not logged.
;
; Large displays:
; On Windows 11 (seen on a Radeon RX 6700 XT and reported on an RX 7900 XTX) Direct3D
; refuses any render target wider or taller than 2048 pixels with DDERR_INVALIDOBJECT,
; through IDirect3D2 and IDirect3D7 alike, at 16 and at 32 bits, with any Z-buffer. So
; the race could not start at 2560x1440, 4K or on an ultrawide display, while 640x480 to
; 2048x2048 ran. Wine has no such limit. The code in the second part below asks Direct3D
; at startup whether it accepts a target of the display's size, and when it doesn't, picks
; the largest mode of the same shape that it does accept.
;
; 8-bit palette:
; With "3D kaart" off the game runs in an 8-bit mode with a palette. On Windows 11 the
; emulation of 8-bit modes makes IDirectDrawPalette::SetEntries fail with E_FAIL whenever
; the entries sent are the same as those of the previous call, on a palette that is set on
; a surface, although the palette does hold them. The game sends its palette twice at the
; start of a race and stopped with "could set entries (undefined error condition)". Its
; SetEntries wrapper now reads the entries back after that error and accepts the call when
; the colors already match.
;
; The first part sits in the unused end of the code section, the second in the unused end
; of the .rdata section (VA 0x58C470 to 0x58D000), which the patcher marks executable, and
; the third is the 6 bytes that redirect the SetEntries call at VA 0x4C9EF7, and the fourth,
; from v1.6.0, sits in a function that nothing calls, at VA 0x4518E0. The four parts follow
; each other in the output file: the first is 2808 bytes, the third 6 bytes.

bits 32
org 0x575500

%define device_ptr    dword [0x73b4b4]  ; IDirect3DDevice2 *
%define cur_format    dword [0x73b82e]  ; selected texture format index
%define alpha_format  dword [0x73b826]  ; 16BPP_ALPHA format index, -1 if none
%define format_array  dword [0x73b7d8]  ; 0xb0-byte entries, DDPIXELFORMAT at +0x48
%define alpha_mask    dword [0x7409a8]  ; 0 unless current masks have alpha
%define blend_cache   dword [0x73b505]  ; cached D3DRENDERSTATE_TEXTUREMAPBLEND

%define screen_width  dword [0x5b3798]  ; the current display mode
%define screen_height dword [0x5b379c]
%define screen_depth  dword [0x5b37a0]
%define reference_width dword [REFERENCE_WIDTH]

SELECT_FORMAT equ 0x4c2b90
INIT_MAIN     equ 0x4580e0
READ_VECTOR   equ 0x480f70
READ_INI_TEXT equ 0x4c3d10
PARENT_KEY    equ 0x5aa034

GetModuleHandleA equ 0x5760a0           ; import table slots
GetProcAddress   equ 0x5760fc
DirectDrawCreate equ 0x576008
IID_IDIRECT3D2   equ 0x578d50           ; the game's copy of the GUID
GetModuleFileNameA equ 0x576120
GetSystemMetrics equ 0x5761f4
GetVersion       equ 0x5760ac
GetTickCount     equ 0x576198
QueryPerformanceCounter equ 0x576058
timeGetTime      equ 0x576250

GAME_TIMER_UPDATE equ 0x4a6700
GAME_TIMER_OBJECT equ 0x7128b0
GAME_TIME_STEP    equ 0x4a6800          ; returns the time step in st0
TIMER_FREQUENCY   equ 4                 ; float, in the timer object
TIMER_SECONDS     equ 8                 ; float
TIMER_STEP        equ 12                ; float

FLOAT_TO_INTEGER  equ 0x558524          ; takes st0, rounds toward zero, returns eax
CONVERT_COLOR     equ 0x4c81b0          ; color, its depth; returns the pixel in 16 bits
CONVERT_COLOR_FULL equ 0x4c7ee0         ; 24-bit color; returns the whole pixel
STEP_WORLD_UNTIL  equ 0x4f8380          ; ecx = world, double on the stack
NORMALIZE_VECTOR  equ 0x4f9680          ; ecx = vector, returns its old length in st0
FLOAT_ONE         equ 0x576318
FORCE_SET_CONTINUE equ 0x4a5cbe
TRAILER_PUSH_CONTINUE equ 0x4a97f6
IMAGE_FORMAT      equ 0x5c                ; pixel format, on the stack in image_pixel
FORMAT_BITS       equ 12                ; depth, in the pixel format
WHEEL_TIMER       equ 0x403170          ; ecx = controls, physics object on the stack
RESET_CAR         equ 0x40e5a0          ; car, its place on the road, 0
RACER_CONTROLS    equ 0x5cea7c          ; the controls of the first racer
ERROR_TEXT        equ 0x4bb290          ; text for a DirectDraw or Direct3D error, takes the error
GAME_LOG          equ 0x4c3fa0          ; writes a format and its values to debug.txt
MAKE_ZBUFFER      equ 0x4c0610          ; the game's Z-buffer: focus, depth, width, height
MAKE_DEVICE       equ 0x4bbc50          ; thiscall, the device's GUID by value, returns the HRESULT
DEVICE_MADE       equ 0x4bbed4          ; where FUN_004BBD40 goes on once it has a device
HAL_GUID          equ 0x578d40          ; IID_IDirect3DHALDevice, the game's copy
BACK_SURFACE      equ 0x7408b0          ; the surface the game draws a frame on
MAKE_SURFACE      equ 0x4c4b00          ; cdecl: width, height, caps; returns the surface or stops with an error
SUPERSAMPLE_LEVEL equ 0x575ff8          ; right after the fixed resolution: 0, or 2 from the patcher
Z_SURFACE         equ 0x73b774          ; the Z-buffer
Z_ATTACHED        equ 0x73b77c
FATAL_ERROR       equ 0x4c4150          ; shows a format in the game's "Fout" box and quits
D3DEV_FILE        equ 0x5b21a8          ; "C:\Work\DX3D\D3dev.cpp"
HAL_ERROR_FORMAT  equ 0x5b2238          ; "(%s):%d Could not create HAL device: %s,%d"
RACER_CONTROLS_SIZE equ 0x294
CAR_TABLE         equ 0x715e50
OBJECT_TABLE      equ 0x73b0d0
CONTACT_RECHECK   equ 0x60              ; byte in a contact: is it still over its triangle?
CONTACT_STATE_CONTINUE equ 0x505ccc
REMOVE_CONTACTS   equ 0x4f2910          ; ecx = object, 1 on the stack
MOVE_OBJECT_CONTINUE equ 0x4f3136
CONTACT_NORMAL_CONTINUE equ 0x505f3c
CORNER_IN_WORLD   equ 0x50a110          ; FUN_0050A110: edge, its object's frame, result (3 doubles)
WAYPOINT_UNLINK   equ 0x4a7020          ; car; takes it off the list of the waypoint it is on
WAYPOINT_TABLE    equ 0x715eb8
WAYPOINT_COUNT    equ 0x715ebc
RESET_HEIGHT      equ 0x576310          ; float 20, how high above the road the reset puts a car
SECTION_COUNT     equ 0x715f04
RESET_STAMP       equ 0x5d1b00          ; float, when the last reset took place
ENTER_RESET_RETURN equ 0x44d70a         ; where the Enter key's call of the reset returns
FLOAT_FIVE        equ 0x576308
FLOAT_TEN         equ 0x576358
SKID_ADD_SECTION  equ 0x444d20
PATH_TABLE        equ 0x709f10          ; the fixed paths of a stage, 0x340 bytes each
PATH_POINT_COUNT  equ 0x0c              ; in a path
PATH_POINTS       equ 0x14              ; in a path, 16 bytes each: x, y, z
PATH_DRIVE        equ 0x415e40          ; FUN_00415E40: car, its controls
ROTATE_VECTOR     equ 0x4b42a0          ; result, vector, matrix; returns the result
PUSH_CAR          equ 0x4a9830          ; ecx = car, the push and its point by value
SKID_FADE         equ 0x444f80
TYRE_SMOKE_FADE   equ 0x446730
DAMAGE_SMOKE_FADE equ 0x43d8f0
MUD_SPRAY         equ 0x45b670
WATER_SPRAY       equ 0x45b9d0
ANIMATION_STEP    equ 0x469c60
PICKUP_FADE       equ 0x478010
PARTICLE_RANDOM   equ 0x4602e0
ADD_BRAKE         equ 0x402e80
TURBO_STAMP       equ 0x6fba40          ; GetTickCount, when the tank last lost a unit

; Free memory after the game's data, in the last page of its data section.
LAST_FRAME   equ 0x751f00               ; counter at the start of the last frame
QPC_START    equ 0x751f10               ; counter when the game started
TICKS_START  equ 0x751f18               ; the same for timeGetTime
LAST_COUNT   equ 0x751f20               ; double, counter at the last timer update
WORLD_TIME   equ 0x751f28               ; double, seconds simulated
GAS_REST     equ 0x751f30               ; float, what the gas pedal value lost to rounding
BRAKE_REST   equ 0x751f34               ; float, the same for the brake
REFERENCE_WIDTH equ 0x751f38            ; 4:3 width for this height
FADE_REST    equ 0x751f3c               ; float, what the fade of a trailer lost to rounding
HUNG_TIMES   equ 0x751f40               ; floats, how long each car has hung, 20 in all
HUNG_TIME_COUNT equ 20
TICK         equ 0x751f90               ; byte, 1 in a frame where a tick of 25 Hz falls
TICK_REST    equ 0x751f94               ; float, time since the last tick
CAMERA_K     equ 0x751f98               ; floats, how far the camera moves this frame, 3 in all
COLOR_SEQUENCE equ 0x751fa4             ; steps through the values of color_round
FLASH_TIME   equ 0x751fa8               ; float, how long the flash of a speed camera has lasted
TICK_BASE    equ 0x751fac               ; GetTickCount when the communicator first asked, minus 1
HAL_ERROR    equ 0x751fb0               ; why Direct3D refused the hardware device
Z_DEPTH      equ 0x751fb4               ; depth of the Z-buffer create_zbuffer made last
Z_ONLY_16    equ 0x751fb8               ; byte, 1 once a deeper Z-buffer cost the hardware device
VIRTUAL_PROTECT equ 0x751fbc            ; VirtualProtect, looked up by unlock_d3d
REAL_WIDTH   equ 0x751fc4               ; the display mode, which with supersampling is smaller than the game's size
REAL_HEIGHT  equ 0x751fc8
SUPERSAMPLE  equ 0x751fcc               ; not 0 while the game draws on a larger surface
REAL_BACK    equ 0x751fd0               ; the back buffer of the screen, when the game draws on a larger surface

MODE_COUNT    equ 9                     ; the current mode, the 16-bit and the 24-bit entries

STATE_ALPHATESTENABLE  equ 0x0f
STATE_TEXTUREMAPBLEND  equ 0x15
STATE_ALPHAREF         equ 0x18
STATE_ALPHAFUNC        equ 0x19
STATE_COLORKEYENABLE   equ 0x29
STATE_ALPHABLENDENABLE equ 0x1b
TBLEND_MODULATE        equ 2
TBLEND_MODULATEALPHA   equ 4
CMP_GREATER            equ 5

%macro set_state 2
    push %2
    push %1
    mov eax, device_ptr
    push eax
    mov ecx, [eax]
    call [ecx+0x5c]
%endmacro

; Replaces the CALL to the format selector in the 3D init function.
; __cdecl, one argument: 3 selects 16BPP_RGB, 4 selects 16BPP_ALPHA.
select_texture_format:
    cmp dword [esp+4], 3
    jne .go
    mov eax, alpha_format
    cmp eax, -1
    je .go
    imul eax, eax, 0xb0
    add eax, format_array
    cmp dword [eax+0x54], 16            ; ddpf.dwRGBBitCount
    jne .go
    mov dword [esp+4], 4
    set_state STATE_ALPHAREF, 0
    set_state STATE_ALPHAFUNC, CMP_GREATER
    set_state STATE_ALPHATESTENABLE, 1
    set_state STATE_COLORKEYENABLE, 0
.go:
    mov eax, SELECT_FORMAT
    jmp eax

; Replaces the end of the 24-bit color converter (FUN_004c7ee0).
convert_24bit_end:
    add eax, esi
    pop esi
    pop ebx
    jmp set_alpha

; Replaces the end of the palette color converter (FUN_004c81b0, case 8).
convert_palette_end:
    pop ebx
    add eax, esi
    pop esi
; Only the transparent color converts to 0: the converters move any other
; color that lands on 0 off it.
set_alpha:
    test eax, eax
    jz .done
    or eax, alpha_mask
.done:
    ret

; Replace SetRenderState(device, ALPHABLENDENABLE, value) at every site that
; switches blending. Same stack contract as the COM call: three arguments,
; callee cleans up, returns the HRESULT.
;
; D3DTBLEND_MODULATE takes alpha from a texture that has alpha, ignoring vertex
; alpha, so blended draws need MODULATEALPHA to keep their translucency.
blend_keep_test:
    mov edx, 1
    jmp short blend_common
; For blended draws where alpha 0 can still be visible: the inverted blend of
; skidmarks and radar (fresh marks have alpha 0), and objects, whose blend modes
; include ONE/INVSRCCOLOR. Turning blending off turns the test back on.
blend_test_off:
    mov edx, [esp+12]
    test edx, edx
    setz dl
    movzx edx, dl
blend_common:
    push edx                            ; alpha test value
    push dword [esp+16]                 ; value
    push STATE_ALPHABLENDENABLE
    push dword [esp+16]                 ; device
    mov eax, [esp]
    mov ecx, [eax]
    call [ecx+0x5c]
    pop edx
    push eax                            ; keep the HRESULT
    mov eax, cur_format
    cmp eax, alpha_format
    jne .done
    push edx
    push STATE_ALPHATESTENABLE
    push dword [esp+16]                 ; device
    mov eax, [esp]
    mov ecx, [eax]
    call [ecx+0x5c]
    cmp blend_cache, TBLEND_MODULATE    ; the flash effect uses COPY: leave it
    jne .done
    mov eax, [esp+16]                   ; value
    neg eax
    sbb eax, eax
    and eax, TBLEND_MODULATEALPHA - TBLEND_MODULATE
    add eax, TBLEND_MODULATE
    push eax
    push STATE_TEXTUREMAPBLEND
    push dword [esp+16]                 ; device
    mov eax, [esp]
    mov ecx, [eax]
    call [ecx+0x5c]
.done:
    pop eax
    ret 12

; Replaces the call to IDirect3DViewport2::Clear, which clears the Z-buffer every
; frame. Same stack contract as the COM call: four arguments, callee cleans up,
; returns the HRESULT. A clear should not depend on the alpha test, so the test is
; off meanwhile. This alone did not fix the Radeon 760M, but the build confirmed
; there includes it and no build without it has been tried.
viewport_clear:
    mov eax, cur_format
    cmp eax, alpha_format
    jne .plain
    push eax                            ; room for the current alpha test value
    push esp
    push STATE_ALPHATESTENABLE
    mov eax, device_ptr
    push eax
    mov ecx, [eax]
    call [ecx+0x58]                     ; GetRenderState
    set_state STATE_ALPHATESTENABLE, 0
    push dword [esp+20]                 ; flags
    push dword [esp+20]                 ; rectangles
    push dword [esp+20]                 ; count
    push dword [esp+20]                 ; viewport
    mov eax, [esp]
    mov ecx, [eax]
    call [ecx+0x30]
    pop edx                             ; the saved alpha test value
    push eax                            ; keep the HRESULT
    set_state STATE_ALPHATESTENABLE, edx
    pop eax
    ret 16
.plain:
    mov eax, [esp+4]
    mov ecx, [eax]
    jmp [ecx+0x30]

; Replaces the call to the game's init function in WinMain, whose two arguments
; stay on the stack.
startup:
    pushad
    push user32_name
    call [GetModuleHandleA]
    mov esi, eax
    test esi, esi
    jz .aware
    ; With Windows display scaling above 100%, Windows would otherwise scale what
    ; this process sees and shows only part of the picture. Not there before Vista.
    push dpi_aware_name
    push esi
    call [GetProcAddress]
    test eax, eax
    jz .aware
    call eax
.aware:
    mov ebx, [fixed_width]
    mov ebp, [fixed_height]
    test ebx, ebx
    jnz .fill
    sub esp, 156                        ; DEVMODEA
    mov edi, esp
    mov ecx, 39
    xor eax, eax
    rep stosd
    mov word [esp+36], 156              ; dmSize
    test esi, esi
    jz .metrics
    push enum_settings_name             ; spel.dat does not import it
    push esi
    call [GetProcAddress]
    test eax, eax
    jz .metrics
    push esp
    push -1                             ; ENUM_CURRENT_SETTINGS
    push 0                              ; the primary display
    call eax
    test eax, eax
    jz .metrics
    mov ebx, [esp+108]                  ; dmPelsWidth
    mov ebp, [esp+112]                  ; dmPelsHeight
    test ebx, ebx
    jz .metrics
    test ebp, ebp
    jnz .got
.metrics:
    push 0                              ; SM_CXSCREEN
    call [GetSystemMetrics]
    mov ebx, eax
    push 1                              ; SM_CYSCREEN
    call [GetSystemMetrics]
    mov ebp, eax
.got:
    add esp, 156
.fill:
    call supersample_size               ; choose_resolution, which may lower ebx and ebp and sets esi to mode_entries
    mov ecx, MODE_COUNT
.next_mode:
    lodsd
    mov [eax], ebx
    mov [eax+4], ebp
    loop .next_mode
    lea eax, [ebp*4+1]                  ; (height * 4 + 1) / 3
    xor edx, edx
    mov ecx, 3
    div ecx
    mov reference_width, eax
    popad
    jmp INIT_MAIN

; Replaces the two instructions that set the horizontal view in the viewport
; setup: with the vertical view fixed at +-0.75, +-0.75*width/height gives square
; pixels, and exactly +-1 at 4:3.
set_horizontal_view:
    push eax
    mov eax, screen_width
    lea eax, [eax+eax*2]
    push eax
    fild dword [esp]                    ; 3 * width
    mov eax, screen_height
    shl eax, 2
    mov [esp], eax
    fidiv dword [esp]                   ; / (4 * height)
    pop eax
    fld st0
    fchs
    fstp dword [esi+0x14]               ; x = -0.75 * width / height
    fadd st0, st0
    fstp dword [esi+0x1c]               ; width = 1.5 * width / height
    pop eax
    ret

; Replaces the call that reads an overlay element's Position. Same contract as
; that function: this in ecx, three arguments, callee cleans up. Elements attached
; to a screen edge move to that edge. The overlay files stay as they are.
read_position:
    push dword [esp+12]                 ; x, y, z
    push dword [esp+12]                 ; key
    push dword [esp+12]                 ; section
    call READ_VECTOR
    test al, al
    jz .out
    push eax                            ; keep the result
    mov eax, [esp+8]                    ; section
    mov eax, [eax+4]                    ; its text
    test eax, eax
    jz .keep
    call hud_edge
    test eax, eax
    jz .keep
    push eax
    call hud_shift
    pop ecx
    imul eax, ecx
    push eax
    fild dword [esp]
    pop eax
    mov ecx, [esp+16]                   ; x, y, z
    fadd dword [ecx]
    fstp dword [ecx]
.keep:
    pop eax
.out:
    ret 12

; How far HUD elements attached to a screen edge move, in the game's HUD units.
; The game places HUD x at x*0.99/320-1 in view space, and the view reaches
; +-0.75*width/height, so the edges move by (0.75*width/height-1)*320/0.99, which
; is 0 at 4:3. Returns it in eax, rounded.
hud_shift:
    mov eax, screen_width
    lea eax, [eax+eax*2]
    mov ecx, screen_height
    lea edx, [ecx*4]
    sub eax, edx
    imul eax, eax, 8000
    imul ecx, ecx, 99
    mov edx, ecx
    shr edx, 1
    test eax, eax
    jns .positive
    neg edx
.positive:
    add eax, edx
    cdq
    idiv ecx
    ret

; Which screen edge a HUD element is attached to: -1 left, 1 right, 0 for elements
; that stay centered or that the game places itself. Section name in eax, result
; in eax.
hud_edge:
    push esi
    push edi
    mov esi, eax
    sub esp, 64
    mov edx, esp
    push 64
    push edx
    push PARENT_KEY
    push esi
    call READ_INI_TEXT
    add esp, 16
    mov eax, esp
    mov edi, text_speedometer
    call text_equals
    jz .right
    mov eax, esi
    mov edi, text_race_time
    call text_equals
    jz .right
    mov eax, esi
    mov edi, text_cur_lap
    call text_equals
    jz .right
    mov eax, esi
    mov edi, text_cur_pos
    call text_equals
    jz .right
    mov eax, esp
    mov edi, text_communicator
    call text_equals
    jz .left
    mov eax, esi
    mov edi, text_portraits
    call text_starts_with
    jz .left
    mov eax, esi
    mov edi, text_player
    call text_starts_with
    jz .left
    xor eax, eax
    jmp short .done
.right:
    mov eax, 1
    jmp short .done
.left:
    or eax, -1
.done:
    add esp, 64
    pop edi
    pop esi
    ret

; Does the text in eax equal the uppercase text in edi, ignoring case? ZF set if
; so. Changes eax and ecx.
text_equals:
    call text_starts_with
    jnz .out
    cmp byte [eax], 0
.out:
    ret

; The same for only the start of the text. On a match eax points behind it.
text_starts_with:
    push edi
.next:
    mov cl, [edi]
    test cl, cl
    jz .out
    mov ch, [eax]
    cmp ch, 'a'
    jb .compare
    cmp ch, 'z'
    ja .compare
    sub ch, 32
.compare:
    cmp ch, cl
    jne .out
    inc eax
    inc edi
    jmp short .next
.out:
    pop edi
    ret

; Replaces the call to IDirectDraw::CreateSurface for the Z-buffer: see
; create_zbuffer_deeper in the second part.
create_zbuffer:
    jmp near create_zbuffer_deeper      ; since v1.5.6 in the second part, which remembers the depth
    times 88 - ($ - create_zbuffer) nop   ; nothing after it moves

; Replaces both QueryPerformanceCounter calls of the game timer. That counter runs
; from when Windows started, which only adds a large number that means nothing here.
timer_counter:
    push dword [esp+4]
    call [QueryPerformanceCounter]
    test eax, eax
    jz .out
    mov ecx, [esp+4]
    mov eax, [QPC_START]
    or eax, [QPC_START+4]
    jnz .have_start
    mov eax, [ecx]
    mov [QPC_START], eax
    mov eax, [ecx+4]
    mov [QPC_START+4], eax
.have_start:
    mov eax, [ecx]
    mov edx, [ecx+4]
    sub eax, [QPC_START]
    sbb edx, [QPC_START+4]
    mov [ecx], eax
    mov [ecx+4], edx
    mov eax, 1
.out:
    ret 4

; The same for the timeGetTime calls, for the rare system without that counter.
timer_ticks:
    call [timeGetTime]
    cmp dword [TICKS_START+4], 0
    jne .have_start
    mov [TICKS_START], eax
    mov dword [TICKS_START+4], 1
.have_start:
    sub eax, [TICKS_START]
    ret

; Replaces how both timer functions turn the counter in st0 into time, with the timer
; object in esi. The game kept seconds in a 32-bit float and took the time step from
; that, so the step got noisy the longer the clock had run, and after weeks it was
; negative half of the time, which slows the whole world down and at high frame rates
; stops it. Take the step from the counter itself, so it is always exact.
timer_step:
    fld st0
    fsub qword [LAST_COUNT]
    fdiv dword [esi+TIMER_FREQUENCY]
    fstp dword [esi+TIMER_STEP]
    fst qword [LAST_COUNT]
    fdiv dword [esi+TIMER_FREQUENCY]
    fstp dword [esi+TIMER_SECONDS]
    ret

; Replaces the world step, with the world in ecx and the time step on the stack. It
; added up world time in a float as well, which loses precision over a long session.
world_step:
    fld dword [esp+4]
    mov eax, [esp+4]
    mov [ecx+0x78], eax
    fadd qword [WORLD_TIME]
    fst qword [WORLD_TIME]
    fst dword [ecx+0x74]
    sub esp, 8
    fstp qword [esp]
    mov ecx, [ecx+0x14]
    mov eax, STEP_WORLD_UNTIL
    call eax
    ret 4

; Returns in st0 the share of a whole push that this frame stands for. The game pushes
; traffic and trailers once per frame, with amounts that suit AI_FRAME_RATE frames per
; second: 25, the rate its turbo formula is written for. At a higher frame rate each
; frame gets its share. Below that rate a frame gets one whole push, as it always did.
; Without this traffic drives twice as hard at 50 frames per second, its force sits
; below the centre of mass, and from about 45 frames per second that lifts its nose.
; Keeps all registers.
frame_share:
    push eax
    push ecx
    mov ecx, GAME_TIMER_OBJECT
    mov eax, GAME_TIME_STEP
    call eax
    fmul dword [ai_frame_rate]
    fld1
    fcom st1
    fnstsw ax
    sahf
    jae .use_share
    fxch st1
.use_share:
    fstp st0
    pop ecx
    pop eax
    ret

; Replaces the division that gives the mass, in both functions that drive traffic. They
; use it for every force and push they apply, so this scales all of them.
traffic_mass:
    fdivr dword [FLOAT_ONE]
    call frame_share
    fmulp st1, st0
    ret

; Jumps here from the start of the push that trailers use, which has the push on the
; stack, for the same reason.
trailer_push:
    call frame_share
    fld st0
    fmul dword [esp+4]
    fstp dword [esp+4]
    fld st0
    fmul dword [esp+8]
    fstp dword [esp+8]
    fmul dword [esp+12]
    fstp dword [esp+12]
    push esi
    mov esi, ecx
    mov eax, [esi+0x10]
    push TRAILER_PUSH_CONTINUE
    ret

; Jumps here from where the game stores the force for the driving controller of a car,
; in ecx. Add it to what is waiting instead of replacing that, so nothing gets lost
; when several frames pass between two physics steps. The x and y are on the stack.
force_add:
    mov [esp+16], eax
    fld dword [esp+12]
    fchs
    fadd dword [ecx+0x84]
    fstp dword [ecx+0x84]
    fld dword [esp+8]
    fadd dword [ecx+0x80]
    fstp dword [ecx+0x80]
    fld dword [esp+16]
    fadd dword [ecx+0x88]
    fstp dword [ecx+0x88]
    push FORCE_SET_CONTINUE
    ret

; Replaces the call in the driving controller that checks the length of the force, with
; the force in ecx. That function also normalizes the force, so a force applied at full
; strength once, on the first physics step after each frame, and then as a vector of
; length 1. That is what ties the thrust of traffic, and the turbo of the player and
; the racers, to the frame rate. Apply it once and clear it, at any frame rate.
force_take:
    push ecx
    mov eax, NORMALIZE_VECTOR
    call eax
    pop ecx
    xor eax, eax
    mov [ecx], eax
    mov [ecx+4], eax
    mov [ecx+8], eax
    ret

; Replace the conversion to a whole number in the player's gas and brake pedals, with
; the old value plus this frame's step in st0. Above 300 frames per second that step
; is below 1 and got rounded away, so the pedal did nothing. Keep what is rounded off.
pedal_gas:
    mov ecx, GAS_REST
    jmp short pedal_value
pedal_brake:
    mov ecx, BRAKE_REST
pedal_value:
    fadd dword [ecx]
    fld st0
    mov eax, FLOAT_TO_INTEGER
    call eax
    push eax
    fisub dword [esp]
    pop eax
    fstp dword [ecx]
    ret

; The same for the fade of a trailer, which stopped moving above 128 frames per second.
trailer_fade:
    push ecx
    mov ecx, FADE_REST
    call pedal_value
    pop ecx
    ret

; Replaces reading the depth for the call that sets the display mode. Windows 8 and newer
; have no real 16-bit modes and convert every frame on its way to the screen, and that
; cost grows with the resolution. From Windows Vista on, as for the deeper Z-buffer, ask
; for 32 bits. The game keeps its own depth of 16, and its textures stay 16-bit.
; Since the 8-bit modes keep their own size, the 4:3 reference width of parts 2 and 5 can no
; longer come from the display at startup alone: depth_and_reference in the second part works
; it out again from the mode the game is about to set, and does what this did. These 27 bytes
; keep their place so that nothing after them moves.
display_depth:
    jmp depth_and_reference
    times 27 - ($ - display_depth) nop

; Replaces the conversion and store of one pixel in the game's image loader, with the
; color and its depth on the stack, and the place to write in edi. The loading picture
; is the one image it loads in the format of the screen, and it only knew 16 bits.
image_pixel:
    mov eax, [esp+IMAGE_FORMAT]
    cmp dword [eax+FORMAT_BITS], 32
    je .whole
    push dword [esp+8]
    push dword [esp+8]
    call CONVERT_COLOR
    add esp, 8
    mov [edi], ax
    add edi, 2
    ret 8
.whole:
    push dword [esp+4]
    call CONVERT_COLOR_FULL
    add esp, 4
    mov [edi], eax
    add edi, 4
    ret 8

; Replaces the call that counts how long no wheel has touched anything, in the function that
; drives the player and the racers, with the car's controls in ebp and ecx, its physics object
; on the stack and its offset in the car table in ebx. These cars have their centre of mass at
; the bottom of the body, so a body that lands on an edge, such as the side of a jump ramp, does
; not tip off it. The car then hangs there with its wheels spinning in the air and the game has
; no way out, as the only correction it knows is for a car that spins. Put a car back on the road
; when it stands still for HUNG_TIME seconds, with an axle in the air or tipped over.
hung_check:
    push dword [esp+4]
    mov eax, WHEEL_TIMER
    call eax
    pushad
    mov esi, [esp+36]                   ; the physics object
    xor edx, edx                        ; 1: a front wheel touches, 2: a rear wheel touches
    xor ecx, ecx
.wheel:
    mov eax, [esi+0x34+ecx*4]
    mov eax, [eax+8]
    cmp dword [eax+0x28], 0             ; friction contacts of this wheel
    je .next_wheel
    mov eax, ecx
    shr eax, 1
    inc eax
    or edx, eax
.next_wheel:
    inc ecx
    cmp ecx, 4
    jb .wheel
    mov edi, edx
    mov eax, ebp                        ; a time for each racer, the last one for the player
    sub eax, RACER_CONTROLS
    xor edx, edx
    mov ecx, RACER_CONTROLS_SIZE
    div ecx
    cmp eax, HUNG_TIME_COUNT - 1
    jb .have_slot
    mov eax, HUNG_TIME_COUNT - 1
.have_slot:
    lea esi, [HUNG_TIMES+eax*4]
    mov ecx, [CAR_TABLE]
    add ecx, ebx
    fld dword [ecx+0xbc]                ; speed squared
    fmul st0, st0
    fld dword [ecx+0xc0]
    fmul st0, st0
    faddp st1, st0
    fld dword [ecx+0xc4]
    fmul st0, st0
    faddp st1, st0
    fcomp dword [hung_speed]
    fnstsw ax
    sahf
    jae .clear
    cmp edi, 3
    jne .hung
    mov eax, [ecx+0x24]
    imul eax, eax, 0xa9
    add eax, [OBJECT_TABLE]
    fld dword [eax+0x24]                ; y of the car's up vector
    fcomp dword [hung_up]
    fnstsw ax
    sahf
    jae .clear
.hung:
    mov ecx, GAME_TIMER_OBJECT
    mov eax, GAME_TIME_STEP
    call eax
    fadd dword [esi]
    fst dword [esi]
    fcomp dword [hung_time]
    fnstsw ax
    sahf
    jb .done
    push 0
    mov ecx, [CAR_TABLE]
    push dword [ecx+ebx+0x34]           ; its place on the road
    mov eax, ebx
    xor edx, edx
    mov ecx, 0xf0
    div ecx
    push eax                            ; the car
    mov eax, RESET_CAR
    call eax
    add esp, 12
.clear:
    mov dword [esi], 0
.done:
    popad
    ret 4

; Jumps here from the start of FUN_00505CC0, with the contact in ecx. That function works out the
; state of a contact on each physics step. For a corner of a body on a triangle the gap it uses is the
; distance to the plane of that triangle, which has no edges, and whether the corner is still over the
; triangle only gets checked when a byte in the contact asks for it. Friction sets that byte when a
; contact slips. But the driving code calls FUN_004F3810 once per frame for the body of the player and
; the racers, which runs this function, uses up the byte and ignores the answer. So with a frame
; between every two physics steps, from 66 frames per second on, no check ever counted. A body that
; had moved past a triangle kept pressing against its plane, as if on an invisible ramp. It lets go
; when it moves away from the plane, so the ones that last are the planes that rise in front of the
; car: it climbs them nose first until its front wheels are off the road. A slow creep under load
; doesn't set the byte either, at any frame rate. Ask for the check every time, as for the wheels.
contact_check:
    mov byte [ecx+CONTACT_RECHECK], 1
    sub esp, 0xb0
    jmp CONTACT_STATE_CONTINUE

; Jumps here from the start of FUN_004F3130, which moves an object to another place, with the object
; in ecx. It left the contacts of the object as they were, and a move doesn't count as slipping, so
; nothing checked them. A car put back on the road could end up under the plane of a triangle it
; touched before, with a gap of 0, and hang from it with the rest of the car on the road.
move_object:
    push ecx
    push 1
    mov eax, REMOVE_CONTACTS
    call eax
    pop ecx
    sub esp, 0xd8
    jmp MOVE_OBJECT_CONTINUE

; Replaces adding 20 to the height of the ground in the reset, FUN_0040E5A0, with that height in st0,
; the height of the lane at [esp+0x40] and its waypoint at [esp+0x6c]. The ground comes from the first
; surface found under the lane, with no look at how high that is. On a road high above the ground, as
; at sections 296 and 305 of the sixth stage, that put a car under the road. Believe the lane when the
; two are far apart, unless the lane is marked as not for placing cars, as the lanes that run far under
; a bridge are. For those the game's own respawn doesn't use the lane at all. If nothing was found the
; height is 0, and the lane is all there is.
reset_height:
    fld st0
    fsub dword [esp+0x40]
    fabs
    fcomp dword [reset_height_limit]
    fnstsw ax
    sahf
    jbe .done
    fldz
    fcomp st1
    fnstsw ax
    sahf
    je .use_lane
    mov eax, [esp+0x6c]
    imul eax, eax, 0x50
    add eax, [WAYPOINT_TABLE]
    test byte [eax], 4
    jnz .done
.use_lane:
    fstp st0
    fld dword [esp+0x40]
.done:
    fadd dword [RESET_HEIGHT]
    ret

; Replaces the two instructions before the move in the reset, with the car's offset in
; the car table in edi and the table in edx. The reset changes the waypoint of the car without taking
; the car off the list of the old one, so that one kept counting it forever. Lanes looked taken, for
; other cars and for the next reset. The game's own respawn, FUN_0041CAE0, does this before it moves.
reset_unlink:
    push edx
    mov eax, [edx+edi+0x3c]
    test eax, eax
    js .done
    cmp eax, [WAYPOINT_COUNT]
    jg .done
    mov eax, edi
    xor edx, edx
    mov ecx, 0xf0
    div ecx
    push eax
    mov eax, WAYPOINT_UNLINK
    call eax
    add esp, 4
.done:
    pop edx
    mov ecx, [edx+edi+0x10]
    lea edx, [esp+0x48]
    ret

; Replaces storing the time of this reset, which is in st0, right after the move. Only the Enter key
; looks at that time, for its wait of 5 seconds, so only Enter should set it: a racer that gets reset
; every 3 seconds kept the Enter key from working at all. The move also only stops the car, not its
; rotation, and the game's correction for a spinning car goes on until the spin stops, so a car could
; get reset again on every frame. Stop the rotation of the body. The wheels keep theirs, as they did.
reset_done:
    mov eax, [CAR_TABLE]
    mov eax, [eax+edi+0x10]
    mov eax, [eax+8]
    mov eax, [eax+0xa4]
    xor edx, edx
    mov [eax+0x94], edx                 ; rotation
    mov [eax+0x98], edx
    mov [eax+0x9c], edx
    mov [eax+0x74], edx                 ; what is waiting to be added to the rotation
    mov [eax+0x78], edx
    mov [eax+0x7c], edx
    mov [eax+0x84], edx                 ; the same for the speed
    mov [eax+0x88], edx
    mov [eax+0x8c], edx
    cmp dword [esp+4+0x5c], ENTER_RESET_RETURN
    jne .other
    fstp dword [RESET_STAMP]
    ret
.other:
    fstp st0
    ret

; Replaces stepping to the next section in the reset, when the lanes of this one look taken, with the
; section in esi and its offset in the section table in ebp. The game's other placement code wraps
; around after the last section. This didn't, and read past the tables.
reset_next_section:
    inc esi
    add ebp, 0x994
    cmp esi, [SECTION_COUNT]
    jl .done
    xor esi, esi
    xor ebp, ebp
.done:
    ret

; The same for stepping back, on a track driven in reverse.
reset_previous_section:
    dec esi
    sub ebp, 0x994
    jns .done
    mov esi, [SECTION_COUNT]
    dec esi
    imul ebp, esi, 0x994
.done:
    ret

; Replaces the debug print at the start of the camera's damping, which has the camera in ebp. Each
; frame the game moves the camera a fixed part k of the way to where it should be, in each direction
; of the car, with no look at the time: at 165 frames per second it follows five times as tightly as
; at 30, sits closer at speed and takes every bump. Work out the part for this frame that keeps the
; distance it lags behind a moving car the same as at AI_FRAME_RATE. With s the share of this frame
; that is k*s/(1-k+k*s), which is k at that rate and below. The FMULs now read these.
camera_damping:
    call frame_share
    xor ecx, ecx
.next:
    fld1
    fsub dword [ebp+0x88+ecx*4]
    fld dword [ebp+0x88+ecx*4]
    fmul st0, st2
    fadd st1, st0
    fdivrp st1, st0
    fstp dword [CAMERA_K+ecx*4]
    inc ecx
    cmp ecx, 3
    jb .next
    fstp st0
    ret

; Replaces the conversion to a whole number when the light of a car follows the road, and of the pulse
; around a portrait. Rounding toward zero always gives away what doesn't make a whole level. A step of
; less than a level then does nothing going up, but a whole level going down. The higher the frame rate
; the smaller the steps, so at 165 frames per second cars stayed dark after a shadow, up to 165 levels
; when standing still, and above 212 the pulse stopped. There's no room per car to keep the rest. Add a
; different part of a level each time instead, so that a step of 0.3 goes through 3 times out of 10.
; It can't go past the target, as the steps are never more than the way to go.
color_round:
    mov eax, [COLOR_SEQUENCE]
    add eax, 0x9e3779b9
    mov [COLOR_SEQUENCE], eax
    shr eax, 16
    push eax
    fild dword [esp]
    pop eax
    fmul dword [one_65536]
    faddp st1, st0
    jmp FLOAT_TO_INTEGER

; These replace calls in the game that add or take away a fixed amount per frame, to run them only when
; a tick of 25 Hz falls in this frame, and in every frame below that rate:
; a skid mark takes one section per frame up to its limit, so at 165 frames per second a slide leaves
; a mark of 0.3 seconds, and it fades by one level per frame, so it's gone within a second;
; smoke fades by one level per frame while it grows by time, so it dies small and early;
; mud and water start 4 clouds of particles per frame for as long as you are in them, which fills
; the room for all particles in 0.15 seconds.
skid_section:
    mov eax, SKID_ADD_SECTION
    jmp short tick_gate
skid_fade:
    mov eax, SKID_FADE
    jmp short tick_gate
tyre_smoke_fade:
    mov eax, TYRE_SMOKE_FADE
    jmp short tick_gate
damage_smoke_fade:
    mov eax, DAMAGE_SMOKE_FADE
    jmp short tick_gate
mud_spray:
    mov eax, MUD_SPRAY
    jmp short tick_gate
water_spray:
    mov eax, WATER_SPRAY
tick_gate:
    cmp byte [TICK], 0
    je .skip
    jmp eax
.skip:
    ret

; The same for the shrinking of a pickup that was taken, a script that multiplies its size by 0.6 per frame.
pickup_fade:
    cmp byte [TICK], 0
    jne PICKUP_FADE
    ret 8

; The same for the animated objects. A step takes a frame more than its time, and loses what its last
; frame went over, so they ran up to 3 times as fast at high frame rates. Returns that it isn't done.
animation_step:
    cmp byte [TICK], 0
    jne ANIMATION_STEP
    xor eax, eax
    ret 4

; Replaces reading the time step, with the timer object in ecx, in code that runs on a tick, and where the
; game takes a value from one frame's time and doesn't add it up:
; the pedal of a Supercop that is trying to get free, 800 times the time step, which leaves it with
; 4.8 percent at 165 frames per second instead of 26.7 at 30;
; how fast smoke rises.
long_step:
    call GAME_TIME_STEP
    fcom dword [tick_time]
    fnstsw ax
    sahf
    jae .done
    fstp st0
    fld dword [tick_time]
.done:
    ret

; Replace the time step and the factor in the slowing down of smoke. The game multiplies its speed
; per frame by 15 or 20 times the time step, which is the wrong way around: the shorter the frame, the
; harder it stops, so at high frame rates smoke stays where it starts. Below 15 frames per second it hit
; a limit of 0.99 and shot away. Multiply by 1 - 10 or 1 - 5 times the time step, the same at 25 frames
; per second, so smoke goes as far at any frame rate.
smoke_drift_tyre:
    call GAME_TIME_STEP
    fmul dword [FLOAT_TEN]
    jmp short smoke_drift
smoke_drift_damage:
    call GAME_TIME_STEP
    fmul dword [FLOAT_FIVE]
smoke_drift:
    fld1
    fsubrp st1, st0
    ret

; Replaces the call that adds to the brake of a police car that is driving faster than the one it is
; after, with this amount on the stack and the controls in ecx. Most of the time the code before it
; has just set that brake to 0, so the brake is one frame's amount, and that gets smaller at higher frame
; rates: 13 percent at 30 frames per second, 2 at 165. Such a car hardly slowed down any more and ran into
; or past its target. Brake at least as hard as a frame at AI_FRAME_RATE would.
police_brake:
    call frame_share
    fdivr dword [esp+4]
    fsub dword [ecx+4]
    fcom dword [esp+4]
    fnstsw ax
    sahf
    jbe .keep
    fst dword [esp+4]
.keep:
    fstp st0
    jmp ADD_BRAKE

; Replaces loading the step for the gas of a Supercop that keeps to its patrol speed, 1 percent
; per frame, with its settings in ebx. Give each frame its share.
patrol_step:
    call frame_share
    fmul dword [ebx+0x30]
    push ecx
    fstp dword [esp]
    pop ecx
    mov edx, [ebx+0x28]
    ret

; Replaces adding the turn of a pickup per frame, in ecx, with its angle in st0. The script asks for an
; amount per second, but gets it while loading, when the time step is still a default of 0.1.
pickup_spin:
    fld dword [ecx+0xcc]
    call frame_share
    fmulp st1, st0
    faddp st1, st0
    ret

; Replaces one of three random numbers that turn a piece of debris per frame, with no look at the time.
particle_spin:
    push dword [esp+8]
    push dword [esp+8]
    call PARTICLE_RANDOM
    add esp, 8
    call frame_share
    fmulp st1, st0
    ret

; Replaces multiplying the speed of a cloud of letters by 0.99 per frame, with that speed in st0.
mail_drift:
    call frame_share
    fmul dword [one_100]
    fld1
    fsubrp st1, st0
    fmulp st1, st0
    ret

; Replaces storing the time when the tank of the turbo last lost a unit, with now in eax, now minus the
; stored time in ecx and the stored time in edx. A unit takes at least 100 ms and then the rest of a
; frame, so how long a tank lasts depended on the frame rate. Keep what it went over, unless the key
; has been up.
turbo_stamp:
    cmp ecx, 200
    jae .store
    lea eax, [edx+100]
.store:
    mov [TURBO_STAMP], eax
    ret

; Replaces the call to GetTickCount that gives the communicator its time. It keeps its times as
; signed numbers and starts some at 0, so once Windows has run for 24.9 days, when the count turns
; negative as a signed number, the lamp of a Supercop no longer blinked or beeped. With Fast Startup
; the count goes on through a shutdown. Count from the first call instead.
game_ticks:
    call [GetTickCount]
    mov ecx, [TICK_BASE]
    test ecx, ecx
    jnz .have_base
    lea ecx, [eax-1]
    mov [TICK_BASE], ecx
.have_base:
    sub eax, ecx
    ret

; Replaces saying that the flash of a speed camera is done, which it was after one frame: 33 ms at 30 frames
; per second, 4 at 240, which a screen may not even show. Returns 1 when it has lasted a tick.
flash_done:
    mov ecx, GAME_TIMER_OBJECT
    call GAME_TIME_STEP
    fadd dword [FLASH_TIME]
    fst dword [FLASH_TIME]
    fcomp dword [tick_time]
    fnstsw ax
    sahf
    setae al
    movzx eax, al
    jb .done
    and dword [FLASH_TIME], 0
.done:
    ret

; Replaces the call to the game timer at the start of every frame, which has the timer
; object in ecx. Nothing that was checked needs a limit here any more. This keeps the
; frame rate inside the range the physics were measured in, about 440 at most, and far
; from where the game's whole milliseconds per frame round to nothing, at 1000.
frame_limit:
    cmp dword [ecx], 0
    je .go                              ; no high resolution counter to wait with
    push ecx
    sub esp, 8
.again:
    push esp
    call [QueryPerformanceCounter]
    mov ecx, [esp+8]
    fild qword [esp]
    fild qword [LAST_FRAME]
    fsubp st1, st0
    fdiv dword [ecx+TIMER_FREQUENCY]
    fcomp dword [frame_time]
    fnstsw ax
    sahf
    jae .done
    mov eax, [LAST_FRAME]
    or eax, [LAST_FRAME+4]
    jz .done
    pause
    jmp short .again
.done:
    pop eax
    mov [LAST_FRAME], eax
    pop eax
    mov [LAST_FRAME+4], eax
    pop ecx
.go:
    call GAME_TIMER_UPDATE
    ; Then see if a tick falls in this frame. Below 25 frames per second every frame has one.
    mov ecx, GAME_TIMER_OBJECT
    call GAME_TIME_STEP
    fadd dword [TICK_REST]
    fcom dword [tick_time]
    fnstsw ax
    sahf
    setae byte [TICK]
    jb .store_rest
    fsub dword [tick_time]
    fcom dword [tick_time]
    fnstsw ax
    sahf
    jb .store_rest
    fstp st0
    fldz
.store_rest:
    fstp dword [TICK_REST]
    ret

; Replaces reading the focus where the game logs why Direct3D refused the hardware device:
; it passed the focus instead of the error, so the log never said why. See hal_refused in
; the second part, which keeps the error and may try once more with a 16-bit Z-buffer.
hal_failed:
    jmp near hal_refused                ; since v1.5.6 in the second part, which can try again
    times 10 - ($ - hal_failed) nop     ; nothing after it moves

; Jumps here when Direct3D refused both the hardware and the software device. The game went
; on without a device and stopped with "Unhandled exception!" where it first used it. Stop
; with the hardware device's error instead, in the game's own message.
device_failed:
    mov eax, [HAL_ERROR]
    push eax
    push eax
    call ERROR_TEXT
    pop ecx
    push eax
    push 253                            ; the line the game logs with it
    push D3DEV_FILE
    push HAL_ERROR_FORMAT
    call FATAL_ERROR

ai_frame_rate:      dd __float32__(25.0)
tick_time:          dd __float32__(0.04)
one_65536:          dd __float32__(0.0000152587890625)
one_100:            dd __float32__(0.01)
frame_time:         dd __float32__(0.0041666667)
hung_speed:         dd __float32__(2.25)    ; 1.5 units per second, squared
hung_up:            dd __float32__(0.5)
hung_time:          dd __float32__(3.0)
reset_height_limit: dd __float32__(25.0)
user32_name:        db "USER32.DLL", 0
enum_settings_name: db "EnumDisplaySettingsA", 0
dpi_aware_name:     db "SetProcessDPIAware", 0
text_speedometer:   db "SPEEDOMETER", 0
text_communicator:  db "COMMUNICATOR", 0
text_race_time:     db "STRING_RACE_TIME_VALUE", 0
text_cur_lap:       db "STRING_CUR_LAP", 0
text_cur_pos:       db "STRING_CUR_POS", 0
text_portraits:     db "OVL_PORTRAITS_", 0
text_player:        db "PLAYER_", 0

; The current display mode, then the entries of the game's mode table from 640x480 up at
; 16 bits (5) and 24 bits (3): startup fills the first MODE_COUNT of these. The three 8-bit
; entries at the end are no longer filled: with "3D kaart" off the game renders in software
; and draws its sky and loading pictures as 2D images made for 640x480, which broke at a
; large size ("gfx_sky.cpp(102) : blitting error"), and software rendering gains nothing
; from more pixels. They stay in the table so that nothing else moves.
align 4
mode_entries:
    dd 0x5b3798, 0x5b3864, 0x5b3878, 0x5b388c, 0x5b38a0, 0x5b38b4
    dd 0x5b3904, 0x5b3918, 0x5b392c, 0x5b37ec, 0x5b3800, 0x5b3814

; 0 follows the display. The patcher writes a fixed resolution here on request.
fixed_width:  dd 0
fixed_height: dd 0

; ---------------------------------------------------------------------------------------
; Second part: in the unused end of the .rdata section. Written at file offset 0x18C470.
; ---------------------------------------------------------------------------------------
section cave follows=.text vstart=0x58c470

DDSCL_NORMAL        equ 8
DDSD_CAPS_HEIGHT_WIDTH equ 7
DDSCAPS_3D_TARGET   equ 0x6040          ; OFFSCREENPLAIN | 3DDEVICE | VIDEOMEMORY
DEVMODE_SIZE        equ 156
DM_SIZE             equ 36              ; word, in DEVMODEA
DM_PELS_WIDTH       equ 108
DM_PELS_HEIGHT      equ 112

; Frame of choose_resolution, on top of the DEVMODEA.
FN          equ 156                     ; EnumDisplaySettingsA
LAST_ERR    equ 160                     ; key of the mode last tried: aspect error, then area
LAST_AREA   equ 164
BEST_ERR    equ 168                     ; best key of this round, -1 when none
BEST_AREA   equ 172
BEST_W      equ 176
BEST_H      equ 180
INDEX       equ 184                     ; mode index for EnumDisplaySettingsA
FRAME       equ 188

; Called from startup with the display's resolution, or the fixed one, in ebx and ebp.
; Keeps them when Direct3D accepts a render target of that size. Otherwise it tries the
; modes Windows offers, best first: the nearest shape, and of those the largest, and
; takes the first one Direct3D accepts. Each mode's key is its aspect error, which is 0
; for the display's own shape, then its area. A round finds the smallest key above the
; one last tried, so no mode is probed twice and the display's own size, already refused,
; is skipped. When no mode is accepted ebx and ebp stay as they were, and the game then
; stops with the device's error as before. Ends with esi = mode_entries for startup.
choose_resolution:
    push ebp
    push ebx
    call probe
    test eax, eax
    jnz .done
    push user32_name
    call [GetModuleHandleA]
    test eax, eax
    jz .done
    push enum_settings_name
    push eax
    call [GetProcAddress]
    test eax, eax
    jz .done
    sub esp, FRAME
    mov [esp+FN], eax
    mov edi, esp
    mov ecx, DEVMODE_SIZE / 4
    xor eax, eax
    rep stosd
    mov word [esp+DM_SIZE], DEVMODE_SIZE
    mov [esp+LAST_ERR], eax             ; the display itself: error 0 ...
    mov eax, ebx
    imul eax, ebp
    mov [esp+LAST_AREA], eax            ; ... and its area, so it isn't tried again
.round:
    or dword [esp+BEST_ERR], -1
    and dword [esp+INDEX], 0
.next_mode:
    lea eax, [esp]
    push eax
    push dword [esp+4+INDEX]
    push 0                              ; the primary display
    call [esp+12+FN]
    test eax, eax
    jz .round_done
    inc dword [esp+INDEX]
    mov edx, [esp+DM_PELS_WIDTH]
    mov ecx, [esp+DM_PELS_HEIGHT]
    test ecx, ecx
    jz .next_mode
    cmp edx, ebx                        ; never larger than the display
    ja .next_mode
    cmp ecx, ebp
    ja .next_mode
    mov eax, edx
    imul eax, ebp                       ; w * H
    mov esi, ebx
    imul esi, ecx                       ; W * h
    sub eax, esi
    mov esi, eax
    sar esi, 31
    xor eax, esi
    sub eax, esi                        ; |w * H - W * h|
    push edx
    xor edx, edx
    div ecx                             ; / h: the aspect error, 0 for the same shape
    pop edx
    mov esi, edx
    imul esi, ecx                       ; the area
    cmp eax, [esp+LAST_ERR]             ; only keys above the one last tried
    ja .candidate
    jb .next_mode
    cmp esi, [esp+LAST_AREA]
    jae .next_mode
.candidate:
    cmp dword [esp+BEST_ERR], -1
    je .take
    cmp eax, [esp+BEST_ERR]             ; the smallest key of the round
    jb .take
    ja .next_mode
    cmp esi, [esp+BEST_AREA]
    jbe .next_mode
.take:
    mov [esp+BEST_ERR], eax
    mov [esp+BEST_AREA], esi
    mov [esp+BEST_W], edx
    mov [esp+BEST_H], ecx
    jmp .next_mode
.round_done:
    mov eax, [esp+BEST_ERR]
    cmp eax, -1
    je .give_up
    mov [esp+LAST_ERR], eax
    mov eax, [esp+BEST_AREA]
    mov [esp+LAST_AREA], eax
    push dword [esp+BEST_H]
    push dword [esp+4+BEST_W]
    call probe
    test eax, eax
    jz .round
    mov ebx, [esp+BEST_W]
    mov ebp, [esp+BEST_H]
.give_up:
    add esp, FRAME
.done:
    mov esi, mode_entries
    ret

; Does Direct3D accept a render target of the width and height on the stack? Creates a
; DirectDraw object in normal cooperative level, with no window, an off-screen 3D surface
; in video memory of that size, and the hardware device on it through IDirect3D2, the
; interface the game uses, then releases all of it. Returns 1 in eax when the device was
; created, otherwise 0. Keeps ebx, esi, edi and ebp.
P_DESC      equ 0                       ; DDSURFACEDESC, 0x6c bytes
P_DD        equ 0x6c
P_SURFACE   equ 0x70
P_D3D       equ 0x74
P_DEVICE    equ 0x78
P_RESULT    equ 0x7c
P_FRAME     equ 0x80
P_WIDTH     equ P_FRAME + 16            ; the arguments, above three pushes and the return
P_HEIGHT    equ P_FRAME + 20

probe:
    push ebx
    push esi
    push edi
    sub esp, P_FRAME
    mov edi, esp
    mov ecx, P_FRAME / 4
    xor eax, eax
    rep stosd
    lea eax, [esp+P_DD]
    push 0
    push eax
    push 0
    call [DirectDrawCreate]
    test eax, eax
    jnz .out
    mov ebx, [esp+P_DD]
    push DDSCL_NORMAL
    push 0
    push ebx
    mov eax, [ebx]
    call [eax+0x50]                     ; SetCooperativeLevel
    mov dword [esp+P_DESC], 0x6c        ; dwSize
    mov dword [esp+P_DESC+4], DDSD_CAPS_HEIGHT_WIDTH
    mov eax, [esp+P_HEIGHT]
    mov [esp+P_DESC+8], eax
    mov eax, [esp+P_WIDTH]
    mov [esp+P_DESC+0xc], eax
    mov dword [esp+P_DESC+0x68], DDSCAPS_3D_TARGET
    push 0
    lea eax, [esp+4+P_SURFACE]
    push eax
    lea eax, [esp+8+P_DESC]
    push eax
    push ebx
    mov eax, [ebx]
    call [eax+0x18]                     ; CreateSurface
    test eax, eax
    jnz .release_dd
    lea eax, [esp+P_D3D]
    push eax
    push IID_IDIRECT3D2
    push ebx
    mov eax, [ebx]
    call [eax]                          ; QueryInterface
    test eax, eax
    jnz .release_surface
    call unlock_d3d                     ; ddraw has loaded its Direct3D module now
    mov esi, [esp+P_D3D]
    lea eax, [esp+P_DEVICE]
    push eax
    push dword [esp+4+P_SURFACE]
    push hal_device_guid
    push esi
    mov eax, [esi]
    call [eax+0x20]                     ; IDirect3D2::CreateDevice
    test eax, eax
    jnz .release_d3d
    inc dword [esp+P_RESULT]
    mov ecx, [esp+P_DEVICE]
    push ecx
    mov eax, [ecx]
    call [eax+8]                        ; Release
.release_d3d:
    push esi
    mov eax, [esi]
    call [eax+8]
.release_surface:
    mov ecx, [esp+P_SURFACE]
    push ecx
    mov eax, [ecx]
    call [eax+8]
.release_dd:
    push ebx
    mov eax, [ebx]
    call [eax+8]
.out:
    mov eax, [esp+P_RESULT]
    add esp, P_FRAME
    pop edi
    pop esi
    pop ebx
    ret 8

; IID_IDirect3DHALDevice {84E63DE0-46AA-11CF-816F-0000C020156E}
hal_device_guid:
    dd 0x84e63de0
    dw 0x46aa, 0x11cf
    db 0x81, 0x6f, 0x00, 0x00, 0xc0, 0x20, 0x15, 0x6e

; Reached from display_depth, right before the game sets its display mode, with the mode in
; the current-mode entry. The 4:3 reference width for the height of that mode, (H * 4 + 1) / 3,
; goes where parts 2 and 5 read it: startup stored the display's, which is right for the 16-bit
; and 24-bit modes, but an 8-bit mode keeps the game's own 640x480 and needs 640 there. Then
; the depth, as display_depth did: 32 bits from Windows Vista on for a 16-bit mode. Only eax,
; ecx and edx may change here, and edx returns the depth.
depth_and_reference:
    mov eax, screen_height
    lea eax, [eax*4+1]
    xor edx, edx
    mov ecx, 3
    div ecx
    mov reference_width, eax
    call [GetVersion]
    mov edx, screen_depth
    cmp edx, 16
    jne .done
    cmp al, 6
    jb .done
    mov edx, 32
.done:
    ret

; Replaces the call to IDirectDrawPalette::SetEntries in the game's wrapper (FUN_004C9E70),
; which stops the game on any error. Called with the palette, the first entry, the count
; and the entries on the stack, in that order from the top; the wrapper has already checked
; that first + count is at most 256. Makes the same call, and when it returns E_FAIL reads
; the entries back and compares the colors: when they already match, the palette holds
; what was asked, so this returns 0. Any other error, and any real difference, is returned
; as before. Callee cleans the four arguments, as the COM call cleaned its five.
E_FAIL              equ 0x80004005
PE_PALETTE          equ 20                  ; after four saved registers and the return
PE_START            equ 24
PE_COUNT            equ 28
PE_ENTRIES          equ 32
PE_BUFFER           equ 1024                ; 256 entries of 4 bytes

palette_set_entries:
    push ebx
    push esi
    push edi
    push ebp
    mov ebp, esp
    sub esp, PE_BUFFER
    mov ebx, [ebp+PE_PALETTE]
    push dword [ebp+PE_ENTRIES]
    push dword [ebp+PE_COUNT]
    push dword [ebp+PE_START]
    push 0
    push ebx
    mov eax, [ebx]
    call [eax+0x18]                     ; SetEntries
    cmp eax, E_FAIL
    jne .done
    mov edi, esp                        ; the buffer
    push edi
    push dword [ebp+PE_COUNT]
    push dword [ebp+PE_START]
    push 0
    push ebx
    mov eax, [ebx]
    call [eax+0x10]                     ; GetEntries
    test eax, eax
    jnz .failed
    mov esi, [ebp+PE_ENTRIES]
    mov ecx, [ebp+PE_COUNT]
    jecxz .same
.compare:
    mov eax, [esi]
    xor eax, [edi]
    and eax, 0x00ffffff                 ; red, green, blue; not peFlags
    jnz .failed
    add esi, 4
    add edi, 4
    dec ecx
    jnz .compare
.same:
    xor eax, eax
    jmp short .done
.failed:
    mov eax, E_FAIL
.done:
    mov esp, ebp
    pop ebp
    pop edi
    pop esi
    pop ebx
    ret 16

; Replaces the call to IDirectDraw::CreateSurface for the Z-buffer (create_zbuffer in the
; first part jumps here). Same contract as the COM call: four arguments, callee cleans up,
; returns the HRESULT. The game asks for 16 bits, which is too coarse for its 1.33 to 12500
; view range, so surfaces close together flicker. Ask for 24, then 32, from Windows Vista on:
; older cards could refuse a Z-buffer of another depth than the 16-bit screen only when
; drawing. Remembers the depth it made in Z_DEPTH, and asks only for the game's own once
; Z_ONLY_16 is set.
create_zbuffer_deeper:
    push esi
    mov esi, [esp+12]                   ; surface description
    mov dword [Z_DEPTH], 16
    cmp byte [Z_ONLY_16], 0
    jne .last_try
    call [GetVersion]
    cmp al, 6
    jb .last_try
    mov dword [esi+0x18], 24            ; dwZBufferBitDepth
    call .create
    test eax, eax
    jz .deeper
    mov dword [esi+0x18], 32
    call .create
    test eax, eax
    jz .deeper
    mov dword [esi+0x18], 16
.last_try:
    call .create
    pop esi
    ret 16
.deeper:
    mov ecx, [esi+0x18]
    mov [Z_DEPTH], ecx
    pop esi
    ret 16
.create:
    push dword [esp+24]
    push dword [esp+24]
    push dword [esp+24]
    push dword [esp+24]
    mov eax, [esp]
    mov ecx, [eax]
    call [ecx+0x18]
    ret

; Reached from hal_failed in the first part, when Direct3D refused the hardware device, with
; its error in eax and the device object in esi (FUN_004BBD40). The game then logs why and
; tries the software device. A Windows 11 VM with Microsoft's renderer on a virtio GPU puts
; a deeper Z-buffer in system memory and then refuses the hardware device with
; D3DERR_ZBUFF_NEEDS_VIDEOMEMORY, where the game's own 16-bit Z-buffer works. So on that
; error, with a Z-buffer deeper than 16 bits: log the refusal, take that Z-buffer off its
; surface, let the game make its own 16-bit one with FUN_004C0610, which attaches it, and ask
; for the hardware device once more. If that works, go on where the game goes with a device.
; Anything else goes on as before: keep the error, and push it twice as the game pushed the
; focus, once as room on the stack and once for its text.
D3DERR_ZBUFF_NEEDS_VIDEOMEMORY equ 0x887602ea
DDERR_INVALIDOBJECT equ 0x88760082

hal_refused:
    mov [HAL_ERROR], eax
    cmp eax, DDERR_INVALIDOBJECT
    je .unlock
    cmp eax, D3DERR_ZBUFF_NEEDS_VIDEOMEMORY
    jne .as_before
    cmp dword [Z_DEPTH], 16
    jbe .as_before
    mov ecx, [esi+0x270]                ; the focus, which says what the Z-buffer is on
    mov edx, [0x7408ac]
    test ecx, ecx
    jz .surface
    mov edx, [0x7408b0]
    dec ecx
    jz .surface
    mov edx, [0x740890]
    dec ecx
    jnz .as_before
.surface:
    push edx
    push eax
    push eax
    call ERROR_TEXT
    add esp, 4                          ; the error stays for the %d
    push eax
    push 253                            ; the game's own line for this refusal
    push D3DEV_FILE
    push HAL_ERROR_FORMAT
    call GAME_LOG
    add esp, 20
    push retry_text
    call GAME_LOG
    add esp, 4
    pop edx
    push dword [Z_SURFACE]
    push 0
    push edx
    mov eax, [edx]
    call [eax+0x20]                     ; IDirectDrawSurface::DeleteAttachedSurface
    jmp .new_zbuffer
.unlock:
    ; "Pointer is not a dd object" is what Direct3D says for a render target wider or
    ; taller than 2048 pixels. The probe at startup unlocked that already, so this only
    ; happens when ddraw loaded its Direct3D module again since; unlock it again, and
    ; ask once more when that found the check.
    call unlock_d3d
    test eax, eax
    jz .as_before
    mov eax, [HAL_ERROR]
    push eax
    push eax
    call ERROR_TEXT
    add esp, 4
    push eax
    push 253
    push D3DEV_FILE
    push HAL_ERROR_FORMAT
    call GAME_LOG
    add esp, 20
    push unlock_text
    call GAME_LOG
    add esp, 4
    jmp .device_again
.new_zbuffer:
    mov ecx, [Z_SURFACE]
    push ecx
    mov eax, [ecx]
    call [eax+8]                        ; Release
    and dword [Z_SURFACE], 0
    and dword [Z_ATTACHED], 0
    mov byte [Z_ONLY_16], 1             ; and for the rest of this run
    push screen_height
    push screen_width
    push 16
    push dword [esi+0x270]
    call MAKE_ZBUFFER                   ; stops with the game's own error if it can't
    add esp, 16
.device_again:
    sub esp, 16                         ; the GUID, by value
    mov eax, [HAL_GUID]
    mov [esp], eax
    mov eax, [HAL_GUID+4]
    mov [esp+4], eax
    mov eax, [HAL_GUID+8]
    mov [esp+8], eax
    mov eax, [HAL_GUID+12]
    mov [esp+12], eax
    mov ecx, esi
    call MAKE_DEVICE
    mov [HAL_ERROR], eax
    test eax, eax
    jnz .as_before
    add esp, 4                          ; not back to the refusal
    jmp DEVICE_MADE
.as_before:
    pop ecx
    push eax
    push eax
    jmp ecx

retry_text: db "hardware device again, with a 16-bit z-buffer", 10, 0
unlock_text: db "hardware device again, with the 2048 pixel limit removed", 10, 0

; Windows 10 and 11 refuse a Direct3D 1 to 7 render target wider or taller than 2048 pixels
; with DDERR_INVALIDOBJECT, in d3dim.dll for IDirect3D to IDirect3D3 and in d3dim700.dll
; for IDirect3D7: each compares the width and the height with a constant 2048 where the
; device is created, in "mov eax, 2048 / cmp [width], eax / ja refuse / cmp [height], eax
; / ja refuse", and once more in a second place. Nothing documents why; the 3D device has
; no such limit itself, and Wine has none. This finds every "mov eax, 2048" followed by a
; cmp in the code of either module, when it is loaded, and makes it "mov eax, -1", which no
; width or height is above, as LegacyD3DResolutionHack and dxwrapper do. Returns in eax how
; many places it changed. Keeps every other register.
UNLOCK_PATTERN_LEN  equ 6               ; B8 00 08 00 00 39
PAGE_EXECUTE_READWRITE equ 0x40

unlock_d3d:
    pushad
    xor ebp, ebp                        ; how many places changed
    push kernel32_name
    call [GetModuleHandleA]
    test eax, eax
    jz .done
    push virtual_protect_name
    push eax
    call [GetProcAddress]
    test eax, eax
    jz .done
    mov [VIRTUAL_PROTECT], eax
    push d3dim_name
    call .module
    push d3dim700_name
    call .module
.done:
    mov [esp+28], ebp                   ; returns the count in eax
    popad
    ret

; Unlocks one module, by the name on the stack, when it is loaded.
.module:
    push dword [esp+4]
    call [GetModuleHandleA]
    test eax, eax
    jz .module_done
    mov ebx, eax
    mov esi, [ebx+0x3c]                 ; e_lfanew
    add esi, ebx                        ; IMAGE_NT_HEADERS
    mov edi, [esi+0x2c]                 ; BaseOfCode
    add edi, ebx
    mov esi, [esi+0x1c]                 ; SizeOfCode, the bytes left; ecx wouldn't survive the calls
.scan:
    cmp esi, UNLOCK_PATTERN_LEN
    jb .module_done
    cmp byte [edi], 0xb8                ; mov eax, imm32
    jne .next
    cmp dword [edi+1], 2048
    jne .next
    cmp byte [edi+5], 0x39              ; cmp r/m32, eax
    jne .next
    push 0                              ; the old protection
    mov eax, esp
    push eax
    push PAGE_EXECUTE_READWRITE
    push 4
    lea eax, [edi+1]
    push eax
    call [VIRTUAL_PROTECT]
    test eax, eax
    jz .no_access
    or dword [edi+1], -1
    push 0
    mov eax, esp
    push eax
    push dword [esp+8]                  ; the old protection back
    push 4
    lea eax, [edi+1]
    push eax
    call [VIRTUAL_PROTECT]
    add esp, 4
    inc ebp
.no_access:
    add esp, 4
    add esi, -UNLOCK_PATTERN_LEN+1      ; past this place
    add edi, UNLOCK_PATTERN_LEN-1
.next:
    inc edi
    dec esi
    jmp .scan
.module_done:
    ret 4

kernel32_name:        db "KERNEL32.DLL", 0
virtual_protect_name: db "VirtualProtect", 0
d3dim_name:           db "D3DIM.DLL", 0
d3dim700_name:        db "D3DIM700.DLL", 0

; Passing remarks:
; The T key makes the player's racer say the next of his or her remarks for passing someone:
; the samples CPAnn_mm.WAV, with nn the racer and mm counting from 00. When a race loads,
; FUN_0041BDE0 makes a list of them for each racer, and stopped at the first number without
; a sample. Barbarally's are CPA04_03 to 05, so her list stayed empty and T did nothing;
; Tommy got 2 of his 4 (00, 01, 04, 05) and James 1 of his 4 (00, 03, 04, 07). The jump at
; the end of that loop (file 0x1BE40) is now unconditional, so it tries all 16 numbers, which
; is the loop's own limit and what a list holds, and skips the ones that aren't there. A list
; without gaps comes out as it did.
;
; FUN_0041BDE0 also makes lists for the racers 0 to NrOpponents only. A race without
; opponents has that at 0, so there only racer 0, Edgar, had a list and T did nothing for
; the other four. This replaces the call of FUN_0041BDE0, with the radio in ecx and ebx:
; it makes the player's list as well when that loop left it out, the way the loop does it,
; and writes how many remarks each racer has to debug.txt. The radio has 7 lists of each
; kind. From car 7 on the T key takes the being-passed list of racer car - 7 for its own,
; which stays as it is. Of those only car 7, the truck of the car update, loads, and racer
; 0 has an empty list there.
;
; The lists for collisions (CCO) and for being passed (CBP) are cut short by the same test.
; The events that play them, 6 and 8, have no caller, so those stay as they are.
BUILD_VOICES      equ 0x41bde0          ; ecx = radio
ADD_PASSING_VOICE equ 0x41b9d0          ; thiscall on the radio: racer, number, 1 = passing
NEW_VOICE_LIST    equ 0x41c660          ; thiscall on a list: how many it can hold
PLAYER_RACER      equ 0x6fba5c
OPPONENT_COUNT    equ 0x5d2ab0          ; NrOpponents, 0 when a race has none
PASSING_LISTS     equ 0xec              ; in the radio, 7 of 16 bytes
VOICE_LISTS       equ 7
VOICE_COUNT       equ 4                 ; in a list
VOICE_NUMBERS     equ 16

passing_voices:
    call BUILD_VOICES
    push esi
    push edi
    mov esi, [PLAYER_RACER]
    cmp esi, VOICE_LISTS
    jae .report                         ; no list of its own
    cmp esi, [OPPONENT_COUNT]
    jle .report                         ; made already
    mov ecx, esi
    shl ecx, 4
    lea ecx, [ebx+ecx+PASSING_LISTS]
    push VOICE_NUMBERS
    call NEW_VOICE_LIST
    xor edi, edi
.sample:
    push 1
    push edi
    push esi
    mov ecx, ebx
    call ADD_PASSING_VOICE
    inc edi
    cmp edi, VOICE_NUMBERS
    jl .sample
.report:
    mov esi, VOICE_LISTS
.count:
    dec esi
    mov eax, esi
    shl eax, 4
    push dword [ebx+eax+PASSING_LISTS+VOICE_COUNT]
    test esi, esi
    jnz .count
    push passing_text
    call GAME_LOG
    add esp, 4+VOICE_LISTS*4
    pop edi
    pop esi
    ret

passing_text: db "COPRADIO: passing remarks of racers 0 to 6: %d %d %d %d %d %d %d", 10, 0

; Vehicles on a fixed path (the cars of a road block or a ramp, FUN_004161D0) are plain
; bodies that the game pushes: a thrust, a small sideways push to steer, and a push at the
; rear against the sideways speed, which turns the nose into the slide. A body that the
; trigger has just woken up has no grip. The steering push then moves it sideways, away
; from the point it steers to, the rear push turns the nose that way too, the steering
; answers with more, and the car leaves its path within a second. On the highway stage one
; police car never reaches its ramp that way. Called in place of FUN_00415E40, with the car
; and its controls, for an upright car that has a point of its path left to drive to.
; First take away the part of the speed that runs across the line to that point, by the
; frame's share, with a push at the middle of the car that turns nothing.
; Then the nose. At full gas these cars drive nose up, as the thrust acts below the centre
; of mass, and go up a ramp like that. Once they hold their speed the nose comes down, the
; front edge catches the foot of the ramp, and the car stops dead and goes over. So while
; the point lies more than PATH_CLIMB above the car, hold the nose up to PATH_NOSE_UP: a
; push up at the front and the same push down at the rear, by how far the nose is below
; that. On the ramp itself the nose is above it and nothing is pushed.
; Since v1.5.11 only for a car that holds its speed: one that drives PATH_ROLL or faster
; with the gas under PATH_GAS. On the second stage the cars start close to their ramps:
; this push made them rear up on the spot, and tipped them during their run-up at full
; gas, where the thrust holds the nose up by itself.
; Then go on in FUN_00415E40.
path_guide:
    push esi
    push edi
    push ebx
    push ebp
    mov esi, [esp+20]
    mov edi, [esp+24]
    imul esi, esi, 0xf0
    add esi, [CAR_TABLE]
    mov eax, [edi-0x10]                 ; the path of this slot
    imul eax, eax, 0x340
    mov ecx, [edi-0x14]                 ; the point it drives to
    cmp ecx, [eax+PATH_TABLE+PATH_POINT_COUNT]
    jge .done
    shl ecx, 4
    lea ebp, [eax+ecx+PATH_TABLE+PATH_POINTS]
    mov ebx, [esi+0x24]
    imul ebx, ebx, 0xa9
    add ebx, [OBJECT_TABLE]
    cmp dword [ebx+0x24], 0x3f666666    ; upright, 0.9: the game's own pushes ask the same
    jl .done
    sub esp, 24                         ; the push and its point, for PUSH_CAR
    lea ecx, [ebx+0x10]
    push ecx
    lea ecx, [esi+0xbc]                 ; the speed along the car's own axes
    push ecx
    lea ecx, [esp+8]
    push ecx
    mov ecx, ROTATE_VECTOR
    call ecx                            ; the speed in the world
    add esp, 12
    fld dword [ebp]
    fsub dword [ebx+0x50]               ; dx
    fld dword [ebp+8]
    fsub dword [ebx+0x58]               ; dz dx
    fld st0
    fmul st0, st0
    fld st2
    fmul st0, st0
    faddp st1, st0                      ; length squared, dz, dx
    fcom dword [FLOAT_ONE]
    fnstsw ax
    sahf
    jae .far
    add esp, 24
    fstp st0
    fstp st0
    fstp st0
    jmp .done
.far:
    fld dword [esp]
    fmul st0, st2
    fld dword [esp+8]
    fmul st0, st4
    fsubrp st1, st0                     ; speed z * dx - speed x * dz
    fdiv st0, st1                       ; / length squared
    fdiv dword [esi+0xb0]               ; * mass
    fmul dword [FLOAT_TEN]              ; PUSH_CAR takes a tenth of what it gets
    call frame_share
    fmulp st1, st0
    fchs                                ; s, length squared, dz, dx: the push is s * (-dz, 0, dx)
    fld st0
    fmul st0, st4
    fstp dword [esp+8]
    fmul st0, st2
    fchs
    fstp dword [esp]
    xor eax, eax
    mov [esp+4], eax
    mov [esp+12], eax
    mov [esp+16], eax
    mov [esp+20], eax
    fstp st0
    fstp st0
    fstp st0                            ; PUSH_CAR wants the whole stack of the processor
    mov eax, [edi+4]                    ; the gas, a float of 0 to 100
    xor edi, edi                        ; the push up at the front: none so far
    cmp eax, 0x42480000                 ; PATH_GAS, 50: floats above 0 compare like integers
    jge .push                           ; getting up to speed: the thrust holds the nose up by itself
    fld dword [esi+0xc4]                ; the speed along the nose
    fcomp dword [path_roll]
    fnstsw ax
    sahf
    jb .push                            ; standing or just setting off: the push would lift the car on the spot
    fld dword [ebp+4]
    fsub dword [ebx+0x54]
    fcomp dword [path_climb]            ; how far the point lies above the car
    fnstsw ax
    sahf
    jb .push
    fld dword [path_nose_up]
    fsub dword [ebx+0x34]               ; how far the nose is below that
    ftst
    fnstsw ax
    sahf
    jbe .flat
    fmul dword [path_nose]
    fdiv dword [esi+0xb0]
    call frame_share
    fmulp st1, st0
    push eax
    fstp dword [esp]
    pop edi
    jmp short .push
.flat:
    fstp st0
.push:
    mov ecx, esi
    mov eax, PUSH_CAR
    call eax                            ; takes the 24 bytes off the stack
    test edi, edi
    jz .done
    push 0xc1700000                     ; 15 behind the middle
    push 0
    push 0
    push 0
    lea eax, [edi+0x80000000]           ; the same push, down
    push eax
    push 0
    mov ecx, esi
    mov eax, PUSH_CAR
    call eax
    push 0x41700000                     ; 15 ahead of the middle
    push 0
    push 0
    push 0
    push edi
    push 0
    mov ecx, esi
    mov eax, PUSH_CAR
    call eax
.done:
    pop ebp
    pop ebx
    pop edi
    pop esi
    push PATH_DRIVE
    ret
path_climb:   dd 20.0                   ; PATH_CLIMB, in the game's units, a tenth of a metre
path_nose_up: dd 0.2                    ; PATH_NOSE_UP, the height of the nose per unit of length
path_nose:    dd 40.0                   ; the push per unit of mass, per unit of nose height
path_roll:    dd 10.0                   ; PATH_ROLL, the speed from which the nose is held up

; Jumps here from FUN_00505CC0 at 0x505F33, once it has worked out where and in which direction
; the two bodies of a contact touch: esi = that result, with the direction at +0 and the first
; friction direction at +0x80, edi = the contact, and on the stack at +0x34 the edge of the
; second body and at +0x54 what CORNER_IN_WORLD needs for that body.
; The game gives the engine each triangle of the track as a body part of its own, a flat
; plate with nothing next to it. Traffic, a box without wheels, slides over the road on its
; corners. When a corner comes to the next triangle of the same flat road, the nearest part
; of that triangle is its edge, and for a corner against an edge the engine takes the line
; from the edge to the corner as the direction of the contact: not up, but tilted, mostly
; back along the road. The car is then stopped by an edge that isn't there. In one physics
; step it loses 3 to 5 of its speed and gets 2 to 3 upwards, it rolls and turns, and about
; one time in five it ends on its side or roof. The original game does this at 25 frames
; per second too.
; For a corner against an edge of a body that can't move, when the triangle of that edge is
; ground (no steeper than 45 degrees) and the corner is on or above its plane, use the
; direction straight down into that triangle, as for a corner on the triangle itself. The
; gap stays the distance to the edge, and the engine drops a contact at a gap of 0.045, so
; this reaches no further than 4.5 mm around a triangle. The edge of a wall, a steep bank
; or the riser of a step stays a real edge, as the flat bottom of a car has to be able to
; ride up over the top of a low step, and so does an edge that sticks up above the corner.
seam_normal:
    cmp byte [edi+0x16], 0              ; the first body touches with a corner
    jne .done
    cmp byte [edi+0x2a], 1              ; the second with an edge
    jne .done
    mov eax, [edi+0x24]
    mov eax, [eax+0xa4]
    test byte [eax], 0x0c               ; and can't move: the track
    jz .done
    pushad
    sub esp, 108                        ; three corners as doubles, then a, b and n as floats
    mov ebx, [esp+108+32+0x34]
    and ebx, 0xfffffff0                 ; the triangle of that edge: its three edges are at +4
    lea ebp, [esp+108+32+0x54]
    xor esi, esi
.corner:
    lea eax, [esi*2+esi]
    lea eax, [esp+eax*8]
    push eax
    push ebp
    lea eax, [ebx+esi*4+4]
    push eax
    mov eax, CORNER_IN_WORLD
    call eax
    add esp, 12
    inc esi
    cmp esi, 3
    jb .corner
    mov esi, [esp+108+4]                ; the result again, from the pushad
    xor ecx, ecx
.sides:                                 ; a = second corner - first, b = third - first
    fld qword [esp+ecx*8+24]
    fsub qword [esp+ecx*8]
    fstp dword [esp+ecx*4+72]
    fld qword [esp+ecx*8+48]
    fsub qword [esp+ecx*8]
    fstp dword [esp+ecx*4+84]
    inc ecx
    cmp ecx, 3
    jb .sides
    fld dword [esp+76]                  ; n = a x b
    fmul dword [esp+92]
    fld dword [esp+80]
    fmul dword [esp+88]
    fsubp st1, st0
    fstp dword [esp+96]
    fld dword [esp+80]
    fmul dword [esp+84]
    fld dword [esp+72]
    fmul dword [esp+92]
    fsubp st1, st0
    fstp dword [esp+100]
    fld dword [esp+72]
    fmul dword [esp+88]
    fld dword [esp+76]
    fmul dword [esp+84]
    fsubp st1, st0
    fstp dword [esp+104]
    fld dword [esp+96]
    fmul st0, st0
    fld dword [esp+100]
    fmul st0, st0
    faddp st1, st0
    fld dword [esp+104]
    fmul st0, st0
    faddp st1, st0
    fsqrt                               ; its length
    ftst
    fnstsw ax
    sahf
    jbe .flat                           ; a triangle without a surface: leave the contact as it is
    fld dword [esp+100]
    fdiv st0, st1                       ; how far the triangle's direction is from level: 1 is flat ground
    fld st0
    fabs
    fcomp dword [seam_floor]
    fnstsw ax
    sahf
    jb .wall                            ; steeper than 45 degrees: a wall or a bank, its edge is a real one
    ftst
    fnstsw ax
    fstp st0
    fld1
    fdivrp st1, st0                     ; 1 / length
    sahf
    jae .side                           ; the engine's y axis points down, and so does the direction of
    fchs                                ; a body that lies on the ground
.side:
    fld qword [esi+0x20]                ; the corner itself
    fsub qword [esp]
    fmul dword [esp+96]
    fld qword [esi+0x28]
    fsub qword [esp+8]
    fmul dword [esp+100]
    faddp st1, st0
    fld qword [esi+0x30]
    fsub qword [esp+16]
    fmul dword [esp+104]
    faddp st1, st0
    fmul st0, st1                       ; how far the corner is into the ground of that triangle
    ftst
    fnstsw ax
    fstp st0
    sahf
    ja .flat                            ; under its plane: the edge sticks up in front of the corner, a real one
    xor ecx, ecx
.normal:
    fld dword [esp+ecx*4+96]
    fmul st0, st1
    fstp dword [esi+ecx*4]
    inc ecx
    cmp ecx, 3
    jb .normal
    fstp st0
    fld dword [esi+0x80]                ; keep the friction direction square to the new one;
    fmul dword [esi]                    ; the engine makes it length 1 again after this
    fld dword [esi+0x84]
    fmul dword [esi+4]
    faddp st1, st0
    fld dword [esi+0x88]
    fmul dword [esi+8]
    faddp st1, st0
    xor ecx, ecx
.friction:
    fld dword [esi+ecx*4]
    fmul st0, st1
    fsubr dword [esi+ecx*4+0x80]
    fstp dword [esi+ecx*4+0x80]
    inc ecx
    cmp ecx, 3
    jb .friction
    jmp .flat
.wall:
    fstp st0
.flat:
    fstp st0
    add esp, 108
    popad
.done:
    mov ecx, [ebp+8]                    ; the two instructions the jump replaced
    fld dword [ecx+0xa0]
    push CONTACT_NORMAL_CONTINUE
    ret
seam_floor:   dd 0.7                    ; the least a triangle must face up or down to count as ground

; ---------------------------------------------------------------------------------------
; Communicator photo:
; The communicator shows the sender's photo once per message, in FUN_0048A230. The dashboard
; key (5) hides the panel and the photo, and on the next press FUN_0048ABE0 shows the panel
; again every frame, but not the photo: the message then stays without one until the next
; message. The sender's health bar is shown again every frame, so that comes back.
;
; Replaces "mov al, [esi+0x238]" (8A 86 38 02 00 00) at VA 0x48AD68, right after the panel
; is shown, with the communicator in esi. Shows the photo too, under the conditions the
; game shows it: there is one, it isn't still waiting for the panel, and the panel is on
; screen.
; ---------------------------------------------------------------------------------------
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

; ---------------------------------------------------------------------------------------
; Communicator, message while the panel leaves:
; When a message ends and nothing is waiting, the panel slides away for 3 seconds
; (FUN_0048A010, state 0x1000002). A message that arrives during those seconds was taken at
; once: its text went onto the leaving panel without its photo, and the panel is only slid
; back in from the "away" state (3), so the message stayed out of sight for its whole time
; and its voice was never played. Now it waits in the queue until the panel is away, and
; then comes in as any other message.
;
; New target of "jnz 0x48A0D8" (queue not empty) at VA 0x48A021, with the communicator in
; esi. 0x48A098 is the function's "no message" exit.
; ---------------------------------------------------------------------------------------
msg_wait:
    cmp dword [esi+0x34], 0x1000002     ; the panel is sliding away
    mov eax, 0x48a098
    je .go
    mov eax, 0x48a0d8
.go:
    jmp eax

; ---------------------------------------------------------------------------------------
; Third part: the redirected call in the SetEntries wrapper, at VA 0x4C9EF7, file 0xC9EF7.
; Replaces "push 0 / push eax / call [ecx+0x18]" (6A 00 50 FF 51 18), with the entries,
; the count and the first entry already pushed and the palette in eax.
; ---------------------------------------------------------------------------------------
section site follows=cave vstart=0x4c9ef7
    push eax
    call palette_set_entries

; ---------------------------------------------------------------------------------------
; Fourth part (v1.6.0): supersampling. In FUN_004518E0, VA 0x4518E0, file 0x518E0: 1081
; bytes of a function that nothing calls. No call or jump in the file leads into it and no
; pointer to it exists.
;
; DirectX 5 has no antialiasing to ask for. So with a level of 2 from the patcher the game
; gets a screen size of twice the display's in both directions, while the display keeps
; its own mode. The game's back buffer becomes a surface of that size, separate from the
; screen, and before every flip that surface is copied onto the real back buffer, scaled
; down. Everything the game draws, the 3D picture and the HUD, is in that copy. Whether the
; copy blends the four pixels into one is up to DirectDraw: Wine and Windows 10 do.
; ---------------------------------------------------------------------------------------
section spare follows=site vstart=0x4518e0

; Replaces startup's call of choose_resolution. Keeps the display mode, and gives the game
; twice that size when Direct3D accepts a render target that large.
supersample_size:
    call choose_resolution
    mov [REAL_WIDTH], ebx
    mov [REAL_HEIGHT], ebp
    mov eax, [SUPERSAMPLE_LEVEL]
    cmp eax, 2
    jb .out
    call local_ddraw
    je .out
    mov eax, [SUPERSAMPLE_LEVEL]
    mov ecx, ebp
    imul ecx, eax
    imul eax, ebx
    push ecx
    push eax
    push ecx
    push eax
    call probe
    test eax, eax
    pop eax
    pop ecx
    jz .out
    mov ebx, eax
    mov ebp, ecx
    mov [SUPERSAMPLE], eax
.out:
    ret

; Is the ddraw.dll the game loaded in the game's own folder? Then it is a replacement such
; as D7VK, dgVoodoo or DxWrapper, which draws the picture its own way: through D7VK the
; scaled copy showed up as a second, small picture. Those have their own antialiasing
; setting, so supersampling stays off. Returns equal when it is there. Keeps ebx, ebp, esi.
PATH_ROOM   equ 260
local_ddraw:
    push esi
    push edi
    sub esp, 2 * PATH_ROOM
    mov esi, esp                        ; the path of the game
    lea edi, [esp+PATH_ROOM]            ; the path of ddraw.dll
    push PATH_ROOM
    push esi
    push 0
    call [GetModuleFileNameA]
    push ddraw_name
    call [GetModuleHandleA]
    push PATH_ROOM
    push edi
    push eax
    call [GetModuleFileNameA]
    xchg ecx, eax                       ; its length; 0 compares as equal, so no supersampling either
.back:
    jecxz .compare
    dec ecx
    cmp byte [edi+ecx], 0x5c            ; the last backslash
    jne .back
    inc ecx
.compare:
    cmp ecx, ecx                        ; equal when there is nothing to compare
    repe cmpsb                          ; the folder, with that backslash
    lea esp, [esp+2*PATH_ROOM]
    pop edi
    pop esi
    ret

ddraw_name: db "DDRAW.DLL", 0

; Replaces the pushes of the height and width and the call of SetDisplayMode, with the
; depth and two zeros pushed, the DirectDraw object in eax and its vtable in ecx. The
; 8-bit mode, with the 3D card off, keeps the game's own 640x480 and gets no supersampling.
supersample_mode:
    pop edx
    cmp byte [0x5b37a0], 8
    jne .real
    and dword [SUPERSAMPLE], 0
    push screen_height
    push screen_width
    jmp .set
.real:
    push dword [REAL_HEIGHT]
    push dword [REAL_WIDTH]
.set:
    push eax
    push edx
    jmp [ecx+0x54]

; Replaces "push edx / push eax / call [ecx+0x30]", the game's GetAttachedSurface for its
; back buffer, with the address of BACK_SURFACE pushed. The game then goes on with the
; larger surface as its back buffer: its lock test, its Z-buffer and its 3D device.
supersample_surface:
    push BACK_SURFACE
    push edx
    push eax
    call [ecx+0x30]
    test eax, eax
    jnz .out
    cmp [SUPERSAMPLE], eax
    je .out
    mov eax, [BACK_SURFACE]
    mov [REAL_BACK], eax
    push DDSCAPS_3D_TARGET
    push screen_height
    push screen_width
    call MAKE_SURFACE
    add esp, 12
    mov [BACK_SURFACE], eax
    xor eax, eax
.out:
    ret 4

; Replaces "push 1 / push 0 / push eax / call [ecx+0x2c]", the flip, with the screen in
; eax and its vtable in ecx. Copies the larger surface onto the real back buffer first.
supersample_flip:
    mov edx, [REAL_BACK]
    test edx, edx
    jz .flip
    push eax
    push 0
    push 0x1000000                      ; DDBLT_WAIT
    push 0                              ; all of the larger surface
    push dword [BACK_SURFACE]
    push 0                              ; onto all of the back buffer
    push edx
    mov ecx, [edx]
    call [ecx+0x14]                     ; Blt
    pop eax
    mov ecx, [eax]
.flip:
    push 1
    push 0
    push eax
    call [ecx+0x2c]
    ret
