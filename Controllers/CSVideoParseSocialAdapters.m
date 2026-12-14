#import "CSVideoParseSocialAdapters.h"

static NSDictionary *CSSocialDictionary(id value) {
    return [value isKindOfClass:NSDictionary.class] ? value : nil;
}

static NSArray *CSSocialArray(id value) {
    return [value isKindOfClass:NSArray.class] ? value : nil;
}

static NSString *CSSocialString(id value) {
    return [value isKindOfClass:NSString.class] ? value : nil;
}

static BOOL CSSocialMatchesHost(NSString *host, NSArray<NSString *> *domains) {
    for (NSString *domain in domains) {
        if ([host isEqualToString:domain] || [host hasSuffix:[@"." stringByAppendingString:domain]]) return YES;
    }
    return NO;
}

static NSArray<NSString *> *CSSocialXHSDomains(void) {
    return @[@"xhscdn.com", @"xhscdn.net", @"xhsimg.com"];
}

static NSURL *CSSocialURL(id value, NSArray<NSString *> *domains) {
    NSString *string=CSSocialString(value);
    if (!string.length || string.length>4096) return nil;
    if ([string hasPrefix:@"//"]) string=[@"https:" stringByAppendingString:string];
    NSURLComponents *parts=[NSURLComponents componentsWithString:string];
    NSString *host=parts.host.lowercaseString;
    if (parts.user || parts.password || !CSSocialMatchesHost(host,domains)) return nil;
    if ([parts.scheme.lowercaseString isEqualToString:@"http"] &&
        (!parts.port || [parts.port isEqual:@80]) && CSSocialMatchesHost(host,CSSocialXHSDomains())) {
        parts.scheme=@"https";
        parts.port=nil;
    }
    if (![parts.scheme.lowercaseString isEqualToString:@"https"] ||
        (parts.port && ![parts.port isEqual:@443])) return nil;
    if ([parts.path.pathExtension.lowercaseString isEqualToString:@"m3u8"] ||
        [parts.path.pathExtension.lowercaseString isEqualToString:@"mpd"]) return nil;
    return parts.URL;
}

static NSURL *CSSocialFirstURL(id value, NSArray<NSString *> *domains) {
    NSURL *url=CSSocialURL(value,domains);
    if (url) return url;
    NSArray *list=CSSocialArray(value);
    for (id item in list) {
        url=CSSocialURL(item,domains) ?: CSSocialURL(CSSocialDictionary(item)[@"url"],domains);
        if (url) return url;
    }
    return CSSocialURL(CSSocialDictionary(value)[@"url"],domains);
}

static NSRange CSSocialJSONObjectRange(NSString *html, NSUInteger start) {
    NSUInteger braces=0;
    BOOL quoted=NO, escaped=NO;
    for (NSUInteger index=start; index<html.length; index++) {
        unichar character=[html characterAtIndex:index];
        if (quoted) {
            if (escaped) escaped=NO;
            else if (character=='\\') escaped=YES;
            else if (character=='"') quoted=NO;
        } else if (character=='"') quoted=YES;
        else if (character=='{') braces++;
        else if (character=='}' && --braces==0) return NSMakeRange(start,index-start+1);
    }
    return NSMakeRange(NSNotFound,0);
}

static NSDictionary *CSSocialJSONFromHTML(NSString *html, NSString *marker) {
    NSRange anchor=[html rangeOfString:marker];
    if (anchor.location==NSNotFound) return nil;
    NSUInteger start=NSMaxRange(anchor);
    NSCharacterSet *whitespace=NSCharacterSet.whitespaceAndNewlineCharacterSet;
    while (start<html.length && [whitespace characterIsMember:[html characterAtIndex:start]]) start++;
    if (start<html.length && [html characterAtIndex:start]=='=') start++;
    while (start<html.length && [whitespace characterIsMember:[html characterAtIndex:start]]) start++;
    if (start==html.length || [html characterAtIndex:start]!='{') return nil;
    NSRange range=CSSocialJSONObjectRange(html,start);
    if (range.location==NSNotFound) return nil;
    NSString *body=[html substringWithRange:range];
    NSData *data=[body dataUsingEncoding:NSUTF8StringEncoding];
    NSDictionary *object=CSSocialDictionary([NSJSONSerialization JSONObjectWithData:data options:0 error:nil]);
    if (object || ![body containsString:@"undefined"]) return object;

    // Xiaohongshu embeds JavaScript's undefined in an otherwise JSON object.
    NSRegularExpression *tokens=[NSRegularExpression regularExpressionWithPattern:
        @"\"(?:\\\\.|[^\"\\\\])*\"|\\bundefined\\b" options:0 error:nil];
    NSMutableString *normalized=[body mutableCopy];
    for (NSTextCheckingResult *token in [[tokens matchesInString:body options:0 range:NSMakeRange(0,body.length)] reverseObjectEnumerator]) {
        if ([body characterAtIndex:token.range.location]!='"') [normalized replaceCharactersInRange:token.range withString:@"null"];
    }
    return CSSocialDictionary([NSJSONSerialization JSONObjectWithData:[normalized dataUsingEncoding:NSUTF8StringEncoding] options:0 error:nil]);
}

