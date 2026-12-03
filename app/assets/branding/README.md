# Launcher branding

The mobile home-screen name is configured as the Persian name for SmartSocket.

- Android: `smart_socket_app_name` in `android/app/src/main/res/values/launcher_strings.xml`.
- iOS: `CFBundleDisplayName` in `ios/Runner/Info.plist`.
- Source artwork: `app_icon.svg` and 1024-pixel `app_icon.png`.
- Android adaptive foreground source: `app_icon_foreground.png`.
- Native Android density resources and iOS AppIcon asset catalog are already populated.

The rounded Material lightbulb silhouette matches `Icons.lightbulb_rounded` used in the Flutter interface. Gold is #FFD66E and the background is #0D171E.

The bulb paths come from [Google Material Design Icons](https://github.com/google/material-design-icons), licensed under Apache 2.0; see `LICENSE-Material-Icons.txt`.
The preparation script preserves these native icons when generating the Flutter scaffold.
No Flutter icon generator or additional dependency is required.

