# Liquid Glass: what we have seen go wrong

For apps built with Xcode 26 or later, on iOS 26 or later. These come from screens we built and captured on iOS 27.2.

- **Start with the system bars.** `TabView`, toolbars and sheets get glass by themselves. A custom background on them covers it.
- **Glass is for controls that float over content**, not for the content. Don't put rows, cards or long text on glass.
- **Don't put glass on glass.** Group nearby glass views in a `GlassEffectContainer`. Its `spacing` decides when shapes merge: a value larger than the gap joins them.
- **Never lower the opacity** of a glass view or of its parent. The glass look goes away. To hide it, remove it or animate the effect.
- **No solid background behind the effect in the same view.** It hides the glass and only the rim is left.
- **`.clear` lets more background through.** Use it over photos and video, with text that is still readable. With Reduce Transparency on, regular glass turned almost white and clear glass turned dark gray in our captures, so black text on clear glass disappeared.
- **Tint only the main action.** With a strong color, the glass looks solid.
- Put `.glassEffect()` after padding and frame.
- Support older versions with `if #available(iOS 26, *)` and a normal material as the fallback.
- Check the sheet's Dark, Increase Contrast and Reduce Transparency columns. Test over light, dark and busy content: glass takes its color from what is behind it.

React Native and Expo: `GlassView` from `expo-glass-effect`, `NativeTabs` for the bar. Outside iOS 26 it is a plain view, so give it a background only when glass isn't available.
Flutter: the framework's own widgets have no Liquid Glass (Flutter 3.50.1). Packages either embed the native control or draw it with a shader, and the shader may not follow Reduce Transparency.