static NSString *CSSocialPostID(NSURL *url) {
    NSArray<NSString *> *path=url.path.pathComponents;
    for (NSString *marker in @[@"explore",@"item",@"notes",@"note",@"short-video",@"long-video",@"photo"]) {
        NSUInteger index=[path indexOfObject:marker];
        if (index!=NSNotFound && index+1<path.count) return path[index+1];
    }
    return nil;
}

static NSDictionary *CSSocialEmbeddedObject(NSData *page, NSString *html, NSArray<NSString *> *markers) {
    NSString *lead=[html stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if ([lead hasPrefix:@"{"]) return CSSocialDictionary([NSJSONSerialization JSONObjectWithData:page options:0 error:nil]);
    for (NSString *marker in markers) {
        NSDictionary *object=CSSocialJSONFromHTML(html,marker);
        if (object) return object;
    }
    return nil;
}

static NSDictionary *CSSocialXHSNote(NSDictionary *root, NSString *postID) {
    NSDictionary *note=CSSocialDictionary(root[@"note"]);
    NSDictionary *noteMap=CSSocialDictionary(note[@"noteDetailMap"]) ?: CSSocialDictionary(root[@"noteDetailMap"]);
    if (noteMap) {
        if (postID.length) note=CSSocialDictionary(noteMap[postID]);
        else note=noteMap.count==1 ? CSSocialDictionary(noteMap.allValues.firstObject) : nil;
        if (!note) return nil;
        return CSSocialDictionary(note[@"note"]) ?: note;
    }
    NSDictionary *noteData=CSSocialDictionary(root[@"noteData"]);
    NSDictionary *mobile=CSSocialDictionary(CSSocialDictionary(noteData[@"data"])[@"noteData"]);
    if (mobile) {
        NSString *identity=CSSocialString(mobile[@"noteId"]);
        return postID.length && [identity isEqualToString:postID] ? mobile : nil;
    }
    note=noteData ?: note ?: root;
    NSString *identity=CSSocialString(note[@"noteId"]) ?: CSSocialString(note[@"id"]);
    return !postID.length || !identity.length || [identity isEqualToString:postID] ? note : nil;
}

static NSURL *CSSocialBestRepresentation(NSArray *variants, NSArray<NSString *> *domains, NSArray<NSString *> *keys) {
    NSURL *best=nil;
    double bestPixels=0;
    for (id entry in variants) {
        NSDictionary *variant=CSSocialDictionary(entry);
        NSURL *url=nil;
        for (NSString *key in keys) {
            url=CSSocialFirstURL(variant[key],domains);
            if (url) break;
        }
        if (!url) continue;
        double pixels=[CSSocialString(variant[@"width"]) ?: [variant[@"width"] description] doubleValue] *
            [CSSocialString(variant[@"height"]) ?: [variant[@"height"] description] doubleValue];
        if (!best || pixels>bestPixels) {
            best=url;
            bestPixels=pixels;
        }
    }
    return best;
}

static NSURL *CSSocialXHSVideo(NSDictionary *data, NSArray<NSString *> *domains) {
    NSDictionary *video=CSSocialDictionary(data[@"video"]) ?: data;
    NSDictionary *media=CSSocialDictionary(video[@"media"]) ?: CSSocialDictionary(video[@"mediaV2"]) ?: video;
    NSDictionary *stream=CSSocialDictionary(media[@"stream"]);
    for (NSString *codec in @[@"h264",@"h265"]) {
        NSURL *url=CSSocialBestRepresentation(CSSocialArray(stream[codec]),domains,@[@"masterUrl",@"master_url",@"backupUrls"]);
        if (url) return url;
    }
    return CSSocialFirstURL(video[@"url"],domains);
}

static NSURL *CSSocialXHSImage(NSDictionary *image, NSArray<NSString *> *domains) {
    NSURL *defaultURL=CSSocialFirstURL(image[@"urlDefault"],domains);
    if (defaultURL) return defaultURL;
    NSArray *variants=CSSocialArray(image[@"infoList"]);
    for (id entry in variants) {
        NSDictionary *variant=CSSocialDictionary(entry);
        if (![variant[@"imageScene"] isEqual:@"H5_DTL"]) continue;
        NSURL *detail=CSSocialFirstURL(variant[@"url"],domains);
        if (detail) return detail;
    }
    return CSSocialFirstURL(image[@"url"],domains) ?: CSSocialFirstURL(image[@"urlPre"],domains) ?:
        CSSocialFirstURL(variants,domains);
}

static NSURL *CSSocialXHSPreferredStill(id value) {
    NSString *fileID = CSSocialString(value);
    NSArray<NSString *> *pathComponents = [fileID componentsSeparatedByString:@"/"];
    if (pathComponents.count > 2 || (pathComponents.count == 2 &&
        ![@[@"notes_pre_post", @"note_pre_post_uhdr"] containsObject:pathComponents.firstObject])) return nil;
    NSString *token = pathComponents.lastObject;
    NSCharacterSet *characters = [NSCharacterSet characterSetWithCharactersInString:@"abcdefghijklmnopqrstuvwxyz0123456789"];
    if (token.length != 40 || [token rangeOfCharacterFromSet:characters.invertedSet].location != NSNotFound) return nil;
    NSURLComponents *parts = [NSURLComponents new];
    parts.scheme = @"https";
    parts.host = @"sns-na-i1.xhscdn.com";
    parts.path = [@"/" stringByAppendingString:fileID];
    parts.percentEncodedQuery = @"imageView2/2/w/1080/format/jpg";
    return parts.URL;
}

static NSArray<NSDictionary *> *CSSocialXHSItems(NSDictionary *root, NSString *postID) {
    NSArray *domains=CSSocialXHSDomains();
    NSDictionary *note=CSSocialXHSNote(root,postID);
    NSURL *video=CSSocialXHSVideo(CSSocialDictionary(note[@"video"]),domains);
    if (video) return @[@{@"remote":video,@"video":@YES}];

    NSArray *images=CSSocialArray(note[@"imageList"]) ?: CSSocialArray(note[@"imagesList"]) ?: CSSocialArray(note[@"image_list"]);
    NSMutableArray *result=[NSMutableArray array];
    NSMutableSet<NSURL *> *seen=[NSMutableSet set];
    for (id entry in images) {
        NSDictionary *image=CSSocialDictionary(entry);
        NSURL *advertised=CSSocialXHSImage(image,domains) ?: CSSocialURL(entry,domains);
        if (!advertised || [seen containsObject:advertised]) continue;
        NSDictionary *livePhoto=CSSocialDictionary(image[@"livePhoto"]) ?: CSSocialDictionary(image[@"video"]);
        BOOL live=[image[@"livePhoto"] isEqual:@YES] || livePhoto != nil;
        NSURL *motion=CSSocialXHSVideo(livePhoto,domains);
        if (!motion && [image[@"livePhoto"] isEqual:@YES] && CSSocialDictionary(image[@"stream"]))
            motion=CSSocialXHSVideo(@{@"stream":image[@"stream"]},domains);
        NSURL *preferred=live ? nil : CSSocialXHSPreferredStill(image[@"fileId"]);
        NSURL *url=preferred ?: advertised;
        if ([seen containsObject:url]) continue;
        [seen addObject:url];
        [seen addObject:advertised];
        NSMutableDictionary *item=[@{@"remote":url,@"video":@NO} mutableCopy];
        if (motion) item[@"remoteLiveVideo"]=motion;
        if (preferred && ![preferred isEqual:advertised]) item[@"fallbackRemote"]=advertised;
        [result addObject:[item copy]];
        if (result.count==20) break;
    }
    return result.count ? result : nil;
}

static NSURL *CSSocialKuaishouVideo(NSDictionary *root, NSString *postID, NSArray<NSString *> *domains) {
    NSMutableArray *nodes=[NSMutableArray arrayWithObject:root];
    NSMutableArray<NSURL *> *candidates=[NSMutableArray array];
    for (NSUInteger index=0; index<nodes.count && index<512; index++) {
        id node=nodes[index];
        NSDictionary *object=CSSocialDictionary(node);
        if (object) {
            NSString *identity=CSSocialString(object[@"photoId"]);
            if (postID.length && identity.length && ![identity isEqualToString:postID]) continue;
            NSURL *url=CSSocialBestRepresentation(CSSocialArray(object[@"representation"]),domains,@[@"url",@"backupUrl"]);
            if (!url && identity.length) url=CSSocialFirstURL(object[@"playUrl"],domains) ?: CSSocialFirstURL(object[@"play_url"],domains);
            if (url) [candidates addObject:url];
            for (NSString *key in @[@"data",@"result",@"photo",@"photoInfo",@"video",@"manifest",@"adaptationSet",@"videoResource"]) {
                id child=object[key];
                if (CSSocialDictionary(child) || CSSocialArray(child)) [nodes addObject:child];
            }
        } else {
            NSArray *children=CSSocialArray(node);
            if (children.count) [nodes addObjectsFromArray:[children subarrayWithRange:NSMakeRange(0,MIN(children.count,64))]];
        }
    }
    return candidates.count==1 ? candidates.firstObject : nil;
}

static NSArray<NSDictionary *> *CSSocialKuaishouAtlas(NSDictionary *atlas, NSArray<NSString *> *domains) {
    NSString *host=nil;
    NSArray *servers=CSSocialArray(atlas[@"cdnList"]) ?: CSSocialArray(atlas[@"cdn"]);
    for (id server in servers) {
        NSString *candidate=CSSocialString(CSSocialDictionary(server)[@"cdn"]) ?: CSSocialString(server);
        if (CSSocialMatchesHost(candidate.lowercaseString,domains) &&
            [candidate rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:@"/:@?#"]].location==NSNotFound) {
            host=candidate;
            break;
        }
    }
    NSMutableArray<NSDictionary *> *items=[NSMutableArray array];
    NSMutableSet<NSURL *> *seen=[NSMutableSet set];
    for (id entry in CSSocialArray(atlas[@"list"])) {
        NSString *path=CSSocialString(entry);
        if (!path.length || path.length>4096) continue;
        NSURL *url=CSSocialURL(path,domains);
        if (!url && host && [path hasPrefix:@"/ufile/atlas/"] && ![path.pathComponents containsObject:@".."]) {
            NSURLComponents *parts=[NSURLComponents new];
            parts.scheme=@"https";
            parts.host=host;
            parts.path=path;
            url=CSSocialURL(parts.string,domains);
        }
        if (!url || [seen containsObject:url]) continue;
        [seen addObject:url];
        [items addObject:@{@"remote":url,@"video":@NO}];
        if (items.count==20) break;
    }
    return items.count ? items : nil;
}

