# Mouse Atlas

**Learn mouse gestures by doing them.** Mouse Atlas is a native Windows 11 trainer written in Zig. It teaches 209 context-specific skills across Windows, graphical Emacs, Windows Terminal, Firefox and the Logitech M720 Triathlon.

[Download Windows x64](https://github.com/draychev/zig-teach-mouse-gestures/releases/latest/download/MouseAtlas-x64.exe) · [Download Windows ARM64](https://github.com/draychev/zig-teach-mouse-gestures/releases/latest/download/MouseAtlas-arm64.exe) · [Releases and checksums](https://github.com/draychev/zig-teach-mouse-gestures/releases)

Run the appropriate `.exe` directly. Most Intel and AMD PCs use x64. No installer, account, network connection or separate runtime required.

![Mouse Atlas showing Terminal rectangle selection, with just the worker names highlighted](preview.png)

## Start with three discoveries

1. **Windows → Choose what happens on drop.** Hold the right button on A, drag to B and release. In Explorer, this lets you choose the operation *after* dragging.
2. **Firefox → Select by whole words.** Tap once, press again and keep the button down. Move to B before releasing. In actual text, try dragging backward as well.
3. **Terminal → Select a rectangular block.** Hold Alt and drag from A to B to isolate a column. Compare with an ordinary drag, then try holding the third click to select by line.

The project was inspired by [Hidden vocabulary of the mouse](https://pluralist.net/t/hidden-vocabulary-of-the-mouse-2026-11-30/366). The goal is comprehensive, practical mastery: a fast, compact, native trainer with rich visual examples, hands-on exams and long-term review. Prefer teaching a useful effect clearly over making the program smaller at the expense of understanding.

## Learn, test, remember

| Section | Lessons | Examples |
| --- | ---: | --- |
| Windows | 83 | Explorer operations, desktop, taskbar groups, Snap, title-bar shake, virtual desktops, text and scrollbars |
| Emacs | 36 | Syntax-aware selection, regions, kill ring, mode lines, windows, menus and wheel bindings |
| Terminal | 29 | Word, line and block selections, mouse reporting, tabs, panes, hyperlinks and zoom |
| Firefox | 45 | Navigation, tab management, Split View, link text, table cells, autoscroll and bookmarks |
| M720 | 16 | Ratchet and free-spin, wheel press and tilt, thumb buttons, custom gesture mappings and timing |

- **Learn:** choose a tab. Type to filter that section by goal, target, input or tip. Scroll the table or use the arrow keys. Click a related gesture to compare different actions on the same target or the same input across apps. Widen the window to show a Gesture column and make it taller for more rows. Watch the keycaps beside the highlighted mouse controls and hold those keys while performing the gesture on the practice pad. The animated pointer demonstrates the motion. Use **Replay demo** or switch motion off.
- **Exam:** ten randomly selected tasks from the current section, with the input instructions hidden. Start on A; for a drag, release on B. For shake, keep holding and reverse sideways three times. For autoscroll, click and release the wheel before moving to B. `F1` reveals the answer. **Skip** records a miss if the hardware is unavailable.
- **Rate:** after a match, pick Again, Hard, Good (`Enter`) or Easy. The buttons preview the next due date in days. A miss or revealed answer keeps the rated lesson due today. The exam score counts unaided successes rated Hard or better.
- **Review:** a shuffled session of all due lessons across all tabs. Repeat Review for remaining misses. Green dots mark scheduled lessons, orange dots mark due lessons. `Esc` exits a session or clears the filter.

**What gets checked?** The app recognizes Windows input in its own practice pad: buttons, modifiers, click cadence, motion, destination, horizontal and vertical wheel events, hover, shake and navigation commands. The pad models the gesture; it does not manipulate your files, shell, browser, clipboard or other applications. For multi-step tasks, the tip explains the setup and follow-through in the real app. Practice there too. The lesson count includes different uses of the same movement. Versions, settings, extensions, major modes and custom bindings make an exhaustive list impossible.

**M720:** press the wheel itself for middle click. The switch behind it changes mechanical wheel mode. Easy-Switch changes the connected device. These switches are not ordinary application inputs. For optional thumb-rest drills, configure the suggested assignments in Logi Options+ for the trainer. Mouse Atlas sees the resulting Windows event, not the physical sweep, the wheel's mechanical state or a device switch. A standard mouse works for most of the curriculum.

## Spaced repetition and credit

Credit to **Piotr Woźniak** and **SuperMemo** for the classic [SM-2 algorithm](https://www.super-memory.com/english/ol/sm2.htm) (1987). This is an independent implementation, with no machine learning. Each lesson starts at ease 2.50. Successful intervals are 1 day, 6 days, then the previous interval multiplied by ease and rounded up. Ease uses the SM-2 quality formula with a floor of 1.30.

Trainer adaptations: ratings map to 1/3/4/5, skips to 0, and assisted or missed attempts are capped at 2. A failed recall resets the streak and is due again today. Successful early practice does not advance the schedule. Intervals are capped at 36,500 days. Days roll over at midnight UTC; starting Review refreshes the date.

Progress is local to the Windows account in `HKEY_CURRENT_USER\Software\MouseAtlas`, value `SM2v1`. Only lesson identifiers and scheduling counters are stored. No input history or telemetry. Cleaning the build or replacing the executable preserves progress. To reset, close the app and remove only that value.

## Build and run on Windows

Install **Zig 0.14.1 or 0.16.0** and **GNU Make** with `zig` and `make` on `PATH`. From the repository root in PowerShell or Command Prompt:

```powershell
make run
```

This removes the project-local `zig-out` and `.zig-cache`, builds `ReleaseSmall` for Windows x64 or ARM64, then launches `zig-out\bin\MouseAtlas.exe`. Close a previously running build before cleaning. `make build` builds incrementally, `make clean` removes build output, and `make test` runs the host tests.

Without Make, or to cross-compile:

```sh
zig build test
zig build -Doptimize=ReleaseSmall
zig build -Dtarget=aarch64-windows-gnu -Doptimize=ReleaseSmall --prefix zig-out/arm64
```

The default Zig build targets Windows x64. On Linux, `make run` uses Wine; set `WINE` to the path of the Wine launcher if necessary. The UI uses Win32 window and mouse messages, per-monitor DPI awareness, Windows 11 DWM caption styling and double-buffered GDI drawing. No embedded browser or external UI framework.

## Contributing and releases

Lessons live in `src/lessons.txt`: `target|goal|modifiers|action|tip` under a numbered section. Keys derive from section and goal, so reordering lessons or editing tips preserves progress. Add new recognition behavior and host tests in `src/core.zig`. The app and native drawing live in `src/main.zig` and `src/win.zig`. See [AGENTS.md](AGENTS.md) for public-repository safeguards.

For a release, update `atlas.rc`, run tests and both release builds above, check the practice, exam and review flows, and inspect the distribution files. Commit and push the reviewed source. Publish a GitHub Release tagged at that commit with `MouseAtlas-x64.exe`, `MouseAtlas-arm64.exe`, and `SHA256SUMS.txt`. GitHub provides the corresponding source archive. Do not package local caches, progress, logs or debugging files.

## References

- [Microsoft: Windows shortcuts](https://support.microsoft.com/en-gb/accessibility/windows/keyboard-shortcuts-in-windows) and [Windows Terminal selection](https://learn.microsoft.com/en-us/windows/terminal/selection)
- [GNU Emacs: mouse commands](https://www.gnu.org/software/emacs/manual/html_node/emacs/Mouse-Commands.html), [words and lines](https://www.gnu.org/software/emacs/manual/html_node/emacs/Word-and-Line-Mouse.html), [menus](https://www.gnu.org/software/emacs/manual/html_node/emacs/Menu-Mouse-Clicks.html) and [mode lines](https://www.gnu.org/software/emacs/manual/html_node/emacs/Mode-Line-Mouse.html)
- [Mozilla: mouse shortcuts](https://support.mozilla.org/en-US/kb/mouse-shortcuts-perform-common-tasks) and [Split View](https://support.mozilla.org/en-US/kb/split-view-firefox)
- [Logi Options+](https://www.logitech.com/software/logi-options-plus.html)

License: [GNU GPL v3](LICENSE).
