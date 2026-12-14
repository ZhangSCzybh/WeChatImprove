#import "CSWeatherForecast.h"
#include <math.h>

static NSDictionary *CSDict(id value) {
    return [value isKindOfClass:NSDictionary.class] ? value : nil;
}
static id CSAt(id values, NSUInteger index) {
    return [values isKindOfClass:NSArray.class] && index < [values count] ? values[index] : nil;
}
static NSString *CSText(id value) {
    return [value isKindOfClass:NSString.class] && [value length] ? value : nil;
}
static NSNumber *CSRounded(id value, double minimum, double maximum) {
    if (![value isKindOfClass:NSNumber.class] || CFGetTypeID((__bridge CFTypeRef)value) == CFBooleanGetTypeID()) return nil;
    double n = [value doubleValue];
    return n >= minimum && n <= maximum ? @(lround(n)) : nil;
}
static NSNumber *CSTemperature(id value) {
    return CSRounded(value, -110, 75);
}

// Map both providers to the same weather condition and SF Symbol.
static NSDictionary *CSSky(id code, id day) {
    NSString *key = CSText(code);
    NSNumber *wmo = CSRounded(code, 0, 99);
    if (wmo) {
        BOOL night = [CSRounded(day, 0, 1) isEqual:@0];
        switch (wmo.integerValue) {
            case 0: key = night ? @"CLEAR_NIGHT" : @"CLEAR_DAY"; break;
            case 1: case 2: key = night ? @"PARTLY_CLOUDY_NIGHT" : @"PARTLY_CLOUDY_DAY"; break;
            case 3: key = @"CLOUDY"; break;
            case 45: case 48: key = @"FOG"; break;
            case 51: case 53: case 55: case 61: case 80: key = @"LIGHT_RAIN"; break;
            case 56: case 57: case 66: case 67: key = @"FREEZING_RAIN"; break;
            case 63: case 81: key = @"MODERATE_RAIN"; break;
            case 65: case 82: key = @"HEAVY_RAIN"; break;
            case 71: case 77: case 85: key = @"LIGHT_SNOW"; break;
            case 73: key = @"MODERATE_SNOW"; break;
            case 75: case 86: key = @"HEAVY_SNOW"; break;
            case 95: case 96: case 99: key = @"THUNDER_SHOWER"; break;
        }
    }
    static NSDictionary *symbols;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        symbols = @{
            @"CLEAR_DAY": @[@"晴", @"sun.max.fill"], @"CLEAR_NIGHT": @[@"晴", @"moon.stars.fill"],
            @"PARTLY_CLOUDY_DAY": @[@"多云", @"cloud.sun.fill"], @"PARTLY_CLOUDY_NIGHT": @[@"多云", @"cloud.moon.fill"],
            @"CLOUDY": @[@"阴", @"cloud.fill"], @"FOG": @[@"雾", @"cloud.fog.fill"],
            @"LIGHT_HAZE": @[@"轻霾", @"sun.haze.fill"], @"MODERATE_HAZE": @[@"中霾", @"sun.haze.fill"],
            @"HEAVY_HAZE": @[@"重霾", @"sun.haze.fill"], @"DUST": @[@"浮尘", @"sun.dust.fill"],
            @"SAND": @[@"沙尘", @"sun.dust.fill"], @"WIND": @[@"大风", @"wind"],
            @"LIGHT_RAIN": @[@"小雨", @"cloud.drizzle.fill"], @"MODERATE_RAIN": @[@"中雨", @"cloud.rain.fill"],
            @"HEAVY_RAIN": @[@"大雨", @"cloud.heavyrain.fill"], @"STORM_RAIN": @[@"暴雨", @"cloud.heavyrain.fill"],
            @"FREEZING_RAIN": @[@"冻雨", @"cloud.sleet.fill"], @"THUNDER_SHOWER": @[@"雷阵雨", @"cloud.bolt.rain.fill"],
            @"LIGHT_SNOW": @[@"小雪", @"cloud.snow.fill"], @"MODERATE_SNOW": @[@"中雪", @"cloud.snow.fill"],
            @"HEAVY_SNOW": @[@"大雪", @"snowflake"], @"STORM_SNOW": @[@"暴雪", @"snowflake"]
        };
    });
    NSArray *pair = symbols[key ?: @""];
    return pair ? @{@"condition":pair[0], @"symbol":pair[1]} : @{};
}

