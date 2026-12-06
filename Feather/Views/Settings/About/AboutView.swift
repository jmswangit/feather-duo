//
//  AboutView.swift
//  Feather Duo
//

import SwiftUI
import NimbleViews
import NimbleJSON

// MARK: - Extension: Model
extension AboutView {
	struct CreditsModel: Codable, Hashable {
		let name: String?
		let desc: String?
		let github: String
	}
}

// MARK: - View
struct AboutView: View {
	@ObservedObject private var duo = DuoEnvironmentState.shared
	
	@State private var _credits: [CreditsModel] = [
		.init(name: "C (claration)", desc: "Original Feather Creator", github: "claration"),
		.init(name: "Asami", desc: "Feather Core Developer", github: "Nyasami"),
		.init(name: "Lakhan Lothiyi", desc: "AltStore Repositories", github: "llsc12"),
	]
	
	// MARK: Body
	var body: some View {
		NBList(.localized("About")) {
			Section {
				VStack(spacing: 10) {
					FRAppIconView(size: 84)
					
					Text("Feather Duo")
						.font(.largeTitle.bold())
						.foregroundStyle(Color.accentColor.gradient)
					
					HStack(spacing: 6) {
						Text("Version \(Bundle.main.version)")
						Text("•")
						Text("iOS 27.2 SDK")
					}
					.font(.footnote)
					.foregroundStyle(.secondary)
					
					DuoPosturePill()
						.padding(.top, 2)
				}
				.padding(.vertical, 8)
			}
			.frame(maxWidth: .infinity)
			.listRowBackground(Color.clear)
			
			NBSection("Feather Duo Edition") {
				LabeledContent("Edition", value: "Personal iPhone Duo Build")
				LabeledContent("Bundle ID", value: Bundle.main.bundleIdentifier ?? "thewonderofyou.Feather")
				LabeledContent("Active Canvas", value: duo.canvasDimensionsDescription)
				LabeledContent("Engine Base", value: "Feather 2.9.0 + Zsign")
			} footer: {
				Text("Engineered natively for Apple's iPhone Duo with edge-to-edge outer (5.4\") and inner (7.6\") display continuity, hinge-aware split studios, vertical toolbar ergonomics, and Liquid Glass surfaces.")
			}
			
			NBSection(.localized("Credits")) {
				_personalCredit(
					name: "Haitham Ismael",
					desc: "Feather Duo Edition • haithamismael.com",
					assetName: "HaithamAvatar",
					url: "https://haithamismael.com"
				)
				
				ForEach(_credits, id: \.github) { credit in
					_credit(name: credit.name, desc: credit.desc, github: credit.github)
				}
				.transition(.slide)
			}
		}
	}
}

// MARK: - Extension: view
extension AboutView {
	@ViewBuilder
	private func _personalCredit(
		name: String,
		desc: String,
		assetName: String,
		url: String
	) -> some View {
		Button {
			UIApplication.open(url)
		} label: {
			HStack(spacing: 14) {
				Image(assetName)
					.resizable()
					.aspectRatio(contentMode: .fill)
					.frame(width: 45, height: 45)
					.clipShape(Circle())
					.overlay(
						Circle()
							.strokeBorder(Color.accentColor.opacity(0.45), lineWidth: 1.5)
					)
				
				NBTitleWithSubtitleView(
					title: name,
					subtitle: desc,
					linelimit: 1
				)
				
				Spacer(minLength: 4)
				
				Image(systemName: "arrow.up.right")
					.foregroundColor(.secondary.opacity(0.65))
			}
		}
	}
	
	@ViewBuilder
	private func _credit(
		name: String?,
		desc: String?,
		github: String
	) -> some View {
		Button {
			UIApplication.open("https://github.com/\(github)")
		} label: {
			HStack {
				FRIconCellView(
					title: name ?? github,
					subtitle: desc ?? "",
					iconUrl: URL(string: "https://github.com/\(github).png")!,
					size: 45,
					isCircle: true
				)
				
				Image(systemName: "arrow.up.right")
					.foregroundColor(.secondary.opacity(0.65))
			}
		}
	}
}
