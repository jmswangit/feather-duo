//
//  FeatherApp.swift
//  Feather Duo
//
//  Created by samara on 10.04.2025.
//  Recreated & adapted for iPhone Duo (iOS 27.2 SDK).
//

import SwiftUI
import Nuke
import IDeviceSwift
import OSLog

@main
struct FeatherApp: App {
	@UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
	
	let heartbeat = HeartbeatManager.shared
	
	@StateObject var downloadManager = DownloadManager.shared
	@StateObject var duoEnvironment = DuoEnvironmentState.shared
	let storage = Storage.shared
	
	@AppStorage("Feather.userInterfaceStyle") private var _userInterfaceStyle: Int = UIUserInterfaceStyle.unspecified.rawValue
	@AppStorage("Feather.userTintColor") private var _userTintColorHex: String = "#6372FF"
	
	var body: some Scene {
		WindowGroup {
			VariedTabbarView()
				.environment(\.managedObjectContext, storage.context)
				.environmentObject(duoEnvironment)
				.observeDuoEnvironment()
				.duoDropTarget()
				.overlay(alignment: .top) {
					DownloadHeaderView(downloadManager: downloadManager)
						.duoReadableWidth(520)
						.padding(.top, 4)
				}
				.animation(.smooth, value: downloadManager.manualDownloads.description)
				// Sign and Install from the Sources tab opens the install sheet here, over any tab.
				.sheet(item: $downloadManager.pendingInstall) { app in
					InstallPreviewView(app: app.base)
						.presentationDetents([.height(200)])
						.presentationDragIndicator(.visible)
						.environment(\.managedObjectContext, storage.context)
				}
				.tint(Color(hex: _userTintColorHex))
				.preferredColorScheme(DuoSceneWindowHelper.preferredColorScheme(from: _userInterfaceStyle))
				.onOpenURL(perform: { url in
					DuoIncomingURLRouter.shared.handle(url)
				})
				.onReceive(NotificationCenter.default.publisher(for: .heartbeatInvalidHost)) { _ in
					DispatchQueue.main.async {
						UIAlertController.showAlertWithOk(
							title: "InvalidHostID",
							message: .localized("Your pairing file is invalid and is incompatible with your device, please import a valid pairing file.")
						)
					}
				}
				.onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
					DuoIncomingURLRouter.shared.scanInboxIfNeeded()
				}
				.onAppear {
					DuoSceneWindowHelper.applyAppearance(styleRaw: _userInterfaceStyle, tintHex: _userTintColorHex)
				}
				.onChange(of: _userInterfaceStyle) { newStyle in
					DuoSceneWindowHelper.applyAppearance(styleRaw: newStyle, tintHex: _userTintColorHex)
				}
				.onChange(of: _userTintColorHex) { newHex in
					DuoSceneWindowHelper.applyAppearance(styleRaw: _userInterfaceStyle, tintHex: newHex)
				}
		}
	}
	
	private func _handleURL(_ url: URL) {
		DuoIncomingURLRouter.shared.handle(url)
	}
}

// MARK: - Scene & App URL Router (Handles Cold Launch + Warm Share/Open-In)

@MainActor
final class DuoIncomingURLRouter {
	static let shared = DuoIncomingURLRouter()
	private var recentURLs: [String: Date] = [:]
	
	private init() {}
	
