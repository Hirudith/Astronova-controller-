# Astronova mode controller

This is the mode controller for Project Astronova, which studies space-weather-aware adaptive fault tolerance for SRAM-FPGAs on the ground and in aircraft. The controller reads space-weather alert messages and decides when the protected circuit should run with triple modular redundancy (TMR) switched on.

> **Drafted by Claude (AI) for the Astronova workspace, November 2026.** The circuit has been run in simulation. It has not yet been built in Vivado or tested on the board.

## Where it sits in the system

```
PC (alert feed) --serial--> alert receiver --> mode_controller_tmr --tmr_en--> switchable-TMR design
```

The PC sends alert messages over the serial link. The controller turns them into one signal, `tmr_en`, that switches the design's TMR on or off. The target board is the Digilent Nexys A7-100T (XC7A100T).

## Files

| File | What it is |
|---|---|
| `rtl/mode_controller.v` | The controller: a three-state machine with hysteresis, minimum dwell, a staleness watchdog and a fallback |
| `rtl/mode_controller_tmr.v` | Three copies of the controller and a voter, so that an upset in one copy is outvoted |
| `rtl/majority_voter.v` | Bitwise 2-out-of-3 voter used by the TMR wrapper |
| `tb/tb_controller.v` | Testbench with 14 checks, including a fault planted in one controller copy |

All files are Verilog-2001.

## How it behaves

The controller has three states:

| State | `state` | `tmr_en` | Meaning |
|---|---|---|---|
| NORMAL | 0 | 0 | Space weather is quiet, so TMR is off |
| PROTECT | 1 | 1 | An alert is active, so TMR is on |
| SAFE | 2 | 1 (when `FAILSAFE_PROTECT = 1`) | The alert feed has gone silent, or the state value is invalid |

It follows these rules:

- **Hysteresis.** Protection switches on after `UP_COUNT` alert messages in a row. It switches off after `DOWN_COUNT` normal messages in a row. One odd message cannot flip the mode.
- **Minimum dwell.** Once protection is on, it stays on for at least `DWELL_TICKS`. Switching on is never delayed, only switching off.
- **Staleness watchdog.** If no valid message arrives for `STALE_TICKS`, the controller goes to SAFE and raises `stale`.
- **Fallback in SAFE.** With `FAILSAFE_PROTECT = 1`, protection is forced on. With `0`, the last mode is kept.
- **Leaving SAFE.** After `RECOVER_COUNT` fresh messages, the controller goes to PROTECT if the latest message was an alert, or to NORMAL if it was not.
- **Illegal state.** Any unknown state value sends the controller to SAFE.

An alert message counts as an alert when `alert_level >= ON_LEVEL`. The levels are 0 normal, 1 elevated and 2 extreme.

## Ports

| Port | Direction | Width | Description |
|---|---|---|---|
| `clk` | in | 1 | System clock |
| `rst` | in | 1 | Synchronous reset, active high |
| `tick` | in | 1 | Slow timing strobe, one clock cycle wide (for example once per millisecond) |
| `alert_valid` | in | 1 | One-cycle pulse: a checked alert message has arrived |
| `alert_level` | in | 2 | 0 normal, 1 elevated, 2 extreme |
| `tmr_en` | out | 1 | 1 means TMR should be on |
| `state` | out | 2 | 0 NORMAL, 1 PROTECT, 2 SAFE |
| `stale` | out | 1 | No valid message for `STALE_TICKS` |
| `disagree` | out | 1 | TMR wrapper only: the three copies do not agree, so log it |

## Parameters

| Parameter | Default | Meaning |
|---|---|---|
| `ON_LEVEL` | 1 | Alert level at or above which protection is wanted |
| `UP_COUNT` | 2 | Alert messages in a row needed to switch on |
| `DOWN_COUNT` | 3 | Normal messages in a row needed to switch off |
| `RECOVER_COUNT` | 3 | Fresh messages needed to leave SAFE |
| `DWELL_TICKS` | 1000 | Minimum time in PROTECT, in ticks (1 s with a 1 ms tick) |
| `STALE_TICKS` | 5000 | Silence before going to SAFE, in ticks (5 s with a 1 ms tick) |
| `FAILSAFE_PROTECT` | 1 | 1 forces protection on in SAFE; 0 keeps the last mode |

These defaults are first estimates. The final values are open project decisions: D7 for the counts and times, and D6 for the fallback.

## Limits of the TMR wrapper

The three copies share the clock, reset and inputs, and the output voter is a single point of failure. The wrapper protects the controller's own flip-flops against single upsets. It does not make the controller immune. The `DONT_TOUCH` attribute is there to stop Vivado from merging the three copies into one. Check after synthesis that three copies are still present.

## Running the testbench

You need [Icarus Verilog](https://steveicarus.github.io/iverilog/). On Windows, it works in WSL (`sudo apt install iverilog`).

```bash
iverilog -g2005 -o tb_controller.vvp tb/tb_controller.v rtl/mode_controller_tmr.v rtl/mode_controller.v rtl/majority_voter.v
vvp -n tb_controller.vvp
```

The run should end with:

```
PASS tb_controller: 14 checks
```

The testbench uses short times (`DWELL_TICKS = 20`, `STALE_TICKS = 50`, one tick every 10 clocks) so that it finishes quickly. It checks hysteresis, dwell, alternating messages, entering and leaving SAFE, both fallback choices, a corrupted copy being outvoted, and an illegal state value.

## Status

- [x] Simulated with Icarus Verilog 12: 14 of 14 checks pass
- [ ] Built in Vivado for the XC7A100T (size, timing, three copies kept)
- [ ] Tested on the Nexys A7 with the serial alert feed
- [ ] Parameter values decided (D6, D7)

## Licence

Apache License 2.0. See [LICENSE](LICENSE).
