//
//  MachOUtils.m
//  Feather
//
//  Created by samara on 12.06.2025.
//

#import "MachOUtils.h"

#define SDK_VERSION_26_0_0 0x1A0000

/// https://github.com/LiveContainer/LiveContainer/commit/3a029b6bb36c11cc05784a8840d41c7e46af1540
/// this is licensed under Apache-2.0, bundled when compiled.
NSString *LCPatchMachOFixupARM64eSlice(const char *path) {
	int fd = open(path, O_RDWR, 0600);
	if(fd < 0) {
		return [NSString stringWithFormat:@"Failed to open %s: %s", path, strerror(errno)];
	}
	struct stat s = {0};
	fstat(fd, &s);
	void *map = mmap(NULL, s.st_size, PROT_READ | PROT_WRITE, MAP_SHARED, fd, 0);
	if(map == MAP_FAILED) {
		close(fd);
		return [NSString stringWithFormat:@"Failed to map %s: %s", path, strerror(errno)];
	}
	
	uint32_t magic = *(uint32_t *)map;
	if(magic == FAT_CIGAM) {
		// Find arm64e slice without CPU_SUBTYPE_LIB64
		struct fat_header *header = (struct fat_header *)map;
		struct fat_arch *arch = (struct fat_arch *)(map + sizeof(struct fat_header));
		for(int i = 0; i < OSSwapInt32(header->nfat_arch); i++) {
			if(OSSwapInt32(arch->cputype) == CPU_TYPE_ARM64 && OSSwapInt32(arch->cpusubtype) == CPU_SUBTYPE_ARM64E) {
				struct mach_header_64 *header = (struct mach_header_64 *)(map + OSSwapInt32(arch->offset));
				header->cpusubtype |= CPU_SUBTYPE_LIB64;
				arch->cpusubtype = htonl(header->cpusubtype);
				break;
			}
			arch = (struct fat_arch *)((void *)arch + sizeof(struct fat_arch));
		}
	}
	
	msync(map, s.st_size, MS_SYNC);
	munmap(map, s.st_size);
	close(fd);
	return nil;
}

static NSString *PatchMachOAtOffset(void *mapped, size_t fileSize, off_t offset, uint32_t index, uint32_t sdkVersion) {
	uint8_t *base = (uint8_t *)mapped + offset;
	
	if ((size_t)(offset + sizeof(struct mach_header_64)) > fileSize) {
		return [NSString stringWithFormat:@"Slice %u: Invalid offset or truncated header", index];
	}
	
	struct mach_header_64 *header = (struct mach_header_64 *)base;
	if (header->magic != MH_MAGIC_64) {
		return [NSString stringWithFormat:@"Slice %u: Unsupported or non-64-bit Mach-O", index];
	}
	
	uint8_t *cmdsEnd = base + sizeof(struct mach_header_64) + header->sizeofcmds;
	if (cmdsEnd > (uint8_t *)mapped + fileSize) {
		return [NSString stringWithFormat:@"Slice %u: Load commands exceed file size", index];
	}
	
	uint8_t *cursor = base + sizeof(struct mach_header_64);
	for (uint32_t i = 0; i < header->ncmds; i++) {
		if (cursor + sizeof(struct load_command) > cmdsEnd) {
			return [NSString stringWithFormat:@"Slice %u: Truncated load command", index];
		}
		struct load_command *cmd = (struct load_command *)cursor;
		if (cmd->cmdsize < sizeof(struct load_command) || cursor + cmd->cmdsize > cmdsEnd) {
			return [NSString stringWithFormat:@"Slice %u: Malformed load command size", index];
		}
		
		// Modern toolchains: LC_BUILD_VERSION. Older ones: LC_VERSION_MIN_IPHONEOS.
		if (cmd->cmd == LC_BUILD_VERSION && cmd->cmdsize >= sizeof(struct build_version_command)) {
			struct build_version_command *bvc = (struct build_version_command *)cmd;
			// Never lower the SDK: an app built against a newer SDK keeps it.
			if (bvc->sdk >= sdkVersion) {
				return [NSString stringWithFormat:@"Slice %u: SDK 0x%06X already >= target, unchanged", index, bvc->sdk];
			}
			bvc->sdk = sdkVersion;
			return [NSString stringWithFormat:@"Slice %u: Patched LC_BUILD_VERSION sdk to 0x%06X", index, sdkVersion];
		}
		if (cmd->cmd == LC_VERSION_MIN_IPHONEOS && cmd->cmdsize >= sizeof(struct version_min_command)) {
			struct version_min_command *vmc = (struct version_min_command *)cmd;
			if (vmc->sdk >= sdkVersion) {
				return [NSString stringWithFormat:@"Slice %u: SDK 0x%06X already >= target, unchanged", index, vmc->sdk];
			}
			vmc->sdk = sdkVersion;
			return [NSString stringWithFormat:@"Slice %u: Patched LC_VERSION_MIN_IPHONEOS sdk to 0x%06X", index, sdkVersion];
		}
		
		cursor += cmd->cmdsize;
	}
	
	return [NSString stringWithFormat:@"Slice %u: no build/version load command found", index];
}

