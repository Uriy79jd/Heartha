# Hearth

A smart home display for iPhone and iPad, for landscape, in SwiftUI for iOS 26 and later.

- Swipe sideways between Weather, Today, Clock, Controls and Photos
- Pull down from the top right for the control panel
- Swipe in from the left edge to go back; swipe and hold there for the App Library
- Hold a tile for its details; hold the clock to customize

Devices come from Apple Home (HomeKit) and from Home Assistant, which is how Xiaomi Home connects.
Weather comes from Open-Meteo.

Every push to `main` builds an unsigned IPA. The result, the errors and simulator pictures land on the `build-output` branch.
To open it in Xcode: `brew install xcodegen && xcodegen`, then open `Hearth.xcodeproj`.