	func scanInboxIfNeeded() {
		let fm = FileManager.default
		guard let docs = fm.urls(for: .documentDirectory, in: .userDomainMask).first else { return }
		let inbox = docs.appendingPathComponent("Inbox", isDirectory: true)
		guard let items = try? fm.contentsOfDirectory(at: inbox, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]),
			  !items.isEmpty else {
			return
		}
		for item in items {
			handle(item)
		}
	}
	
	func handle(_ url: URL) {
		let key = url.absoluteString
		let now = Date()
		recentURLs = recentURLs.filter { now.timeIntervalSince($0.value) < 3.0 }
		if recentURLs[key] != nil {
			return
		}
		recentURLs[key] = now
		
		if url.scheme == "featherduo" || url.scheme == "feather" {
			/// featherduo://import-certificate?p12=<base64>&mobileprovision=<base64>&password=<base64>
			if url.host == "import-certificate" {
				guard
					let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
					let queryItems = components.queryItems
				else {
					return
				}
				
				func queryValue(_ name: String) -> String? {
					queryItems.first(where: { $0.name == name })?.value?.removingPercentEncoding
				}
				
				guard
					let p12Base64 = queryValue("p12"),
					let provisionBase64 = queryValue("mobileprovision"),
					let passwordBase64 = queryValue("password"),
					let passwordData = Data(base64Encoded: passwordBase64),
					let password = String(data: passwordData, encoding: .utf8)
				else {
					return
				}
				
				let generator = UINotificationFeedbackGenerator()
				generator.prepare()
				
				guard
					let p12URL = FileManager.default.decodeAndWrite(base64: p12Base64, pathComponent: ".p12"),
					let provisionURL = FileManager.default.decodeAndWrite(base64: provisionBase64, pathComponent: ".mobileprovision"),
					FR.checkPasswordForCertificate(for: p12URL, with: password, using: provisionURL)
				else {
					generator.notificationOccurred(.error)
					return
				}
				
				FR.handleCertificateFiles(
					p12URL: p12URL,
					provisionURL: provisionURL,
					p12Password: password
				) { error in
					if let error = error {
						UIAlertController.showAlertWithOk(title: .localized("Error"), message: error.localizedDescription)
					} else {
						generator.notificationOccurred(.success)
					}
				}
				
				return
			}
			/// featherduo://export-certificate?callback_template=<template>
			if url.host == "export-certificate" {
				guard
					let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
				else {
					return
				}
				
				let queryItems = components.queryItems?.reduce(into: [String: String]()) { $0[$1.name.lowercased()] = $1.value } ?? [:]
				guard let callbackTemplate = queryItems["callback_template"]?.removingPercentEncoding else { return }
				
				FR.exportCertificateAndOpenUrl(using: callbackTemplate)
			}
			/// featherduo://source/<url>
			if let fullPath = url.validatedScheme(after: "/source/") {
				FR.handleSource(fullPath) { }
			}
			/// featherduo://install/<url.ipa>
			if
				let fullPath = url.validatedScheme(after: "/install/"),
				let downloadURL = URL(string: fullPath)
			{
				UIAlertController.showAlertWithCancel(
					title: .localized("Install"),
					message: .localized("Do you want to download and install this file?") + "\n\n\(downloadURL)",
					actions: [
						UIAlertAction(title: .localized("Install"), style: .default) { _ in
							_ = DownloadManager.shared.startDownload(from: downloadURL)
						}
					]
				)
			}
		} else if url.isFileURL {
			_handleIncomingFileURL(url)
		}
	}
	
	private func _handleIncomingFileURL(_ url: URL) {
		let ext = url.pathExtension.lowercased()
		let fileName = url.lastPathComponent
		DuoSigningLogger.record("Share/Open URL received: \(fileName)", level: .info)
		
		let fm = FileManager.default
		let copyDir = fm.temporaryDirectory.appendingPathComponent("FeatherOpen_\(UUID().uuidString)", isDirectory: true)
		let scoped = url.startAccessingSecurityScopedResource()
		defer {
			if scoped { url.stopAccessingSecurityScopedResource() }
		}
		
		do {
			try fm.createDirectory(at: copyDir, withIntermediateDirectories: true)
			let copyURL = copyDir.appendingPathComponent(fileName)
			try fm.copyItem(at: url, to: copyURL)
			
			// Clean up Documents/Inbox copy if iOS placed it there
			if url.path.contains("/Documents/Inbox/") {
				try? fm.removeItem(at: url)
			}
			
			let resolvedExt: String
			let finalURL: URL
			if ext.isEmpty,
			   let fh = try? FileHandle(forReadingFrom: copyURL),
			   let magic = try? fh.read(upToCount: 4),
			   magic == Data([0x50, 0x4B, 0x03, 0x04]) {
				resolvedExt = "ipa"
				let renamed = copyDir.appendingPathComponent(fileName + ".ipa")
				try? fm.moveItem(at: copyURL, to: renamed)
				finalURL = fm.fileExists(atPath: renamed.path) ? renamed : copyURL
			} else {
				resolvedExt = ext
				finalURL = copyURL
			}
			
			switch resolvedExt {
			case "ipa", "tipa":
				let id = "FeatherManualDownload_Share_\(UUID().uuidString)"
				let dl = DownloadManager.shared.startArchive(from: finalURL, id: id)
				try? DownloadManager.shared.handlePachageFile(url: finalURL, dl: dl) {
					try? FileManager.default.removeItem(at: copyDir)
				}
				DuoDropState.shared.showToast("Importing \(finalURL.lastPathComponent)")
			case "dylib", "deb":
				let savedVaultURL = DuoTweakVault.shared.saveToVault(from: finalURL)
				NotificationCenter.default.post(name: .duoTweakDropped, object: savedVaultURL ?? finalURL)
				DuoDropState.shared.showToast("Saved tweak: \(finalURL.lastPathComponent)")
				try? fm.removeItem(at: copyDir)
			default:
				DuoDropState.shared.showToast("Unsupported file: .\(resolvedExt.isEmpty ? "unknown" : resolvedExt)")
				try? fm.removeItem(at: copyDir)
			}
		} catch {
			try? fm.removeItem(at: copyDir)
			DuoSigningLogger.record("Share/Open copy failed: \(error.localizedDescription)", level: .error)
			DuoDropState.shared.showToast("Import failed: \(error.localizedDescription)")
		}
	}
}

