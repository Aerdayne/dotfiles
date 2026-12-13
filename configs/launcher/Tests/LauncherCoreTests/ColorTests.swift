import Testing
@testable import LauncherCore

@Test(arguments: [
    ((1.0, 0.0, 0.0), "#ff0000"),
    ((0.5, 0.5, 0.5), "#808080"),
    ((0.4, 0.36, 0.329), "#665c54"),
    ((1.2, -0.1, 0.0), "#ff0000"),
])
func hexColorRoundsAndClampsEachChannel(channels: (Double, Double, Double), hex: String) {
    #expect(hexColor(red: channels.0, green: channels.1, blue: channels.2) == hex)
}
