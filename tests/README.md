# The tests

They play the real game. Every test is a small mod that starts Barony by itself, does something, looks at what happened
and ends the game with a verdict. Some go further: one fights all 40 waves of [WaveArena](../examples/WaveArena), one plays
[EndlessMode](../examples/EndlessMode) down to floor 43, and 48 are online games between two copies of Barony on one PC,
more than half of them on a bad connection made on purpose, with messages lost or late.

A full run takes about six minutes and nothing shows on the screen: the games are hidden, muted, and play as fast as the
PC can go.

## Running them

Windows, an installed Barony, Python 3.12 or newer, [Node](https://nodejs.org) 20 or newer, Git, and Visual Studio's C++ tools (for the
small library that lets two copies talk to each other).

```
python tests/run_all_tests.py                      everything
python tests/run_all_tests.py --only Spell         the tests with "Spell" in their line
python tests/run_all_tests.py --try "HelloTest"    a test that is not in the list
```

The first run makes six copies of the game next to this repository, in `SAM-test-copies`. Your own Barony and its saves
are only read, never changed. The tests use the `barony.exe` you built (`../Barony/build-steam`), or the installed one if
there is none. The options are at the top of [run_all_tests.py](run_all_tests.py).

When a test fails, the runner says why: the check, the calls a crash happened in, where a game hangs, or which player
died of what.

## What is here

| | |
|---|---|
| [all_tests.txt](all_tests.txt) | the list: one run a line, with its options |
| [mods/](mods) | the test mods, one folder for each thing tested |
| [tools/](tools) | how it works underneath, and tools for people who change S.A.M |

| Tool | What it is for |
|---|---|
| `tools/build.sh` | builds the game with the names a crash report needs |
| `tools/run_mp_test.sh` | one online test with two copies |
| `tools/coverage.py` | which functions and events no test uses |
| `tools/returns.py` | functions whose description promises an answer and whose code gives none |
| `tools/why_check.py` | fails in seven ways on purpose: does the runner still say why? |
| `tools/stacks.py` | where a running game spends its time |
| `tools/mouse_check.py` | does a hidden test move the real mouse? |
| `tools/loopback_net/` | keeps online tests on this PC, loses messages on purpose, and makes the test copies fast |
| `tools/unix/run_tests.py` | the same list on Linux and macOS (unreleased), with a game built by [build.sh](../tools/unix/build.sh) |
| `node tests/tools/doc.mjs sam_x` | what the reference promises about a function, in one line |

## A test for your own mod

[docs/testing-mods.md](../docs/testing-mods.md) shows how to write one. `--also my_tests/list.txt` adds a list of your own
to the run.