NSString *LCPatchMachOForSDK(const char *path, uint32_t sdkVersion) {
	int fd = open(path, O_RDWR, 0600);
	if(fd < 0) {
		return [NSString stringWithFormat:@"Failed to open %s: %s", path, strerror(errno)];
	}
	struct stat s = {0};
	fstat(fd, &s);
	if (s.st_size < (off_t)sizeof(uint32_t)) {
		close(fd);
		return [NSString stringWithFormat:@"File too small: %s", path];
	}
	void *map = mmap(NULL, s.st_size, PROT_READ | PROT_WRITE, MAP_SHARED, fd, 0);
	if(map == MAP_FAILED) {
		close(fd);
		return [NSString stringWithFormat:@"Failed to map %s: %s", path, strerror(errno)];
	}
	
	NSMutableString *result = [NSMutableString string];
	uint32_t magic = *(uint32_t *)map;
	
	if (magic == FAT_MAGIC || magic == FAT_CIGAM) {
		struct fat_header *fat = (struct fat_header *)map;
		uint32_t nfat = OSSwapBigToHostInt32(fat->nfat_arch);
		struct fat_arch *archs = (struct fat_arch *)((uint8_t *)map + sizeof(struct fat_header));
		
		for (uint32_t i = 0; i < nfat; i++) {
			if ((uint8_t *)&archs[i + 1] > (uint8_t *)map + s.st_size) break;
			uint32_t offset = OSSwapBigToHostInt32(archs[i].offset);
			NSString *sliceResult = PatchMachOAtOffset(map, s.st_size, offset, i, sdkVersion);
			[result appendFormat:@"%@\n", sliceResult];
		}
	} else if (magic == MH_MAGIC_64) {
		NSString *mainResult = PatchMachOAtOffset(map, s.st_size, 0, 0, sdkVersion);
		[result appendFormat:@"%@\n", mainResult];
	} else {
		munmap(map, s.st_size);
		close(fd);
		return [NSString stringWithFormat:@"Unsupported binary format %s", path];
	}
	
	msync(map, s.st_size, MS_SYNC);
	munmap(map, s.st_size);
	close(fd);
	return result;
}

NSString *LCPatchMachOForSDK26(const char *path) {
	return LCPatchMachOForSDK(path, SDK_VERSION_26_0_0);
}

#define CSMAGIC_EMBEDDED_SIGNATURE 0xfade0cc0
#define CSSLOT_ENTITLEMENTS 5

typedef struct __attribute__((packed)) { uint32_t type; uint32_t offset; } LCBlobIndex;
typedef struct __attribute__((packed)) { uint32_t magic; uint32_t length; uint32_t count; LCBlobIndex index[]; } LCSuperBlob;
typedef struct __attribute__((packed)) { uint32_t magic; uint32_t length; } LCBlob;

