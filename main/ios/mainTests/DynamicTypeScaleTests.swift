import SwiftUI
import XCTest
@testable import main

/// The type scale used to be built from `Font.system(size:)`, which pins text
/// at a fixed point size and ignores the user's Text Size setting entirely.
/// Every token is now a `PDSFont` — a literal size plus the text style it
/// scales along.
///
/// Two properties matter, and they pull against each other:
///
/// 1. **Safety.** At the default text size a token must resolve to *exactly*
///    its literal size, so converting a screen is invisible to everyone who
///    hasn't changed Text Size.
/// 2. **Responsiveness.** Away from the default the size must actually move,
///    in the right direction.
///
/// A regression to `Font.system(size:)` would keep (1) and silently break (2),
/// which is precisely the bug that existed before, so (2) is asserted per
/// token rather than on a single sample.
final class DynamicTypeScaleTests: XCTestCase {

    /// Every token in the scale, with the name used in failure messages.
    private let tokens: [(name: String, token: PDSFont)] = [
        ("displayXL", PDS.TypeScale.displayXL),
        ("display", PDS.TypeScale.display),
        ("screenTitle", PDS.TypeScale.screenTitle),
        ("sectionTitle", PDS.TypeScale.sectionTitle),
        ("bodyStrong", PDS.TypeScale.bodyStrong),
        ("body", PDS.TypeScale.body),
        ("callout", PDS.TypeScale.callout),
        ("label", PDS.TypeScale.label),
        ("mono", PDS.TypeScale.mono),
        ("monoSmall", PDS.TypeScale.monoSmall),
        ("AppTypography.heroTitle", AppTypography.heroTitle),
        ("AppTypography.screenTitle", AppTypography.screenTitle),
        ("onboardingTitle(editing)", AppTypography.onboardingTitle(compact: false, isEditing: true)),
        ("onboardingTitle(compact)", AppTypography.onboardingTitle(compact: true, isEditing: false)),
        ("onboardingTitle(regular)", AppTypography.onboardingTitle(compact: false, isEditing: false))
    ]

    /// THE safety property: at the default text size the scale is a no-op.
    func testTokensResolveToTheirLiteralSizeAtDefaultTextSize() {
        for (name, token) in tokens {
            let resolved = PDSFont.scaledSize(
                token.size,
                textStyle: token.textStyle,
                dynamicTypeSize: .large
            )
            XCTAssertEqual(
                resolved,
                token.size,
                accuracy: 0.001,
                "\(name) must render at exactly \(token.size)pt at the default text size"
            )
        }
    }

    /// The bug this scale used to have: sizes that never moved.
    func testTokensGrowAtAccessibilitySizes() {
        for (name, token) in tokens {
            let base = PDSFont.scaledSize(token.size, textStyle: token.textStyle, dynamicTypeSize: .large)
            let large = PDSFont.scaledSize(token.size, textStyle: token.textStyle, dynamicTypeSize: .accessibility5)
            XCTAssertGreaterThan(
                large,
                base,
                "\(name) does not grow at accessibility sizes — it is probably pinned to a fixed size again"
            )
        }
    }

    func testTokensShrinkBelowTheDefaultTextSize() {
        for (name, token) in tokens {
            let base = PDSFont.scaledSize(token.size, textStyle: token.textStyle, dynamicTypeSize: .large)
            let small = PDSFont.scaledSize(token.size, textStyle: token.textStyle, dynamicTypeSize: .xSmall)
            XCTAssertLessThan(small, base, "\(name) does not shrink below the default text size")
        }
    }

    /// Scaling has to be monotonic across the whole ramp, not just at the ends.
    func testScalingIsMonotonicAcrossTheRamp() {
        let ramp: [DynamicTypeSize] = [
            .xSmall, .small, .medium, .large, .xLarge, .xxLarge, .xxxLarge,
            .accessibility1, .accessibility2, .accessibility3, .accessibility4, .accessibility5
        ]

        for (name, token) in tokens {
            let sizes = ramp.map {
                PDSFont.scaledSize(token.size, textStyle: token.textStyle, dynamicTypeSize: $0)
            }
            for (index, pair) in zip(sizes, sizes.dropFirst()).enumerated() {
                XCTAssertLessThanOrEqual(
                    pair.0,
                    pair.1,
                    "\(name) shrinks going from \(ramp[index]) to \(ramp[index + 1])"
                )
            }
        }
    }

    /// The resolved `Font` — not just the computed number — has to differ, since
    /// that is what actually reaches SwiftUI.
    func testResolvedFontDiffersBetweenDynamicTypeSizes() {
        for (name, token) in tokens {
            XCTAssertNotEqual(
                token.resolved(for: .large),
                token.resolved(for: .accessibility5),
                "\(name) resolves to the same Font at default and accessibility sizes"
            )
        }
    }

    /// Weight and design must survive scaling — only the size may change.
    func testWeightAndDesignAreCarriedThroughScaling() {
        let token = PDS.TypeScale.monoSmall
        XCTAssertEqual(token.design, .monospaced)
        XCTAssertEqual(token.weight, .medium)

        let bolder = token.weight(.bold)
        XCTAssertEqual(bolder.weight, .bold)
        XCTAssertEqual(bolder.size, token.size, "changing weight must not change size")
        XCTAssertEqual(bolder.design, token.design, "changing weight must not change design")
        XCTAssertEqual(bolder.textStyle, token.textStyle, "changing weight must not change the anchor")
    }

    /// Anchors are picked as the stock style nearest the token's design size.
    /// A token more than one full step away from its anchor is very likely a
    /// mis-mapping, and would scale at a visibly wrong rate.
    func testAnchorsAreCloseToTheirTokenSize() {
        let stockSize: [Font.TextStyle: CGFloat] = [
            .largeTitle: 34, .title: 28, .title2: 22, .title3: 20,
            .headline: 17, .body: 17, .callout: 16,
            .subheadline: 15, .footnote: 13, .caption: 12, .caption2: 11
        ]

        for (name, token) in tokens {
            guard let anchor = stockSize[token.textStyle] else {
                XCTFail("\(name) uses an anchor with no known stock size")
                continue
            }
            // 40 -> .largeTitle (34) is the widest deviation in the scale and
            // is deliberate: there is no larger stock style to anchor to.
            XCTAssertLessThanOrEqual(
                abs(token.size - anchor) / anchor,
                0.20,
                "\(name) (\(token.size)pt) is anchored to a style whose stock size is \(anchor)pt — check the mapping"
            )
        }
    }

    /// `DynamicTypeSize` must map onto the matching UIKit category, or the
    /// resolved size would silently correspond to a different setting.
    func testDynamicTypeSizeMapsToMatchingContentSizeCategory() {
        XCTAssertEqual(PDSFont.contentSizeCategory(for: .large), .large)
        XCTAssertEqual(PDSFont.contentSizeCategory(for: .medium), .medium)
        XCTAssertEqual(PDSFont.contentSizeCategory(for: .xxxLarge), .extraExtraExtraLarge)
        XCTAssertEqual(PDSFont.contentSizeCategory(for: .accessibility1), .accessibilityMedium)
        XCTAssertEqual(PDSFont.contentSizeCategory(for: .accessibility5), .accessibilityExtraExtraExtraLarge)
    }
}
