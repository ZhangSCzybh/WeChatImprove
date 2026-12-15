#import "CSCalendarMemoSchema.h"
#import "CSImageReference.h"

static NSString *const CSTimeJournalPrefix = @"com.wechat.enhance.time_machine.journal.";
NS_INLINE NSString *CSTimeJournalKey(NSString *account) {
    return CSCalendarMemoOwnerKey(account) ? [CSTimeJournalPrefix stringByAppendingString:account] : nil;
}

NS_INLINE BOOL CSTimeJournalIdentifier(id n) {
    return [n isKindOfClass:NSNumber.class] && CFGetTypeID((__bridge CFTypeRef)n)!=CFBooleanGetTypeID() &&
           [n longLongValue]>=0 && [n isEqualToNumber:@([n unsignedLongLongValue])];
}

NS_INLINE BOOL CSTimeJournalSourceValid(NSDictionary *s,NSString *account,NSString *chat) {
    if (![s isKindOfClass:NSDictionary.class] || s.count!=5 || !CSCalendarMemoValidSourceText(s[@"senderID"])) return NO;
    if (![chat hasSuffix:@"@chatroom"] && ![s[@"senderID"] isEqual:account] && ![s[@"senderID"] isEqual:chat]) return NO;
    if (!CSTimeJournalIdentifier(s[@"localID"]) || !CSTimeJournalIdentifier(s[@"serverID"]) ||
        (![s[@"localID"] unsignedLongLongValue] && ![s[@"serverID"] unsignedLongLongValue]) ||
        [s[@"localID"] unsignedLongLongValue] > UINT_MAX || !CSTimeJournalIdentifier(s[@"sent"]) ||
        [s[@"sent"] unsignedLongLongValue]==0 || [s[@"sent"] unsignedLongLongValue]>UINT_MAX) return NO;
    return CSTimeJournalIdentifier(s[@"messageType"]) && [@[@1,@3,@34,@43,@47] containsObject:s[@"messageType"]];
}

NS_INLINE BOOL CSTimeJournalPhotoValid(NSString *photo) {
    if (![photo isKindOfClass:NSString.class]) return NO;
    if ([photo hasPrefix:@"csbackup:"]) {
        NSCharacterSet *hex=[NSCharacterSet characterSetWithCharactersInString:@"0123456789abcdef"];
        return photo.length==73 && [photo rangeOfCharacterFromSet:hex.invertedSet options:0 range:NSMakeRange(9,64)].location==NSNotFound;
    }
    return CSImageNameBelongsToKey(photo,@"com.wechat.enhance.calendar_image.image_path",nil);
}

// Text and notes are user-authored. A message reference never contains the chat body.
NS_INLINE BOOL CSTimeJournalValid(id value, NSString *account) {
    if (!CSTimeJournalKey(account) || ![value isKindOfClass:NSDictionary.class] || [value count]>4096) return NO;
    NSMutableSet *ids=[NSMutableSet set];
    NSUInteger bytes=0;
    for (NSString *chat in value) {
        if (!CSCalendarMemoValidSourceText(chat) || ![value[chat] isKindOfClass:NSArray.class] ||
            [value[chat] count]>4096-ids.count) return NO;
        for (NSDictionary *row in value[chat]) {
            if (![row isKindOfClass:NSDictionary.class]) return NO;
            NSString *identifier=row[@"id"], *kind=row[@"kind"], *text=row[@"text"];
            if (![identifier isKindOfClass:NSString.class] || identifier.length!=36 ||
                ![[NSUUID alloc] initWithUUIDString:identifier] || [ids containsObject:identifier]) return NO;
            [ids addObject:identifier];
            if (!kind || ![@[@"saved",@"after",@"wish",@"capsule"] containsObject:kind] ||
                !CSCalendarMemoValidDay(row[@"date"]) || ![text isKindOfClass:NSString.class] || text.length>4096) return NO;
            NSUInteger expected=4;
            if (row[@"source"]) {
                if (!CSTimeJournalSourceValid(row[@"source"],account,chat)) return NO;
                expected++;
            } else if (![text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet].length) return NO;
            if (row[@"photo"]) {
                if (!CSTimeJournalPhotoValid(row[@"photo"])) return NO;
                expected++;
            }
            if ([kind isEqual:@"capsule"]) {
                if (!CSCalendarMemoValidDay(row[@"unlock"]) || [row[@"unlock"] compare:row[@"date"]]!=NSOrderedDescending) return NO;
                expected++;
                if (row[@"opened"]) {
                    if (!CSCalendarMemoValidDay(row[@"opened"]) || [row[@"opened"] compare:row[@"unlock"]]==NSOrderedAscending) return NO;
                    expected++;
                }
            } else {
                if (row[@"note"]) {
                    if (![row[@"note"] isKindOfClass:NSString.class] || [row[@"note"] length]>4096 ||
                        !CSCalendarMemoValidDay(row[@"noteDate"])) return NO;
                    bytes+=[row[@"note"] lengthOfBytesUsingEncoding:NSUTF8StringEncoding];
                    expected+=2;
                }
                if (row[@"status"]) {
                    if (![@[@"waiting",@"done",@"memory"] containsObject:row[@"status"]]) return NO;
                    expected++;
                }
            }
            bytes+=[text lengthOfBytesUsingEncoding:NSUTF8StringEncoding];
            if (bytes>2*1024*1024 || row.count!=expected) return NO;
        }
    }
    return YES;
}

NS_INLINE BOOL CSTimeJournalDue(NSDictionary *row,NSString *today) {
    return [row[@"kind"] isEqual:@"capsule"] && !row[@"opened"] && [today compare:row[@"unlock"]]!=NSOrderedAscending;
}

NS_INLINE BOOL CSTimeJournalMatches(NSDictionary *row,NSString *kind) {
    return [row[@"kind"] isEqual:kind] || ([kind isEqual:@"after"] && [row[@"note"] length]);
}

NS_INLINE NSDictionary *CSTimeJournalSummary(NSArray<NSDictionary *> *records, NSString *today, NSInteger year) {
    NSInteger saved=0, after=0, wish=0, done=0, capsule=0, due=0, pending=0;
    NSMutableArray *notes=[NSMutableArray new];
    for (NSDictionary *row in records) {
        if (!year || [row[@"date"] integerValue]==year) {
            if ([row[@"kind"] isEqual:@"saved"]) saved++;
            if ([row[@"kind"] isEqual:@"wish"]) {
                wish++;
                if ([row[@"status"] isEqual:@"done"]) done++;
            }
            if ([row[@"kind"] isEqual:@"capsule"]) capsule++;
            if (CSTimeJournalDue(row,today)) due++;
        }
        if (CSTimeJournalMatches(row,@"after") && (!year || [(row[@"noteDate"] ?: row[@"date"]) integerValue]==year)) {
            after++;
            if (!row[@"note"] && ![row[@"status"] isEqual:@"done"] && ![row[@"status"] isEqual:@"memory"]) pending++;
            if (year && [row[@"note"] length] && notes.count<3) [notes addObject:row[@"note"]];
        }
    }
    return @{@"saved":@(saved),@"after":@(after),@"wish":@(wish),@"done":@(done),@"capsule":@(capsule),
             @"due":@(due),@"pending":@(pending),@"notes":notes.copy};
}
