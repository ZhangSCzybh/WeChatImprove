#import "../Controllers/CSWeatherForecast.m"
#include <assert.h>

static void CheckOpenMeteo(void) {
    NSMutableArray *time = [NSMutableArray array], *temps = [NSMutableArray array];
    NSMutableArray *codes = [NSMutableArray array], *rain = [NSMutableArray array], *light = [NSMutableArray array];
    // A UTC+8 city at 16:15. Picking from index zero would give midnight weather.
    for (int i=0; i<29; i++) {
        [time addObject:[NSString stringWithFormat:@"2026-12-%02dT%02d:00", 13+i/24, i%24]];
        [temps addObject:@(28-i)]; [codes addObject:@0]; [light addObject:@0];
        [rain addObject:i < 16 ? @95 : i == 21 ? @67 : @0];
    }
    NSDictionary *fixture = @{
        @"current":@{@"time":@"2026-12-13T16:15", @"temperature_2m":@11.8, @"weather_code":@61, @"is_day":@1},
        @"hourly":@{@"time":time, @"temperature_2m":temps, @"weather_code":codes, @"is_day":light, @"precipitation_probability":rain},
        @"daily":@{@"time":@[@"2026-12-13", @"2026-12-14", @"2026-12-15", @"2026-12-16"],
                   @"temperature_2m_min":@[@10, @7, @5, @(-4.6)], @"temperature_2m_max":@[@12, @10, @7, @6],
                   @"weather_code":@[@61, @63, @3, @75]}
    };
    NSDictionary *forecast = CSForecastData(fixture, NO, @34.8, YES);
    assert([forecast[@"temp"] isEqual:@12] && [forecast[@"condition"] isEqual:@"小雨"]);
    assert([forecast[@"air"] isEqual:@"US 35"] && [forecast[@"summary"] containsString:@"67%"]);
    assert(!forecast[@"alert"] && !CSForecastData(fixture, NO, @34.8, NO)[@"air"]);
    NSArray *hours = forecast[@"hours"], *days = forecast[@"days"];
    assert(hours.count == 6 && [hours[0][@"time"] isEqual:@"现在"] && [hours[1][@"time"] isEqual:@"18时"]);
    assert([hours[1][@"symbol"] isEqual:@"moon.stars.fill"] && [hours[1][@"temp"] isEqual:@10]);
    assert([hours[4][@"time"] isEqual:@"0时"] && [hours[5][@"time"] isEqual:@"2时"]);
    assert(days.count == 3 && [days[0][@"day"] isEqual:@"周一"] && [days[2][@"day"] isEqual:@"周三"]);
    assert([days[2][@"low"] isEqual:@(-5)] && [days[2][@"condition"] isEqual:@"大雪"]);
}

static void CheckCaiyun(void) {
    NSDictionary *fixture = @{@"result":@{
        @"realtime":@{@"temperature":@0, @"skycon":@"PARTLY_CLOUDY_NIGHT",
                      @"air_quality":@{@"aqi":@{@"chn":@14}, @"description":@{@"chn":@"优"}}},
        @"alert":@{@"content":@[@{@"title":@"大风黄色预警"}]}, @"forecast_keypoint":@"雨渐停",
        @"hourly":@{@"temperature":@[@{}, NSNull.null, @{@"datetime":@"2026-12-14T01:00+08:00", @"value":@(-1)}],
                    @"skycon":@[@{}, @{}, @{@"value":@"CLEAR_NIGHT"}]},
        @"daily":@{@"temperature":@[@{@"min":@(-2), @"max":@1}, @{@"date":@"2026-12-14T00:00+08:00", @"min":@(-3), @"max":@1}],
                   @"skycon":@[@{}, @{@"value":@"LIGHT_SNOW"}]}
    }};
    NSDictionary *forecast = CSForecastData(fixture, YES, nil, YES);
    assert([forecast[@"temp"] isEqual:@0] && [forecast[@"symbol"] isEqual:@"cloud.moon.fill"]);
    assert([forecast[@"air"] isEqual:@"优 14"] && [forecast[@"summary"] isEqual:@"雨渐停"]);
    assert([forecast[@"alert"] isEqual:@"大风黄色预警"] && !CSForecastData(fixture, YES, nil, NO)[@"air"]);
    assert([forecast[@"hours"][1][@"time"] isEqual:@"1时"] && [forecast[@"hours"][1][@"temp"] isEqual:@(-1)]);
    assert([forecast[@"days"][0][@"condition"] isEqual:@"小雪"] && [forecast[@"days"][0][@"day"] isEqual:@"周一"]);
}

int main(void) {
    @autoreleasepool {
        CheckOpenMeteo();
        CheckCaiyun();
        assert(!CSForecastData(@{@"current":@{@"temperature_2m":@YES}}, NO, nil, NO));
        assert(!CSForecastData(@{@"result":NSNull.null}, YES, nil, NO));
        NSDictionary *partial = @{@"current":@{@"temperature_2m":@2, @"weather_code":NSNull.null},
                                  @"daily":NSNull.null, @"hourly":@{@"time":NSNull.null}};
        NSDictionary *result = CSForecastData(partial, NO, nil, YES);
        assert([result[@"temp"] isEqual:@2] && !result[@"symbol"] && !result[@"air"]);
        assert([result[@"days"] count] == 0 && [result[@"hours"] count] == 1);
        puts("Weather forecast fixtures passed");
    }
    return 0;
}
