#import "CSBackupAssets.h"
#import "CSBackupCodec.h"
#import "CSBackupRegistry.h"
#import "CSCalendarProfile.h"
#import "CSImageReference.h"
#import "CSBackupRestoreDiagnostics.h"
#import <ImageIO/ImageIO.h>
#import <sys/stat.h>
#import <errno.h>
static id AssetError(NSError **error,NSString *message){if(error)*error=CSBackupFailure(message);return nil;}
static id AssetReadError(NSError **error,NSString *message,NSError *cause) {
    if(error){NSMutableDictionary *info=[@{NSLocalizedDescriptionKey:message} mutableCopy];if(cause)info[NSUnderlyingErrorKey]=cause;
        if(cause.userInfo[NSFilePathErrorKey])info[NSFilePathErrorKey]=cause.userInfo[NSFilePathErrorKey];
        *error=[NSError errorWithDomain:@"CSBackupAsset" code:1 userInfo:info];}return nil;
}
// Rebase only recognized filenames. Preserve capture compatibility for older
// direct-child PNGs already in this root, never relocate an arbitrary filename.
static NSString *CapturePath(NSString *reference, NSString *key, NSString *contact, NSURL *root) {
    NSString *name=CSImageReferenceName(reference,key,contact,root);
    if(name) return [root URLByAppendingPathComponent:name].path;
    NSString *old=CSImageNormalizedPath(reference);
    if(!old || ![old.pathExtension.lowercaseString isEqual:@"png"]) return nil;
    NSString *leaf=old.lastPathComponent.lowercaseString;
    if ([leaf hasPrefix:@"backup_"] || [leaf hasPrefix:@"tabbar_icon_"] ||
        [leaf hasPrefix:@"separator_"] || [leaf isEqual:@"touch_trail.png"]) return nil;
    NSString *parent=old.stringByDeletingLastPathComponent;
    return ([parent isEqual:CSImageNormalizedPath(root.path)] ||
            [parent isEqual:CSImageNormalizedPath(root.path.stringByResolvingSymlinksInPath)]) ? old : nil;
}

