import Testing
@testable import RAMCore

private func maxComponent(_ c: RGB) -> Double {
    max(c.red, max(c.green, c.blue))
}

@Suite("PressureLevel")
struct PressureLevelTests {
    @Test func dispatchFlagsMapToNormalWarningCritical() {
        #expect(PressureLevel(sysctlValue: 1) == .normal)
        #expect(PressureLevel(sysctlValue: 2) == .warning)
        #expect(PressureLevel(sysctlValue: 4) == .critical)
        // Zero and negative values are unknown, and unknown is treated as normal.
        #expect(PressureLevel(sysctlValue: 0) == .normal)
        #expect(PressureLevel(sysctlValue: -1) == .normal)
    }

    @Test func combinedBitsUseTheMostSevereLevel() {
        #expect(PressureLevel(sysctlValue: 3) == .warning)   // normal | warning
        #expect(PressureLevel(sysctlValue: 5) == .critical)  // normal | critical
        #expect(PressureLevel(sysctlValue: 6) == .critical)  // warning | critical
        #expect(PressureLevel(sysctlValue: 7) == .critical)
        // An unrecognised high bit with no known flag degrades to normal rather than alarming.
        #expect(PressureLevel(sysctlValue: 8) == .normal)
    }

    @Test func colorRolesMatchPressureLevels() {
        #expect(PressureLevel.normal.colorRole == .calm)
        #expect(PressureLevel.warning.colorRole == .caution)
        #expect(PressureLevel.critical.colorRole == .alert)
    }

    @Test func paletteIsSoftNotNeon() {
        // The RGB helper: pure red is fully saturated, grey is not saturated at all.
        #expect(RGB(1, 0, 0).saturation == 1)
        #expect(RGB(0.5, 0.5, 0.5).saturation == 0)

        for role in ColorRole.allCases {
            for color in [role.light, role.dark] {
                for component in [color.red, color.green, color.blue] {
                    #expect(component >= 0 && component <= 1)
                }
                #expect(color.saturation < 0.75)
            }
        }
    }

    @Test func darkVariantsAreAtLeastAsBrightAsLight() {
        for role in ColorRole.allCases {
            #expect(maxComponent(role.dark) >= maxComponent(role.light))
        }
    }
}