NSData *LCGetMachOEntitlements(const char *path) {
	int fd = open(path, O_RDONLY);
	if (fd < 0) return nil;

	struct stat s = {0};
	if (fstat(fd, &s) != 0 || s.st_size < sizeof(uint32_t)) {
		close(fd);
		return nil;
	}

	size_t fileSize = s.st_size;
	uint8_t *map = mmap(NULL, fileSize, PROT_READ, MAP_PRIVATE, fd, 0);
	if (map == MAP_FAILED) {
		close(fd);
		return nil;
	}

	NSData *resultXML = nil;
	uint8_t *sliceBase = map;
	size_t sliceSize = fileSize;
	uint32_t magic = *(uint32_t *)map;

	if (magic == FAT_MAGIC || magic == FAT_CIGAM || magic == FAT_MAGIC_64 || magic == FAT_CIGAM_64) {
		BOOL is64 = (magic == FAT_MAGIC_64 || magic == FAT_CIGAM_64);
		BOOL swap = (magic == FAT_CIGAM || magic == FAT_CIGAM_64);

		if (fileSize < sizeof(struct fat_header)) goto bad;
		
		struct fat_header *fatHeader = (struct fat_header *)map;
		uint32_t nfat = swap ? OSSwapInt32(fatHeader->nfat_arch) : fatHeader->nfat_arch;
		if (nfat == 0) goto bad;

		size_t archHeaderSize = is64 ? sizeof(struct fat_arch_64) : sizeof(struct fat_arch);
		if (sizeof(struct fat_header) + archHeaderSize > fileSize) goto bad;

		uint64_t sliceOff = 0, sliceLen = 0;
		if (is64) {
			struct fat_arch_64 *arch = (struct fat_arch_64 *)(map + sizeof(struct fat_header));
			sliceOff = swap ? OSSwapInt64(arch->offset) : arch->offset;
			sliceLen = swap ? OSSwapInt64(arch->size) : arch->size;
		} else {
			struct fat_arch *arch = (struct fat_arch *)(map + sizeof(struct fat_header));
			sliceOff = swap ? OSSwapInt32(arch->offset) : arch->offset;
			sliceLen = swap ? OSSwapInt32(arch->size) : arch->size;
		}

		if (sliceOff > fileSize || sliceLen > fileSize - sliceOff) goto bad;
		sliceBase = map + sliceOff;
		sliceSize = (size_t)sliceLen;
	}

	if (sliceSize < sizeof(struct mach_header_64)) goto bad;
	struct mach_header_64 *header = (struct mach_header_64 *)sliceBase;
	if (header->magic != MH_MAGIC_64) goto bad;

	if (header->sizeofcmds > sliceSize - sizeof(struct mach_header_64)) goto bad;

	size_t offset = sizeof(struct mach_header_64);
	size_t endOfCmds = offset + header->sizeofcmds;
	struct linkedit_data_command *csCmd = NULL;

	for (uint32_t i = 0; i < header->ncmds; i++) {
		if (offset > endOfCmds || sizeof(struct load_command) > endOfCmds - offset) goto bad;
		
		struct load_command *cmd = (struct load_command *)(sliceBase + offset);
		
		if (cmd->cmdsize < sizeof(struct load_command) || cmd->cmdsize > endOfCmds - offset) goto bad;

		if (cmd->cmd == LC_CODE_SIGNATURE && cmd->cmdsize >= sizeof(struct linkedit_data_command)) {
			csCmd = (struct linkedit_data_command *)cmd;
			break;
		}
		offset += cmd->cmdsize;
	}

	if (!csCmd || csCmd->dataoff > sliceSize || csCmd->datasize > sliceSize - csCmd->dataoff) goto bad;

	uint8_t *csBase = sliceBase + csCmd->dataoff;
	uint32_t csSize = csCmd->datasize;
	if (csSize < sizeof(LCSuperBlob)) goto bad;

	LCSuperBlob *superBlob = (LCSuperBlob *)csBase;
	if (OSSwapBigToHostInt32(superBlob->magic) != CSMAGIC_EMBEDDED_SIGNATURE) goto bad;

	uint32_t count = OSSwapBigToHostInt32(superBlob->count);
	if (count > (csSize - sizeof(LCSuperBlob)) / sizeof(LCBlobIndex)) goto bad;

	for (uint32_t i = 0; i < count; i++) {
		if (OSSwapBigToHostInt32(superBlob->index[i].type) != CSSLOT_ENTITLEMENTS) continue;

		uint32_t blobOff = OSSwapBigToHostInt32(superBlob->index[i].offset);
		if (blobOff > csSize || sizeof(LCBlob) > csSize - blobOff) goto bad;

		LCBlob *blob = (LCBlob *)(csBase + blobOff);
		uint32_t blobLen = OSSwapBigToHostInt32(blob->length);
		if (blobLen <= sizeof(LCBlob) || blobLen > csSize - blobOff) goto bad;

		NSData *plistData = [NSData dataWithBytes:csBase + blobOff + sizeof(LCBlob)
										   length:blobLen - sizeof(LCBlob)];

		NSDictionary *entitlements = [NSPropertyListSerialization propertyListWithData:plistData
																			   options:NSPropertyListImmutable
																				format:nil
																				 error:nil];
		if (entitlements) {
			resultXML = [NSPropertyListSerialization dataWithPropertyList:entitlements
																   format:NSPropertyListXMLFormat_v1_0
																  options:0
																	error:nil];
		}
		break;
	}

bad:
	munmap(map, fileSize);
	close(fd);
	return resultXML;
}