static BOOL RecordMissing(NSString *path,NSDictionary *field,NSString *contact,NSMutableArray *missing) {
    if(!missing)return NO;
    struct stat st;
    // Do not confuse permissions, malformed files or dangling symlinks with absent files.
    if(lstat(path.fileSystemRepresentation,&st)==0||errno!=ENOENT)return NO;
    // Reset preview and rollback must preserve the exact stored reference,
    // including a relative filename or the original /var alias.
    id stored=contact ? field[@"value"][contact][@"separatorImagePath"] : field[@"value"];
    NSMutableDictionary *record=[@{@"domain":field[@"domain"],@"key":field[@"key"],
        @"path":[stored isKindOfClass:NSString.class] ? stored : path} mutableCopy];
    if(contact)record[@"contact"]=contact;
    [missing addObject:record];return YES;
}
static NSString *ReadAsset(NSString *path,NSURL *root,NSMutableDictionary *assets,NSError **error) {
    NSString *base=root.path.stringByStandardizingPath,*resolvedBase=base.stringByResolvingSymlinksInPath,*p=path.stringByStandardizingPath;
    NSString *relative=nil;
    if([p hasPrefix:[base stringByAppendingString:@"/"]])relative=[p substringFromIndex:base.length+1];
    else if([p hasPrefix:[resolvedBase stringByAppendingString:@"/"]])relative=[p substringFromIndex:resolvedBase.length+1];
    if(!relative.length)return AssetError(error,@"图片路径不在插件资源目录内或包含符号链接");
    // System container aliases (such as /var and /private/var) are legitimate.
    // Resolve the trusted parent first, but still reject links inside the resource directory.
    p=[resolvedBase stringByAppendingPathComponent:relative];
    struct stat rootStat;
    if((lstat(base.fileSystemRepresentation,&rootStat)==0&&S_ISLNK(rootStat.st_mode))||![p isEqual:p.stringByResolvingSymlinksInPath])return AssetError(error,@"图片路径不在插件资源目录内或包含符号链接");
    struct stat st;if(lstat(p.fileSystemRepresentation,&st)){if(error)*error=CSBackupFileError(p,@"inspect-image",errno);return nil;}
    if(!S_ISREG(st.st_mode)||st.st_size<=0||st.st_size>4*1024*1024)return AssetError(error,@"图片不是普通文件或超过 4 MiB");
    NSData *data=[NSData dataWithContentsOfFile:p options:NSDataReadingMappedIfSafe error:error];if(!data)return nil;
    if(![CSBackupAssets validImage:data])return AssetError(error,@"自定义图片无效或尺寸过大");
    NSString *hash=[CSBackupCodec digest:data];assets[hash]=data;
    return [@"csbackup:" stringByAppendingString:hash];
}
static NSString *Materialize(NSString *reference,NSString *name,NSDictionary *assets,NSMutableDictionary *writes,NSError **error) {
    if([reference isKindOfClass:NSString.class]&&([reference isAbsolutePath]||[reference hasPrefix:@"file:"])){
        if(error)*error=CSBackupRestoreError(CSBackupFailure(@"备份包含旧的绝对图片路径，无法仅凭路径找回图片。请在原版本重新导出包含图片资源的 .wcbak；原件未修改。"),@"asset-reference",CSBackupRestoreCompatibility,nil);return nil;
    }
    if(![reference isKindOfClass:NSString.class]||![reference hasPrefix:@"csbackup:"]||reference.length!=73)return AssetError(error,@"图片引用无效");
    NSString *hash=[reference substringFromIndex:9];NSData *data=assets[hash];
    if(!data){if(error)*error=CSBackupRestoreError(CSBackupFailure(@"备份引用的图片未包含在文件内，未创建恢复计划，原件已保留。"),@"asset-reference",CSBackupRestoreMissingResource,nil);return nil;}
    // assets contains only immutable bytes verified once by this materialization.
    NSString *filename=name ?: [NSString stringWithFormat:@"backup_%@.png",hash];
    NSDictionary *record=@{@"present":@YES,@"data":data};
    if(writes[filename]&&![writes[filename] isEqual:record])return AssetError(error,@"多个配置引用了冲突的固定图片");
    writes[filename]=record;return filename;
}
// Apply the same portable-reference rules to active and saved conversation photos.
static BOOL IsCalendarImageResource(NSString *resource) {
    return [resource isEqual:@"covers"] || [resource isEqual:@"time_books"] || [resource isEqual:@"time_records"];
}
static BOOL MapCoverImages(NSMutableDictionary *field, NSString *resource, NSString *(^convert)(NSString *, NSArray *)) {
    NSMutableDictionary *profiles=[field[@"value"] mutableCopy];
    for (NSString *tab in profiles.allKeys) {
        if ([resource isEqual:@"time_books"] || [resource isEqual:@"time_records"]) {
            // A book has a single photo per chat. Journal entries have individual
            // UUIDs, so identical bytes are independently replaceable after restore.
            BOOL book=[resource isEqual:@"time_books"];
            NSMutableArray *rows=book ? [NSMutableArray arrayWithObject:profiles[tab]] : [profiles[tab] mutableCopy];
            for (NSUInteger index=0; index<rows.count; index++) {
                NSDictionary *row=rows[index];
                NSString *image=row[@"photo"];
                if (!image.length) continue;
                NSString *result=convert(image,@[field[@"key"],tab,book ? @"book" : row[@"id"],image]);
                if (!result) return NO;
                NSMutableDictionary *updated=[row mutableCopy];
                updated[@"photo"]=result.length ? result : nil;
                rows[index]=updated;
            }
            profiles[tab]=book ? rows.firstObject : rows;
            continue;
        }
        NSMutableDictionary *profile=[profiles[tab] mutableCopy];
        NSMutableDictionary *album=[profile[CSCalendarAlbumKey] mutableCopy];
        for (NSString *scope in [@[@""] arrayByAddingObjectsFromArray:album.allKeys ?: @[]]) {
            NSMutableDictionary *slot=scope.length ? [album[scope] mutableCopy] : profile;
            for (NSString *key in @[CSCalendarImagePathKey, CSCalendarPhotoKey]) {
                NSString *image=slot[key];
                if (!image.length) continue;
                NSString *result=convert(image,@[field[@"key"],tab,scope,key,image]);
                if (!result) return NO;
                slot[key]=result.length ? result : nil;
            }
            if (scope.length) album[scope]=slot;
        }
        profile[CSCalendarAlbumKey]=album;
        profiles[tab]=profile;
    }
    field[@"value"]=profiles;
    return YES;
}
@implementation CSBackupAssets
// This conversion is for live preferences only. Imported documents must
// always use csbackup: references and go through Materialize.
+ (NSDictionary *)repairedImagePreferences:(NSDictionary *)preferences root:(NSURL *)root {
    NSMutableDictionary *changes=[NSMutableDictionary dictionary];
    NSMutableSet *verified=[NSMutableSet set];
    for (NSString *key in preferences) {
        NSDictionary *entry=[CSBackupRegistry entryForDomain:@"standard" key:key];
        NSString *resource=entry[@"resource"];
        id value=preferences[key];
        if (!resource || ![CSBackupRegistry validateValue:value entry:entry error:NULL]) continue;
        NSString *(^repair)(NSString *,NSString *)=^NSString *(NSString *reference,NSString *contact) {
            if (!reference.isAbsolutePath) return reference;
            NSString *owner=IsCalendarImageResource(resource) ? CSCalendarImagePathKey : key;
            NSString *path=CSImageResolvedPath(reference,owner,contact,root);
            if (!path) return reference;
            if (![verified containsObject:path]) {
                @autoreleasepool {
                    if (!ReadAsset(path,root,[NSMutableDictionary dictionary],NULL)) return reference;
                    [verified addObject:path];
                }
            }
            return path.lastPathComponent;
        };
        id repaired=value;
        if ([resource isEqual:@"file"]) repaired=repair(value,nil);
        else if (IsCalendarImageResource(resource)) {
            NSMutableDictionary *field=[@{@"key":key,@"value":value} mutableCopy];
            MapCoverImages(field,resource,^NSString *(NSString *reference,__unused NSArray *identity){return repair(reference,nil);});
            repaired=field[@"value"];
        } else if ([resource isEqual:@"contacts"]) {
            NSMutableDictionary *contacts=[value mutableCopy];
            for (NSString *contact in value) {
                NSMutableDictionary *config=[value[contact] mutableCopy];
                if (config[@"separatorImagePath"]) config[@"separatorImagePath"]=repair(config[@"separatorImagePath"],contact);
                contacts[contact]=config;
            }
            repaired=contacts;
        }
        if (![repaired isEqual:value]) changes[key]=repaired;
    }
    return changes;
}
+ (BOOL)validImage:(NSData *)data {
    if(![data isKindOfClass:NSData.class]||!data.length||data.length>4*1024*1024)return NO;
    CGImageSourceRef source=CGImageSourceCreateWithData((__bridge CFDataRef)data,NULL);if(!source)return NO;
    NSUInteger frames=CGImageSourceGetCount(source);NSDictionary *props=CFBridgingRelease(CGImageSourceCopyPropertiesAtIndex(source,0,NULL));
    double w=[props[(__bridge NSString *)kCGImagePropertyPixelWidth] doubleValue],h=[props[(__bridge NSString *)kCGImagePropertyPixelHeight] doubleValue];
    BOOL valid=frames==1&&w>0&&h>0&&w*h<=16000000;
    if(valid){CGImageRef decoded=CGImageSourceCreateImageAtIndex(source,0,(__bridge CFDictionaryRef)@{(__bridge NSString *)kCGImageSourceShouldCache:@NO});valid=decoded!=NULL;if(decoded)CGImageRelease(decoded);}
    CFRelease(source);return valid;
}
+ (NSArray *)captureFields:(NSArray *)fields root:(NSURL *)root assets:(NSMutableDictionary *)assets error:(NSError **)error {
    return [self captureFields:fields root:root assets:assets missing:nil error:error];
}
+ (NSArray *)captureFields:(NSArray *)fields root:(NSURL *)root assets:(NSMutableDictionary *)assets missing:(NSMutableArray *)missing error:(NSError **)error {
    return [self captureFields:fields root:root assets:assets missing:missing warnings:nil error:error];
}
+ (NSArray *)captureFields:(NSArray *)fields root:(NSURL *)root assets:(NSMutableDictionary *)assets missing:(NSMutableArray *)missing warnings:(NSMutableArray *)warnings error:(NSError **)error {
    NSMutableArray *result=[NSMutableArray array];
    for(NSDictionary *field in fields) {
        NSMutableDictionary *f=[field mutableCopy];NSDictionary *entry=[CSBackupRegistry entryForDomain:f[@"domain"] key:f[@"key"]];NSString *resource=entry[@"resource"];
        if([resource isEqual:@"file"]) {
            NSString *reference=[f[@"present"] boolValue]?f[@"value"]:nil;
            NSString *path=reference.length ? CapturePath(reference,f[@"key"],nil,root) : nil;
            if(reference.length && !path) return AssetError(error,@"自定义图片路径无效，请检查对应的图片设置。");
            // These renderers use their system appearance when an old image no
            // longer exists. Export that effective unset state without changing defaults.
            BOOL optionalImage=[entry[@"module"] isEqual:@"tabbar"] || [field[@"key"] isEqual:CSCalendarImagePathKey] ||
                [field[@"key"] isEqual:@"com.wechat.enhance.quick_panel.background_image_path"];
            if(optionalImage && (!path.length || RecordMissing(path,field,nil,missing ?: [NSMutableArray array]))) {
                if(path.length) [warnings addObject:[NSString stringWithFormat:@"%@有图片文件缺失，未包含在本次备份中。",CSBackupRegistry.moduleTitles[entry[@"module"]]]];
                f[@"present"]=@NO; [f removeObjectForKey:@"value"];
                [result addObject:f]; continue;
            }
            NSString *fixed=CSImageFixedName(f[@"key"]);NSString *fallback=fixed?[root URLByAppendingPathComponent:fixed].path:nil;
            if(path.length) {
                // Existing readers use the fixed file when the saved sandbox path has moved.
                if(![NSFileManager.defaultManager fileExistsAtPath:path]&&fallback&&[NSFileManager.defaultManager fileExistsAtPath:fallback])path=fallback;
                NSError *readError=nil;NSString *ref=ReadAsset(path,root,assets,&readError);
                if(ref)f[@"value"]=ref;
                else if(RecordMissing(path,field,nil,missing)){f[@"present"]=@NO;[f removeObjectForKey:@"value"];}
                else return AssetReadError(error,[NSString stringWithFormat:@"%@：图片 %@ 无法完整读取。可在“修复当前配置”中重新选择图片后重试。",CSBackupRegistry.moduleTitles[entry[@"module"]],path.lastPathComponent],readError);
            } else if(fallback&&[NSFileManager.defaultManager fileExistsAtPath:fallback]) {
                NSString *ref=ReadAsset(fallback,root,assets,error);if(!ref)return nil;f[@"fallbackAsset"]=ref;
            }
        } else if (IsCalendarImageResource(resource) && [f[@"present"] boolValue]) {
            __block NSError *coverError=nil;
            if (!MapCoverImages(f,resource,^NSString *(NSString *image, __unused NSArray *identity) {
                if (![resource isEqual:@"covers"] && !CSImageReferenceName(image,CSCalendarImagePathKey,nil,root))
                    return AssetError(&coverError,@"时光机照片不属于当前图片目录，请重新选择。");
                NSString *path=CapturePath(image,CSCalendarImagePathKey,nil,root);
                if (!path) return AssetError(&coverError,@"分组封面或时光机照片路径无效。");
                if (RecordMissing(path,field,nil,[NSMutableArray array])) {
                    [warnings addObject:@"分组封面或时光机照片文件缺失，未包含在本次备份中。"];
                    return @"";
                }
                return ReadAsset(path,root,assets,&coverError);
            })) { if (error) *error=coverError; return nil; }
        } else if([resource isEqual:@"contacts"]&&[f[@"present"] boolValue]) {
            NSMutableDictionary *contacts=[f[@"value"] mutableCopy];
            for(NSString *contact in [contacts.allKeys sortedArrayUsingSelector:@selector(compare:)]) {
                NSMutableDictionary *config=[contacts[contact] mutableCopy];NSString *path=config[@"separatorImagePath"];
                if(path.length) {
                    path=CapturePath(path,f[@"key"],contact,root);
                    if (!path) return AssetError(error,@"联系人分隔图片路径无效。");
                    NSError *readError=nil;NSString *ref=ReadAsset(path,root,assets,&readError);
                    if(ref)config[@"separatorImagePath"]=ref;
                    else if(RecordMissing(path,field,contact,missing))[config removeObjectForKey:@"separatorImagePath"];
                    else return AssetReadError(error,[NSString stringWithFormat:@"联系人 %@ 的分隔图片无法读取，可在“修复当前配置”中重新选择或清除图片。",contact],readError);
                }
                contacts[contact]=config;
            }
            f[@"value"]=contacts;
        }
        [result addObject:f];
    }
    return result;
}
+ (NSArray *)materializeFields:(NSArray *)fields assets:(NSDictionary *)assets root:(NSURL *)root writes:(NSMutableDictionary *)writes error:(NSError **)error {
    if (!root.isFileURL) return AssetError(error,@"图片资源目录无效");
    assets=[self immutableAssets:assets error:error];if(!assets)return nil;
    for(id hash in assets){
        NSData *data=assets[hash];
        if(![hash isKindOfClass:NSString.class]||[hash length]!=64||![data isKindOfClass:NSData.class]||
           ![[CSBackupCodec digest:data] isEqual:hash]||![self validImage:data])return AssetError(error,@"备份图片资源校验失败");
    }
    NSMutableArray *result=[NSMutableArray array];
    for(NSDictionary *field in fields) {
        NSMutableDictionary *f=[field mutableCopy];NSDictionary *entry=[CSBackupRegistry entryForDomain:f[@"domain"] key:f[@"key"]];NSString *resource=entry[@"resource"];
        if([resource isEqual:@"file"]) {
            NSString *ref=[f[@"present"] boolValue]?f[@"value"]:nil,*fixed=CSImageFixedName(f[@"key"]);
            if(ref.length) { NSString *path=Materialize(ref,fixed?:CSImageOwnedName(f[@"key"],nil),assets,writes,error);if(!path)return nil;f[@"value"]=path; }
            else if(f[@"fallbackAsset"]) { if(!fixed||!Materialize(f[@"fallbackAsset"],fixed,assets,writes,error))return nil; }
            else if(fixed)writes[fixed]=@{@"present":@NO};
        } else if (IsCalendarImageResource(resource) && [f[@"present"] boolValue]) {
            __block NSError *coverError=nil;
            if (f[@"fallbackAsset"]) return AssetError(error,@"时光机照片不能使用额外的回退图片。");
            if (!MapCoverImages(f,resource,^NSString *(NSString *image, __unused NSArray *identity) {
                // The calendar image store accepts this prefix and 48 hex digits.
                NSString *name=[NSString stringWithFormat:@"backup_63616c656e646172%@.png",[[CSBackupCodec digest:identity] substringToIndex:48]];
                return Materialize(image,name,assets,writes,&coverError);
            })) { if (error) *error=coverError; return nil; }
        } else if([resource isEqual:@"contacts"]&&[f[@"present"] boolValue]) {
            NSMutableDictionary *contacts=[f[@"value"] mutableCopy];
            for(NSString *contact in contacts.allKeys) {
                NSMutableDictionary *config=[contacts[contact] mutableCopy];NSString *ref=config[@"separatorImagePath"];
                if(ref.length) { NSString *path=Materialize(ref,CSImageOwnedName(f[@"key"],contact),assets,writes,error);if(!path)return nil;config[@"separatorImagePath"]=path; }
                contacts[contact]=config;
            }
            f[@"value"]=contacts;
        } else if(f[@"fallbackAsset"])return AssetError(error,@"非图片配置包含非法资源引用");
        [f removeObjectForKey:@"fallbackAsset"];[result addObject:f];
    }
    return result;
}
+ (NSDictionary *)immutableAssets:(NSDictionary *)assets error:(NSError **)error {
    if(![assets isKindOfClass:NSDictionary.class]||assets.count>256)return AssetError(error,@"图片资源清单无效");
    NSDictionary *source=[assets copy];NSUInteger total=0;
    NSMutableDictionary *frozen=[NSMutableDictionary dictionaryWithCapacity:assets.count];
    for(id key in source){
        NSData *data=source[key];
        if(![data isKindOfClass:NSData.class]||!data.length||data.length>4*1024*1024)return AssetError(error,@"图片资源损坏或超过限制");
        total+=data.length;if(total>24*1024*1024)return AssetError(error,@"图片资源总大小超过限制");
        // -copy may retain immutable/mapped NSData. Own the actual bytes so a
        // later external write cannot change what validation/sealing observes.
        frozen[key]=[[NSData alloc]initWithBytes:data.bytes length:data.length];
    }
    return [frozen copy];
}
@end
