# SPDX-FileCopyrightText: © 2024 Tiny Tapeout
# SPDX-License-Identifier: Apache-2.0

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles

# Move codes
ROCK = 0
PAPER = 1
SCISSORS = 2
INVALID = 3


async def play_round(dut, p1, p2):
    # Set both moves with play low, press play, then release it
    dut.ui_in.value = p1 | (p2 << 2)
    await ClockCycles(dut.clk, 2)
    dut.ui_in.value = p1 | (p2 << 2) | (1 << 4)
    await ClockCycles(dut.clk, 2)
    dut.ui_in.value = p1 | (p2 << 2)
    await ClockCycles(dut.clk, 2)

    # Split uo_out into (result, P1 score, P2 score)
    out = int(dut.uo_out.value)
    return out & 3, (out >> 2) & 7, (out >> 5) & 7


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
    dut.ui_in.value = 1 << 5
    await ClockCycles(dut.clk, 2)
    assert int(dut.uo_out.value) == 0