static NSArray<NSDictionary *> *CSSocialKuaishouPageItems(NSDictionary *state, NSString *postID,
    NSArray<NSString *> *domains, BOOL *hasPostEnvelope) {
    if (!state || state.count>512) return nil;
    // The public page stores successful responses under dynamic keys. The
    // payload identifies the work. The keys can contain opaque share metadata.
    NSArray *envelopes=CSSocialDictionary(state[@"photo"]) ? @[state] : state.allValues;
    NSDictionary *selected=nil;
    for (id entry in envelopes) {
        NSDictionary *envelope=CSSocialDictionary(entry);
        NSDictionary *photo=CSSocialDictionary(envelope[@"photo"]);
        NSNumber *result=[envelope[@"result"] isKindOfClass:NSNumber.class] ? envelope[@"result"] : nil;
        if (!photo || !result) continue;
        *hasPostEnvelope=YES;
        if (![result isEqual:@1]) continue;
        id rawID=photo[@"photoId"];
        NSString *identity=CSSocialString(rawID) ?: ([rawID isKindOfClass:NSNumber.class] ? [rawID stringValue] : nil);
        if (!postID.length || !identity.length) continue;
        // Share routes use a 3x identifier while the response carries a
        // decimal ID. Require a single successful photo in that namespace.
        NSCharacterSet *nonDecimal=[NSCharacterSet characterSetWithCharactersInString:@"0123456789"].invertedSet;
        BOOL decimalIdentity=[identity rangeOfCharacterFromSet:nonDecimal].location==NSNotFound;
        if (![identity isEqualToString:postID] && !([postID hasPrefix:@"3x"] && decimalIdentity)) continue;
        if (selected) return nil;
        selected=envelope;
    }
    if (!selected) return nil;

    NSArray *images=CSSocialKuaishouAtlas(CSSocialDictionary(selected[@"atlas"]),domains);
    if (images.count) return images;
    NSDictionary *photo=CSSocialDictionary(selected[@"photo"]);
    NSDictionary *manifest=CSSocialDictionary(photo[@"manifest"]);
    NSMutableArray *variants=[NSMutableArray array];
    for (id entry in CSSocialArray(manifest[@"adaptationSet"])) {
        NSArray *representations=CSSocialArray(CSSocialDictionary(entry)[@"representation"]);
        if (representations.count>512-variants.count) return nil;
        if (representations.count) [variants addObjectsFromArray:representations];
    }
    NSURL *video=CSSocialBestRepresentation(variants,domains,@[@"url",@"backupUrl"]) ?:
        CSSocialFirstURL(photo[@"mainMvUrls"],domains) ?: CSSocialFirstURL(photo[@"playUrl"],domains) ?:
        CSSocialFirstURL(photo[@"play_url"],domains);
    return video ? @[@{@"remote":video,@"video":@YES}] : nil;
}

