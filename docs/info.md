<!---

This file is used to generate your project datasheet. Please fill in the information below and delete any unused
sections.

You can also include images in this folder and reference them in the markdown. Each image must be less than
512 kb in size, and the combined size of all images must be less than 1 MB.
-->

## How it works

This chip is a referee for a two-player game of rock-paper-scissors. Each player sets a 2-bit move on the input pins (00 = rock, 01 = paper, 10 = scissors, 11 = invalid). When the play input goes from low to high, the chip judges the round, shows the result, and adds a point to the winner's score. Ties show a tie result without changing either score.

The scores are 3-bit counters, so each one can go up to 7 and then stops there. A round with an invalid move does not change the scores and sets the result to 00 (no result). The clear input resets both scores and the result to zero, and holds them there as long as it stays high.

Edge detection on the play input means holding the button down only counts as one round. The play and clear inputs each go through two flip-flops (a synchronizer) so a button press that lands right on a clock edge can't cause a glitch. A real switch also "bounces" for a few milliseconds when pressed, which could count as several rounds. Setting ui[7] high turns on a debounce filter: play only changes after it has stayed the same for 262,144 clock cycles (about 5 ms at 50 MHz). With ui[7] low the filter is off.

### Ring oscillator

The chip also has a ring oscillator: a NAND gate followed by a chain of 70 inverters, with the loop closed from one of four points. That gives 15, 31, 51 or 71 inverting stages, picked with uio[1:0] (00 = 15, 01 = 31, 10 = 51, 11 = 71). Because the number of stages is always odd, the loop can never settle and oscillates on its own. How fast it runs depends only on the real delay of the gates on the silicon.

Measuring all four lengths separates two things. The period grows by the same amount for every extra inverter, so plotting period against number of stages gives a straight line. Each edge has to travel around the loop twice per period (once rising, once falling), so the slope is twice the delay of one inverter, and the offset is twice the fixed delay of the NAND, the selector and the wiring. Comparing that measured inverter delay with what the open-source timing models predict is the experiment.

ui[6] turns the oscillator on. Its output is too fast to measure directly on a pin, so it drives a 24-bit ripple counter that divides it down. uio[3] shows the oscillator frequency divided by 2^8, uio[4] by 2^12, uio[5] by 2^16, uio[6] by 2^20 and uio[7] by 2^24.

Setting uio[2] high is a test mode: the counter runs from the normal clock instead of the ring, so the divider can be checked with a known input.

## How to test

1. Make sure ui[4] (play) and ui[5] (clear) are low, then reset the design (rst_n low, then high).
2. Set player 1's move on ui[1:0] and player 2's move on ui[3:2].
3. Pulse ui[4] (play) high, then low. If play is a physical switch or button, set ui[7] high first to turn on the debounce. If the RP2040 drives play, leave ui[7] low.
4. Read the result on uo[1:0]: 01 = player 1 won, 10 = player 2 won, 11 = tie, 00 = no result.
5. Read player 1's score on uo[4:2] and player 2's score on uo[7:5].
6. Set ui[5] (clear) high, then back low, to reset both scores and the result.

Example: rock (00) vs scissors (10) gives uo[1:0] = 01 and player 1's score goes up by one.

To test the ring oscillator:

1. Keep uio[2] low, and reset the design so the counter starts from zero.
2. Pick a ring length with uio[1:0]. Only change the length while ui[6] is low: switching while the ring is running can leave more than one pulse travelling around the loop, which makes it run at a multiple of the real frequency. Turning ui[6] off clears it.
3. Set ui[6] high to start the oscillator.
4. Measure the frequency on one of the outputs uio[3] to uio[7] with a frequency counter, oscilloscope, or the RP2040 on the demo board.
5. Multiply by the divide ratio to get the oscillator frequency. For example, if uio[3] reads 400 kHz, the oscillator runs at 400 kHz x 256 = 102.4 MHz.
6. Repeat for all four lengths. The period is 1 / frequency. Plot period against 2 x stages: the slope is the delay of one inverter.

The slowest outputs blink slowly enough to see on an LED.

## External hardware

None. The inputs can be set with the DIP switches on the demo board and the outputs read as raw bits on the LEDs or the individual segments of the 7-segment display.