// Provider timestamps are local to the forecast location, which may differ from the device.
static NSString *CSWeekday(NSString *iso) {
    if (iso.length < 10) return nil;
    NSISO8601DateFormatter *format = [NSISO8601DateFormatter new];
    format.formatOptions = NSISO8601DateFormatWithFullDate;
    NSDate *date = [format dateFromString:[iso substringToIndex:10]];
    if (!date) return nil;
    NSCalendar *calendar = [[NSCalendar alloc] initWithCalendarIdentifier:NSCalendarIdentifierGregorian];
    calendar.timeZone = [NSTimeZone timeZoneForSecondsFromGMT:0];
    NSInteger day = [calendar component:NSCalendarUnitWeekday fromDate:date];
    return @[@"周日", @"周一", @"周二", @"周三", @"周四", @"周五", @"周六"][day-1];
}

static NSString *CSHourLabel(NSString *iso) {
    if (iso.length < 13 || [iso characterAtIndex:10] != 'T') return nil;
    NSInteger a = [iso characterAtIndex:11]-'0', b = [iso characterAtIndex:12]-'0';
    if (a < 0 || a > 2 || b < 0 || b > 9 || a*10+b >= 24) return nil;
    return [NSString stringWithFormat:@"%ld时", (long)(a*10+b)];
}

static NSDictionary *CSForecastData(NSDictionary *payload, BOOL caiyun, NSNumber *usAQI, BOOL air) {
    NSDictionary *root = caiyun ? CSDict(payload[@"result"]) : payload;
    NSDictionary *now = CSDict(root[caiyun ? @"realtime" : @"current"]);
    NSNumber *temp = CSTemperature(now[caiyun ? @"temperature" : @"temperature_2m"]);
    if (!temp) return nil;
    NSMutableDictionary *output = [CSSky(now[caiyun ? @"skycon" : @"weather_code"], now[@"is_day"]) mutableCopy];
    output[@"provider"] = caiyun ? @"彩云天气" : @"Open-Meteo";
    output[@"temp"] = temp;
    if (caiyun) {
        output[@"alert"] = CSText(CSDict(CSAt(CSDict(root[@"alert"])[@"content"], 0))[@"title"]);
        output[@"summary"] = CSText(root[@"forecast_keypoint"]) ?: CSText(CSDict(root[@"minutely"])[@"description"]);
    }
    if (air && caiyun) {
        NSDictionary *quality = CSDict(now[@"air_quality"]);
        NSNumber *index = CSRounded(CSDict(quality[@"aqi"])[@"chn"], 0, 1000);
        NSString *level = CSText(CSDict(quality[@"description"])[@"chn"]);
        if (index) output[@"air"] = [NSString stringWithFormat:@"%@ %@", level ?: @"AQI", index];
    } else if (air && CSRounded(usAQI, 0, 1000)) {
        output[@"air"] = [NSString stringWithFormat:@"US %@", CSRounded(usAQI, 0, 1000)];
    }

    NSMutableArray *days = [NSMutableArray array];
    NSDictionary *daily = CSDict(root[@"daily"]);
    for (NSUInteger i = 0; i <= 3; i++) {
        NSDictionary *range = CSDict(CSAt(daily[@"temperature"], i));
        NSNumber *lo = CSTemperature(caiyun ? range[@"min"] : CSAt(daily[@"temperature_2m_min"], i));
        NSNumber *hi = CSTemperature(caiyun ? range[@"max"] : CSAt(daily[@"temperature_2m_max"], i));
        if (!lo || !hi || lo.integerValue > hi.integerValue) continue;
        if (!i) {
            output[@"low"] = lo;
            output[@"high"] = hi;
            continue;
        }
        NSString *name = CSWeekday(CSText(caiyun ? range[@"date"] : CSAt(daily[@"time"], i)));
        if (!name) continue;
        id code = caiyun ? CSDict(CSAt(daily[@"skycon"], i))[@"value"] : CSAt(daily[@"weather_code"], i);
        NSMutableDictionary *day = [CSSky(code, nil) mutableCopy];
        [day addEntriesFromDictionary:@{@"day":name, @"low":lo, @"high":hi}];
        [days addObject:day.copy];
    }
    output[@"days"] = days.copy;

    NSDictionary *hourly = CSDict(root[@"hourly"]);
    NSMutableArray *hours = [NSMutableArray array];
    NSMutableDictionary *first = [@{@"time":@"现在", @"temp":temp} mutableCopy];
    first[@"symbol"] = output[@"symbol"];
    [hours addObject:first.copy];
    // Open-Meteo starts at local midnight. Caiyun starts at the current hour.
    NSString *current = CSText(now[@"time"]);
    NSUInteger start = 0;
    if (!caiyun) {
        NSArray *timeline = hourly[@"time"];
        start = NSNotFound;
        if (current.length >= 13 && [timeline isKindOfClass:NSArray.class]) {
            NSString *prefix = [current substringToIndex:13];
            for (NSUInteger i=0; i<timeline.count; i++) {
                if ([CSText(timeline[i]) hasPrefix:prefix]) { start = i; break; }
            }
        }
    }
    NSNumber *peak;
    for (NSUInteger offset = 1; start != NSNotFound && offset <= 12; offset++) {
        NSUInteger i = start + offset;
        NSNumber *probability = CSRounded(CSAt(hourly[@"precipitation_probability"], i), 0, 100);
        if (probability && (!peak || probability.integerValue > peak.integerValue)) peak = probability;
        if (offset % 2 || offset > 10) continue;
        NSDictionary *point = CSDict(CSAt(hourly[@"temperature"], i));
        NSString *time = CSHourLabel(CSText(caiyun ? point[@"datetime"] : CSAt(hourly[@"time"], i)));
        NSNumber *degree = CSTemperature(caiyun ? point[@"value"] : CSAt(hourly[@"temperature_2m"], i));
        if (!degree || !time) continue;
        id code = caiyun ? CSDict(CSAt(hourly[@"skycon"], i))[@"value"] : CSAt(hourly[@"weather_code"], i);
        NSMutableDictionary *hour = [CSSky(code, CSAt(hourly[@"is_day"], i)) mutableCopy];
        [hour addEntriesFromDictionary:@{@"time":time, @"temp":degree}];
        [hours addObject:hour.copy];
    }
    if (!caiyun && peak) output[@"summary"] = [NSString stringWithFormat:@"未来 12 小时降水概率最高 %@%%", peak];
    output[@"hours"] = hours.copy;
    return output.copy;
}