static NSURL *CSSocialOpenGraphVideo(NSString *html, NSArray<NSString *> *domains) {
    NSRegularExpression *pattern=[NSRegularExpression regularExpressionWithPattern:
        @"<meta\\b[^>]{0,8192}>" options:NSRegularExpressionCaseInsensitive error:nil];
    NSRegularExpression *property=[NSRegularExpression regularExpressionWithPattern:
        @"(?:property|name)\\s*=\\s*['\"]og:video(?::(?:url|secure_url))?['\"]"
        options:NSRegularExpressionCaseInsensitive error:nil];
    NSRegularExpression *content=[NSRegularExpression regularExpressionWithPattern:
        @"content\\s*=\\s*['\"]([^'\"]+)['\"]" options:NSRegularExpressionCaseInsensitive error:nil];
    for (NSTextCheckingResult *tag in [pattern matchesInString:html options:0 range:NSMakeRange(0,html.length)]) {
        NSString *meta=[html substringWithRange:tag.range];
        NSRange range=NSMakeRange(0,meta.length);
        if (![property firstMatchInString:meta options:0 range:range]) continue;
        NSTextCheckingResult *match=[content firstMatchInString:meta options:0 range:range];
        if (match.numberOfRanges<2) continue;
        NSString *url=[[meta substringWithRange:[match rangeAtIndex:1]] stringByReplacingOccurrencesOfString:@"&amp;" withString:@"&"];
        NSURL *video=CSSocialURL(url,domains);
        if (video) return video;
    }
    return nil;
}

