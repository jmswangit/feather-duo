//
//  DuoSupport.swift
//  Feather
//
//  Created by Feather contributors.
//

import SwiftUI

// MARK: - iPhone Duo
//
// Feather is built for a continuum of widths, not a single device. The helpers
// below describe the space the app actually has (iPhone Duo inner display,
// Split View, iPad) and keep interactive content clear of the hinge.
extension View {
	/// Keeps interactive content out of the curved centre of a partially folded
	/// iPhone Duo. No-op on every other device and on earlier iOS versions.
	@ViewBuilder
	func duoSafeFromFold() -> some View {
		if #available(iOS 27.1, *) {
			modifier(DuoFoldAvoidanceModifier())
		} else {
			self
		}
	}

	/// Fills the width of the containing scroll view rather than the screen.
	/// `UIScreen.main` is ambiguous on a device with two displays.
	@ViewBuilder
	func duoContainerWidth(inset: CGFloat = 0) -> some View {
		if #available(iOS 17.0, *) {
			containerRelativeFrame(.horizontal) { length, _ in
				max(0, length - inset)
			}
		} else {
			frame(maxWidth: .infinity)
		}
	}
}

// MARK: - Fold avoidance modifier
@available(iOS 18.0, *)
private struct DuoFoldAvoidanceModifier: ViewModifier {
	@State private var _foldInset: CGFloat = 0

	@ViewBuilder
	func body(content: Content) -> some View {
		if #available(iOS 27.1, *) {
			content
				.onGeometryChange(for: CGFloat.self) { proxy in
					proxy.reservedRegions(kind: .division)
						.first(where: { $0.isActive })?
						.frame.width ?? 0
				} action: { width in
					_foldInset = width
				}
				.padding(.horizontal, _foldInset)
				.animation(.smooth, value: _foldInset)
		} else {
			content
		}
	}
}
