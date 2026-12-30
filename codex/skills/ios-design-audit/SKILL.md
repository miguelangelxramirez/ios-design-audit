---
name: ios-design-audit
description: Audit and improve how an iOS screen looks, using real simulator screenshots in Light, Dark, large text, Increase Contrast and Reduce Transparency. Use when asked to design, redesign, polish or review an iOS, iPhone, SwiftUI, React Native or Flutter screen, to make an app look less AI-generated, to check Liquid Glass, Dark Mode, Dynamic Type or contrast, or before calling any UI work finished.
---

# iOS design audit

Code that looks right often breaks on screen. Don't judge a screen from its code: capture it, look at it, fix it, capture it again.

## The tool

`iosdesign` ships next to this file. Run it through bash: `bash <this skill's directory>/scripts/iosdesign`. The first run compiles a small Swift file and needs Xcode.

- `iosdesign check <name> [--bundle <id>]` takes the screen that is open in the booted simulator under several settings, joins the shots in one sheet, and measures what it can: Dark Mode or text size that changes nothing, text cut with "…", text touching the edge, low contrast, tiny text. It puts the simulator settings back.
- `iosdesign scan <folder>` lists Swift lines that often cause trouble. Hints, not errors. SwiftUI only.

With `--bundle` it relaunches the app to check Reduce Transparency too. Use it only if the app opens on the screen you're checking, or pass `--launch-arg` to get there. With several booted simulators, pass `--device <udid>`.

If simulator commands fail with `CoreSimulatorService connection became invalid`, the sandbox is blocking them. This is normal in Codex. Ask for approval to run `iosdesign` outside the sandbox. If you can't ask, stop and tell the person what to allow. Don't look for a way around it.

## Workflow

1. **Know the screen.** Read its code. In one line each: who uses it, the one thing they came to do, and what must stand out. If the project has its own design rules, colors or components, they win over anything here.
2. **Capture it as it is.** Build, install, launch, open the screen, then `iosdesign check <name>`. **Open the sheet image and look at every column** before editing. If there's no app yet, build the first version and start here.
3. **List the problems**, most serious first: can't read it or can't use it, then hierarchy, then polish. Give each one the column where you saw it.
4. **Fix them in the code**, using `references/checklist.md`. For glass, read `references/liquid-glass.md` first. Keep the data, the behavior and the copy unless you were asked to change them.
5. **Rebuild, reinstall, relaunch and run `check` again** with the same name. It tells you what is gone and what is new. Look at the new sheet next to `sheet-previous.png`. A fix for large text often breaks the normal size.
6. Stop when nothing serious is left, or after three rounds. **Report** what you changed, what is still wrong and what you couldn't check.

## Read the results with care

- Findings are measurements from a screenshot. Low contrast on a disabled button, or a name the person typed, can be fine. Say why you skip one.
- No findings doesn't mean good design. Hierarchy, spacing and taste need your eyes on the sheet.
- "The screen moved by itself" means an animation or live data was running. Stop it or don't trust the comparison.
- It can't measure tap targets, VoiceOver, motion or how it feels in the hand. Check tap targets in the code (44 by 44 points). Never claim that a screen is accessible because this passed.