NSArray<NSDictionary *> *CSVideoParseSocialItems(NSString *platform, NSData *page, NSURL *resolvedURL) {
    if (!page.length || page.length>8*1024*1024) return nil;
    NSString *html=[[NSString alloc] initWithData:page encoding:NSUTF8StringEncoding];
    if (!html.length) return nil;
    NSString *postID=CSSocialPostID(resolvedURL);
    if ([platform isEqualToString:@"xiaohongshu"]) {
        NSDictionary *state=CSSocialEmbeddedObject(page,html,@[@"window.__INITIAL_STATE__"]);
        return CSSocialXHSItems(state,postID);
    }
    if ([platform isEqualToString:@"kuaishou"]) {
        NSArray *domains=@[@"kwaicdn.com",@"kwimgs.com",@"yximgs.com",@"gifshow.com",@"ksapisrv.com"];
        NSDictionary *state=CSSocialEmbeddedObject(page,html,@[@"window.INIT_STATE",@"window.__INITIAL_STATE__",@"window.pageData"]);
        BOOL hasPostEnvelope=NO;
        NSArray *items=CSSocialKuaishouPageItems(state,postID,domains,&hasPostEnvelope);
        if (hasPostEnvelope) return items;
        NSURL *video=(state ? CSSocialKuaishouVideo(state,postID,domains) : nil) ?: CSSocialOpenGraphVideo(html,domains);
        if (video) return @[@{@"remote":video,@"video":@YES}];
    }
    return nil;
}
