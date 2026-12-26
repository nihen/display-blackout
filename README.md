# Display Blackout

Black out one display from the macOS menu bar without turning it off or disconnecting it. The app covers the selected screen with a black AppKit panel. It works across display brands and leaves brightness and display arrangement unchanged.

<img src="docs/menu.png" alt="Display Blackout menu bar icon and open display picker with the LG display highlighted on the right" width="390">

## Build and run

Requires macOS 13 or later and Xcode or Command Line Tools with Swift 6 support. To install the command line tools, run `xcode-select --install`.

From the project directory, run:

```sh
make build
make run
```

You can also open `build/DisplayBlackout.app` in Finder. The build is ad hoc signed for local use and is not notarized for distribution. Quit the app before rebuilding.

## Choose and restore a display

1. Click the display icon in the menu bar. The app has no Dock icon.
2. The diagram mirrors your macOS display arrangement. Hover over a display to highlight it, then click to black it out.
3. **Left-click or right-click the black screen to restore it.** Esc also works while the panel has keyboard focus.

You can also select the same display again in the diagram. Selecting a different display restores the previous one first.

The app removes the overlay when it quits or when macOS reports a display configuration change. If the app stops responding, run `pkill -x DisplayBlackout` in Terminal to stop all processes with that name.

## Languages

The app follows your macOS language preferences at launch. The interface is available in English, Chinese (Simplified and Traditional), Hindi, Spanish, Arabic, French, Bengali, Portuguese, Indonesian, Urdu, Russian, German, and Japanese. If none of your preferred languages are supported, the app uses English. The app name stays the same in all languages.

To add a language, copy `Resources/en.lproj/Localizable.strings` into a new `Resources/<language>.lproj` directory. Translate the values, keeping all keys and the `%@` (display name) and `%d` (display number) placeholders intact. Rebuild and relaunch the app.

## Limitations

- Only one display can be covered at a time. Mirrored displays cannot be controlled independently.
- The overlay does not turn off the backlight or lock the screen. The pointer and system interfaces may remain visible. Do not rely on it to protect sensitive information.
- Clicking the overlay dismisses it. Esc is not a global shortcut. If another app has focus, it receives your keystrokes.

## Testing

Run `make test` from a logged-in macOS desktop session. It checks all supported languages and the English fallback, verifies the app signature and uses transparent panels that ignore mouse events to test the diagram, highlighting, display selection, switching, and restoration. Synthetic left-click, right-click, and Esc events exercise the input handlers directly. The tests also call the configuration-change and termination handlers directly. They do not verify system focus or event delivery.

For a manual check, run `make run`, select an external display, and check that the other screens remain visible. Test clicking and Esc separately. Then black out a display again and change the display arrangement to check that the overlay disappears.
