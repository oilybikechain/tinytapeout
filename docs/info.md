<!---

This file is used to generate your project datasheet. Please fill in the information below and delete any unused
sections.

You can also include images in this folder and reference them in the markdown. Each image must be less than
512 kb in size, and the combined size of all images must be less than 1 MB.
-->

## How it works

This project renders the **OIIA Spinning Cat (`ooo iiii iiii aaa`)** animation and chiptune melody in real time at **640×480 @ 60 Hz** VGA without a framebuffer, fitting inside a single Tiny Tapeout tile:

* **360° Cat Sprite ROM:** Stores 8 rotation angles of a 16×16, 2-bit-per-pixel cat sprite (transparent, dark tabby fur, white fur, and pink nose/ears) in a flat 128×32-bit combinational ROM, upscaled 16× on the fly to a 256×256 centered sprite.
* **Rhythm Sequencer & Animation:** A 32-step sequencer (~135 BPM, advancing every 7 VGA frames) alternates between an idle front-facing stare and a high-speed 60 FPS spin (7.5 rotations/second) synchronized to the `O-I-I-A-I` cadence with vertical syllable bounce and horizontal spin wobble.
* **Karaoke Banner & Dynamic Backdrop:** Combinational coordinate comparators draw an `"O I I A I"` banner at the top of the screen that highlights each active syllable in yellow, while switching the background from a green-screen studio backdrop to a rainbow strobe pattern during spins.
* **Chiptune Audio:** A programmable frequency divider generates a square-wave melody synced to each syllable (F3 for `"O"`, A4 for `"A"`, and C5/D5 for `"I"`) on `uio_out[7]`.

## How to test

1. Supply a **25.175 MHz** clock (`clk`) and pulse reset (`rst_n` low, then high).
2. Connect a VGA monitor via the **TinyVGA PMOD** on `uo_out` and, optionally, a speaker/headphones via the **Tiny Tapeout Audio PMOD** on `uio_out`.
3. Toggle the input switches (`ui_in`) to control playback:
   * **`ui_in[0]`**: Enable non-stop turbo spin mode (skips the idle pause).
   * **`ui_in[1]`**: Force the rainbow rave background on at all times.
   * **`ui_in[2]`**: Mute the square-wave audio output on `uio_out[7]`.

## External hardware

* **TinyVGA PMOD** connected to `uo_out` for 6-bit RGB (`RGB222`) VGA video output.
* **Tiny Tapeout Audio PMOD** (or a simple RC low-pass filter and speaker) connected to `uio_out[7]` for chiptune audio output.