final class DuoSceneDelegate: NSObject, UIWindowSceneDelegate {
	func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
		let urls = connectionOptions.urlContexts.map(\.url)
		guard !urls.isEmpty else { return }
		DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
			for url in urls {
				DuoIncomingURLRouter.shared.handle(url)
			}
		}
	}
	
	func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
		let urls = URLContexts.map(\.url)
		guard !urls.isEmpty else { return }
		DispatchQueue.main.async {
			for url in urls {
				DuoIncomingURLRouter.shared.handle(url)
			}
		}
	}
}

class AppDelegate: NSObject, UIApplicationDelegate {
	func application(
		_ app: UIApplication,
		open url: URL,
		options: [UIApplication.OpenURLOptionsKey: Any] = [:]
	) -> Bool {
		Task { @MainActor in
			DuoIncomingURLRouter.shared.handle(url)
		}
		return true
	}
	
	func application(
		_ application: UIApplication,
		configurationForConnecting connectingSceneSession: UISceneSession,
		options: UIScene.ConnectionOptions
	) -> UISceneConfiguration {
		let config = UISceneConfiguration(name: nil, sessionRole: connectingSceneSession.role)
		config.delegateClass = DuoSceneDelegate.self
		return config
	}
	
	func application(
		_ application: UIApplication,
		didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
	) -> Bool {
		_createPipeline()
		_createDocumentsDirectories()
		ResetView.clearWorkCache()
		_addDefaultCertificates()
		return true
	}
	
	private func _createPipeline() {
		DataLoader.sharedUrlCache.diskCapacity = 0
		
		let pipeline = ImagePipeline {
			let dataLoader: DataLoader = {
				let config = URLSessionConfiguration.default
				config.urlCache = nil
				return DataLoader(configuration: config)
			}()
			let dataCache = try? DataCache(name: "com.personal.FeatherDuo.datacache")
			let imageCache = Nuke.ImageCache()
			dataCache?.sizeLimit = 500 * 1024 * 1024
			imageCache.costLimit = 100 * 1024 * 1024
			$0.dataCache = dataCache
			$0.imageCache = imageCache
			$0.dataLoader = dataLoader
			$0.dataCachePolicy = .automatic
			$0.isStoringPreviewsInMemoryCache = false
		}
		
		ImagePipeline.shared = pipeline
	}
	
	private func _createDocumentsDirectories() {
		let fileManager = FileManager.default

		let directories: [URL] = [
			fileManager.archives,
			fileManager.certificates,
			fileManager.signed,
			fileManager.unsigned
		]
		
		for url in directories {
			try? fileManager.createDirectoryIfNeeded(at: url)
		}
	}
	
	private func _addDefaultCertificates() {
		guard
			UserDefaults.standard.bool(forKey: "feather.didImportDefaultCertificates") == false,
			let signingAssetsURL = Bundle.main.url(forResource: "signing-assets", withExtension: nil)
		else {
			return
		}
		
		do {
			let folderContents = try FileManager.default.contentsOfDirectory(
				at: signingAssetsURL,
				includingPropertiesForKeys: nil,
				options: .skipsHiddenFiles
			)
			
			for folderURL in folderContents {
				guard folderURL.hasDirectoryPath else { continue }
				
				let certName = folderURL.lastPathComponent
				
				let p12Url = folderURL.appendingPathComponent("cert.p12")
				let provisionUrl = folderURL.appendingPathComponent("cert.mobileprovision")
				let passwordUrl = folderURL.appendingPathComponent("cert.txt")
				
				guard
					FileManager.default.fileExists(atPath: p12Url.path),
					FileManager.default.fileExists(atPath: provisionUrl.path),
					FileManager.default.fileExists(atPath: passwordUrl.path)
				else {
					Logger.misc.warning("Skipping \(certName): missing required files")
					continue
				}
				
				let password = try String(contentsOf: passwordUrl, encoding: .utf8)
				
				FR.handleCertificateFiles(
					p12URL: p12Url,
					provisionURL: provisionUrl,
					p12Password: password,
					certificateName: certName,
					isDefault: true
				) { _ in
					
				}
			}
			UserDefaults.standard.set(true, forKey: "feather.didImportDefaultCertificates")
		} catch {
			Logger.misc.error("Failed to list signing-assets: \(error)")
		}
	}
}
