#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

// Settings keys: automatic, menu, profiles, activeID, defaultQuality. Profile keys:
// id, name, quality. Custom profiles also require endpoint and domains.
FOUNDATION_EXPORT NSString *const CSVideoParseSettingsKey;
FOUNDATION_EXPORT NSDictionary *CSVideoParseSettings(void);
FOUNDATION_EXPORT BOOL CSVideoParseSaveSettings(NSDictionary *settings, NSError **error);
FOUNDATION_EXPORT NSDictionary *CSVideoParseDefaultProfile(void);
FOUNDATION_EXPORT NSDictionary *CSVideoParseActiveProfile(void);
FOUNDATION_EXPORT BOOL CSVideoParseAutomaticEnabled(void);
FOUNDATION_EXPORT BOOL CSVideoParseMenuEnabled(void);
FOUNDATION_EXPORT NSArray<NSURL *> *CSVideoParseLinks(NSString *text);
FOUNDATION_EXPORT BOOL CSVideoParseProfileSupportsLink(NSDictionary *profile, NSURL *source);
FOUNDATION_EXPORT BOOL CSVideoParseUsesBuiltinProfile(NSDictionary *profile);

// The returned block cancels the entire download. Progress and completion run
// on main. Cancellation reports NSURLErrorCancelled. Each item has a file URL and a video
// boolean. A live photo additionally has a liveVideo file URL. The caller owns
// the successful files and deletes them once the send is over.
FOUNDATION_EXPORT dispatch_block_t _Nullable CSVideoParseDownload(NSDictionary *profile, NSURL *source,
    void (^_Nullable progress)(NSString *status, double fraction),
    void (^completion)(NSArray<NSDictionary *> * _Nullable localItems, NSError * _Nullable error));

NS_ASSUME_NONNULL_END
