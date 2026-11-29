# SPDX-FileCopyrightText: © 2024 Tiny Tapeout
# SPDX-License-Identifier: Apache-2.0

import os

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles, FallingEdge, RisingEdge

# Move codes
ROCK = 0
PAPER = 1
SCISSORS = 2
INVALID = 3

# Control bits on ui_in
PLAY = 1 << 4
CLEAR = 1 << 5
OSC_EN = 1 << 6
DEBOUNCE = 1 << 7

# The gate-level test (GATES=yes) runs much slower, so it skips the
# 262,144-clock debounce soak. Everything else runs in both.
GATE_LEVEL = os.environ.get("GATES") == "yes"


def winner(p1, p2):
    # Expected result: 0 = none, 1 = P1 won, 2 = P2 won, 3 = tie
    if p1 == INVALID or p2 == INVALID:
        return 0
    if p1 == p2:
        return 3
    if (p1, p2) in [(ROCK, SCISSORS), (PAPER, ROCK), (SCISSORS, PAPER)]:
        return 1
    return 2


def split(out):
    # Split uo_out into (result, P1 score, P2 score)
    return out & 3, (out >> 2) & 7, (out >> 5) & 7


async def play_round(dut, p1, p2, hold=2):
    # Set both moves with play low, press play for `hold` clocks, then release.
    # play goes through a 2 flip-flop synchronizer, so it needs at least
    # 2 clocks high, then the result appears 1 clock later.
    dut.ui_in.value = p1 | (p2 << 2)
    await ClockCycles(dut.clk, 2)
    dut.ui_in.value = p1 | (p2 << 2) | PLAY
    await ClockCycles(dut.clk, hold)
    dut.ui_in.value = p1 | (p2 << 2)
    await ClockCycles(dut.clk, 3)
    return split(int(dut.uo_out.value))


async def clear_scores(dut):
    # clear also goes through a synchronizer, so hold it for a few clocks
    dut.ui_in.value = CLEAR
    await ClockCycles(dut.clk, 4)
    dut.ui_in.value = 0
    await ClockCycles(dut.clk, 3)
    assert int(dut.uo_out.value) == 0


@cocotb.test()
async def test_project(dut):
    dut._log.info("Start")

    # Set the clock period to 10 us (100 KHz)
    clock = Clock(dut.clk, 10, unit="us")
    cocotb.start_soon(clock.start())

    # Reset
    dut._log.info("Reset")
    dut.ena.value = 1
    dut.ui_in.value = 0
    dut.uio_in.value = 0
    dut.rst_n.value = 0
    await ClockCycles(dut.clk, 10)
    dut.rst_n.value = 1

    dut._log.info("Test project behavior")

    # Wait for reset to settle
    await ClockCycles(dut.clk, 2)

    # Rock beats scissors: P1 wins, P1 score = 1
    assert await play_round(dut, ROCK, SCISSORS) == (1, 1, 0)

    # Paper beats rock: P2 wins, P2 score = 1
    assert await play_round(dut, ROCK, PAPER) == (2, 1, 1)

    # Same move: tie, scores unchanged
    assert await play_round(dut, PAPER, PAPER) == (3, 1, 1)

    # Invalid move: no result, scores unchanged
    assert await play_round(dut, INVALID, ROCK) == (0, 1, 1)

    # Clear resets both scores and the result
    await clear_scores(dut)

    # All 16 move combinations, each from a cleared state
    dut._log.info("Test every move combination")
    for p1 in range(4):
        for p2 in range(4):
            r = winner(p1, p2)
            expected = (r, 1 if r == 1 else 0, 1 if r == 2 else 0)
            assert await play_round(dut, p1, p2) == expected, f"p1={p1} p2={p2}"
            await clear_scores(dut)

    # Holding play down for many clocks still counts as one round
    dut._log.info("Test holding play counts once")
    assert await play_round(dut, ROCK, SCISSORS, hold=20) == (1, 1, 0)
    await clear_scores(dut)

    # Scores stop at 7 instead of wrapping back to 0
    dut._log.info("Test scores stop at 7")
    for i in range(9):
        result = await play_round(dut, ROCK, SCISSORS)
        assert result == (1, min(i + 1, 7), 0), f"P1 win {i + 1}"
    for i in range(9):
        result = await play_round(dut, ROCK, PAPER)
        assert result == (2, 7, min(i + 1, 7)), f"P2 win {i + 1}"
    await clear_scores(dut)

    # Ring oscillator is off (ui_in[6] low), so its divider outputs stay at 0.
    # The oscillator itself can't run in simulation: with zero-delay gates the
    # ring would loop forever, so it is only measured on the real chip.
    dut._log.info("Test oscillator outputs are quiet when disabled")
    assert int(dut.uio_out.value) == 0
    assert int(dut.uio_oe.value) == 0xF8  # uio[2:0] inputs, uio[7:3] outputs

    # Debounce on (ui_in[7] high): short bounces on play are ignored
    dut._log.info("Test debounce")
    dut.ui_in.value = DEBOUNCE
    await ClockCycles(dut.clk, 2)
    for _ in range(5):
        dut.ui_in.value = DEBOUNCE | ROCK | (SCISSORS << 2) | PLAY
        await ClockCycles(dut.clk, 3)
        dut.ui_in.value = DEBOUNCE | ROCK | (SCISSORS << 2)
        await ClockCycles(dut.clk, 3)
    await ClockCycles(dut.clk, 5)
    assert int(dut.uo_out.value) == 0  # bouncing never counted

    if not GATE_LEVEL:
        # A steady press only counts after 2^18 = 262144 clocks: nothing yet
        # at 262000, counted once by 263000
        dut.ui_in.value = DEBOUNCE | ROCK | (SCISSORS << 2) | PLAY
        await ClockCycles(dut.clk, 262000)
        assert int(dut.uo_out.value) == 0
        await ClockCycles(dut.clk, 1000)
        assert split(int(dut.uo_out.value)) == (1, 1, 0)

    # Test mode (uio_in[2] high): the divider runs from clk instead of the ring,
    # so its outputs can be checked against a known count. The counter steps on
    # each falling edge, so after n falling edges it holds n. This reaches the
    # 2^8, 2^12 and 2^16 taps; the 2^20 and 2^24 taps are checked to still be 0.
    dut._log.info("Test divider through the test clock")
    dut.ui_in.value = 0
    dut.uio_in.value = 0b100
    dut.rst_n.value = 0
    await ClockCycles(dut.clk, 2)
    await RisingEdge(dut.clk)
    dut.rst_n.value = 1

    def expected_taps(n):
        taps = [7, 11, 15, 19, 23]  # uio_out[3..7]
        value = 0
        for k, bit in enumerate(taps):
            value |= ((n >> bit) & 1) << (k + 3)
        return value

    n = 0
    for target in [100, 128, 255, 256, 2047, 2048, 4096, 32768, 33000]:
        await ClockCycles(dut.clk, target - n, FallingEdge)
        n = target
        await RisingEdge(dut.clk)
        assert int(dut.uio_out.value) == expected_taps(n), f"after {n} clocks"
