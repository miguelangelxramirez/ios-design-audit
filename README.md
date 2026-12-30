# iOS Design Audit

**A skill for Claude Code and Codex that looks at your iOS screen before it calls the design done.**

Coding agents check one screenshot, in Light Mode, at the default text size. This skill makes them look at six: Light, Dark, large text, the largest text, Increase Contrast and Reduce Transparency. It joins them in one image, measures what it can, and the agent fixes what it sees.

![One screen of a water tracker in six settings. At the largest text size the goal and the three buttons are cut off](assets/sheet.png)

*A water tracker that Claude Code built without this skill. In Light Mode it looks finished. At the largest text size, the goal and all three buttons are cut off.*

```
water: 12 measured findings
  [cut] Largest text: “of 2,000 ...” is cut off with an ellipsis.
  [cut] Largest text: “+2...” is cut off with an ellipsis.
  [contrast] “+150 ml” is hard to read: Light 3.5:1, Dark 3.2:1. Aim for 4.5:1, or 3:1 for large text.
  …
```

## Install

Needs a Mac with Xcode and a booted iOS Simulator. Nothing else: no account, no server, and nothing leaves your Mac.

```bash
# Any agent that reads skills
npx skills add miguelangelxramirez/ios-design-audit

# Claude Code plugin
claude plugin marketplace add miguelangelxramirez/ios-design-audit
claude plugin install ios-design-audit@ios-design-audit

# Codex plugin
codex plugin marketplace add miguelangelxramirez/ios-design-audit
codex plugin add ios-design-audit@ios-design-audit
```

Codex runs commands in a sandbox that can block the simulator. The capture then fails with `CoreSimulatorService connection became invalid`, as it did for us with `codex exec`. In a normal session, Codex can ask you to run `iosdesign` outside the sandbox.

Use one of the three. The first run compiles a small Swift file, which takes a few seconds.

## Use it

Open your app in the Simulator, on the screen you care about, and ask:

> Audit the design of this screen and fix it.

> Check this screen in Dark Mode and with large text before you finish.

The agent captures the screen, lists the problems, edits the code, rebuilds and captures it again. It works on whatever is on the screen, so SwiftUI, UIKit, React Native and Flutter apps are all fine.

By hand:

```bash
skills/ios-design-audit/scripts/iosdesign check checkout --bundle com.example.shop
skills/ios-design-audit/scripts/iosdesign scan Sources
```

| Command | What it does |
|---|---|
| `check <name>` | Captures the open screen in every setting, joins the shots, measures them, compares with the last run and puts your simulator back as it was. With `--bundle` it relaunches the app to check Reduce Transparency too. Exit code 3 if it finds something. |
| `scan <folder>` | Lists Swift lines that often cause trouble, such as fixed font sizes. Hints, not errors. |
| `devices` | Lists the booted simulators. |

Everything goes to `.iosdesign/` in the current folder, including `sheet.png` and `report.md`.

## Does it help? What we measured

We gave the same two tasks to Claude Code (Sonnet) without a skill and with five different skills, this one included. One run each, so read it as an example and not as a ranking.

| | New screen: water tracker | Redesign: order screen |
|---|---|---|
| No skill | 10 low-contrast texts, 2 cut | 7 low-contrast texts |
| Four other design skills | 6 to 10 low-contrast texts, 0 to 2 cut | 5 to 7 low-contrast texts |
| This skill | None | 1 low-contrast text |

- That count comes from our own tool, so this skill has the home advantage: it tells the agent to fix exactly what gets counted.
- Two other AI models ranked the screens without knowing who made them. Both put this skill's water tracker first of six.
- On the redesign they disagreed. One put ours first. The other put it **last**, behind the version made with no skill at all.

The full test, with every screen, is in [5 mobile UI design skills, tested](https://getquare.com/guides/claude-code/mobile-ui-design-skills/).

## Limits

- It checks the part of the screen you can see. Scroll and check again for the rest.
- No findings doesn't mean good design, and it isn't an accessibility certificate. It can't judge VoiceOver, motion, tap targets or taste.
- It reads text with Apple's Vision framework. It can miss a word or read one wrong. Text over photos, gradients or glass isn't measured.
- Live data and animations can look like changes. It warns you when the screen moves by itself.
- iOS Simulator only.

## Related

- [simreceipt](https://github.com/miguelangelxramirez/simreceipt): before/after image of a UI change, for your pull request.
- [QUARE](https://getquare.com/): made by us, paid. Circle what looks wrong on your iPhone and send it to your agent.

MIT licensed.