static void CSWeatherRequest(NSURLSession *session, NSString *url, void (^completion)(NSDictionary *)) {
    [[session dataTaskWithURL:[NSURL URLWithString:url] completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        NSDictionary *json = nil;
        if (!error && [(NSHTTPURLResponse *)response statusCode] == 200 && data.length && data.length <= 1024 * 1024) {
            json = CSDict([NSJSONSerialization JSONObjectWithData:data options:0 error:nil]);
        }
        completion(json);
    }] resume];
}

@implementation CSWeatherForecast
+ (void)fetchLatitude:(double)latitude longitude:(double)longitude token:(NSString *)token
           includeAir:(BOOL)air completion:(void (^)(NSDictionary *))completion {
    token = [token stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    BOOL caiyun = token.length > 0;
    NSCharacterSet *allowed = [NSCharacterSet characterSetWithCharactersInString:@"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_-"];
    if (!isfinite(latitude) || !isfinite(longitude) || fabs(latitude) > 90 || fabs(longitude) > 180 ||
        (caiyun && (token.length > 256 || [token rangeOfCharacterFromSet:allowed.invertedSet].location != NSNotFound))) {
        dispatch_async(dispatch_get_main_queue(), ^{ completion(nil); });
        return;
    }
    NSString *geo = [NSString stringWithFormat:@"latitude=%.2f&longitude=%.2f", latitude, longitude];
    NSString *url = caiyun ?
        [NSString stringWithFormat:@"https://api.caiyunapp.com/v2.6/%@/%.2f,%.2f/weather.json?alert=true&dailysteps=4&hourlysteps=12&lang=zh_CN", token, longitude, latitude] :
        [NSString stringWithFormat:@"https://api.open-meteo.com/v1/forecast?%@&timezone=auto&forecast_days=4"
                                    "&current=temperature_2m,weather_code,is_day&hourly=temperature_2m,weather_code,is_day,precipitation_probability"
                                    "&daily=temperature_2m_min,temperature_2m_max,weather_code", geo];
    NSURLSessionConfiguration *config = NSURLSessionConfiguration.ephemeralSessionConfiguration;
    config.HTTPShouldSetCookies = NO;
    config.URLCache = nil;
    config.timeoutIntervalForRequest = 8;
    config.timeoutIntervalForResource = 12;
    NSURLSession *session = [NSURLSession sessionWithConfiguration:config];
    dispatch_group_t group = dispatch_group_create();
    __block NSDictionary *response;
    __block NSNumber *index;
    dispatch_group_enter(group);
    CSWeatherRequest(session, url, ^(NSDictionary *json) {
        response = json;
        dispatch_group_leave(group);
    });
    if (!caiyun && air) {
        dispatch_group_enter(group);
        NSString *airURL = [NSString stringWithFormat:@"https://air-quality-api.open-meteo.com/v1/air-quality?%@&current=us_aqi", geo];
        CSWeatherRequest(session, airURL, ^(NSDictionary *json) {
            index = CSDict(json[@"current"])[@"us_aqi"];
            dispatch_group_leave(group);
        });
    }
    [session finishTasksAndInvalidate];
    dispatch_group_notify(group, dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        NSDictionary *forecast = CSForecastData(response, caiyun, index, air);
        dispatch_async(dispatch_get_main_queue(), ^{ completion(forecast); });
    });
}
@end
