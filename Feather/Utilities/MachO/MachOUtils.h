//
//  MachOUtils.h
//  Feather
//
//  Created by samara on 12.06.2025.
//

@import Darwin;
@import Foundation;
@import MachO;

NSString *LCPatchMachOFixupARM64eSlice(const char *path);
NSString *LCPatchMachOForSDK26(const char *path);
/// Rewrites the SDK field of the main executable's build/min-version load command.
/// `sdkVersion` is packed as xxxx.yy.zz, e.g. 0x1B0100 for iOS 27.1.
NSString *LCPatchMachOForSDK(const char *path, uint32_t sdkVersion);
NSData *LCGetMachOEntitlements(const char *path);
