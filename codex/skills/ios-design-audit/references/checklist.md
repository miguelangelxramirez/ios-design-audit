# Checklist for an iPhone screen

Work from the top. The first two groups are bugs; the rest is design.

## Can people read it and use it?
- Text uses text styles (`.body`, `.headline`), so it grows with the text size setting. Custom fonts use `relativeTo:`.
- At the largest size, rows that don't fit side by side become a column. `ViewThatFits` or `dynamicTypeSize.isAccessibilitySize` does it.
- The screen scrolls when it no longer fits. Nothing important sits under a fixed bar or the keyboard.
- Text wraps. No `fixedSize()` on long text, no fixed heights around text. Truncate only what the person can open in full.
- Colors come from the system or the asset catalog with a dark version: `.primary`, `.secondary`, `Color(.systemBackground)`, `Color(.secondarySystemGroupedBackground)`.
- Contrast is at least 4.5:1, or 3:1 for large text. Pale gray on white fails most often.
- Color is never the only sign of a state.
- Every control has at least 44 by 44 points to tap. Icon-only buttons have an accessibility label.

## Is it an iPhone app?
- Navigation, tabs, sheets, menus, lists and forms are the system ones unless there's a reason. A hand-made bar loses the glass, the large text viewer and the gestures.
- Settings and long forms are a `Form` or `List`, not a pile of cards.
- Destructive actions have the destructive role and can be undone or ask first.
- Loading, empty and error states exist and say what to do next.

## Does the eye know where to go?
- One thing dominates: usually the number, the title or the content the person came for.
- One prominent button for each screen. The others are quieter.
- Few text sizes, with clear jumps between them. Weight and color separate levels before boxes do.
- Things that belong together are closer to each other than to the rest. Spacing comes from a short scale (4, 8, 12, 16, 24, 32).
- Text lines up on the same left edge.
- Numbers that change or line up in columns use `.monospacedDigit()`.

## Signs of a generated screen
Remove them unless the brand asks for them:
- Purple to blue gradients behind everything.
- Sparkles or a magic wand on a normal button.
- A card inside a card, each with its own shadow.
- Every row with an icon in a colored rounded square.
- Three equal statistics at the top that nobody asked for.
- Emoji as icons.
- Centered text everywhere, and copy that could belong to any app ("Welcome back! Ready to crush your goals?").

A better screen usually has fewer elements. Before you add something, try to remove something.
