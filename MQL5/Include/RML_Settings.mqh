//+------------------------------------------------------------------+
//|                                                 RML_Settings.mqh |
//|                                  Copyright 2026, Momentum Grid EA|
//+------------------------------------------------------------------+
#property copyright "Momentum Grid EA"
#property link      ""
#property strict

// Input parameters
input double InpLotSize = 0.01;
input int InpMagicNumber = 123456;
input int InpMinD = 80;
input int InpMaxD = 180;
input int InpMaxSpread = 25;
input int InpTickSampleSize = 300;
input int InpATRPeriod = 14;
input double InpSpreadMultiplier = 10.0;
input double InpNoiseMultiplier = 3.5;
input double InpATRMultiplier = 0.45;
input int InpMaxOscillation = 4;
input int InpTrailingStep = 10;
input string InpOrderComment = "RML_v2";

input bool InpEnableTimeFilter = true;
input int InpTradingStartHour = 1; // e.g. 1 AM broker time
input int InpTradingEndHour = 20; // 4 hours before rollover (assuming 24:00 is 5PM EST)

input bool InpScalpingMode = true; // Use Hard Take Profit instead of Virtual Trailing Stop
input double InpScalpTargetPips = 5.0; // Scalping target in pips (50 points)

struct SGlobalSettings {
    double            lot_size;
    int               magic_number;
    string            order_comment;
    int               max_oscillation;
    int               max_spread;
    double            trailing_step;
    bool              enable_time_filter;
    int               start_hour;
    int               end_hour;
    bool              scalping_mode;
    double            scalp_target_points;
};

SGlobalSettings GlobalSettings;

void InitializeSettings() {
    GlobalSettings.lot_size = InpLotSize;
    GlobalSettings.magic_number = InpMagicNumber;
    GlobalSettings.order_comment = InpOrderComment;
    GlobalSettings.max_oscillation = InpMaxOscillation;
    GlobalSettings.max_spread = InpMaxSpread;
    GlobalSettings.trailing_step = InpTrailingStep * _Point;
    GlobalSettings.enable_time_filter = InpEnableTimeFilter;
    GlobalSettings.start_hour = InpTradingStartHour;
    GlobalSettings.end_hour = InpTradingEndHour;
    GlobalSettings.scalping_mode = InpScalpingMode;
    GlobalSettings.scalp_target_points = InpScalpTargetPips * 10.0 * _Point;
}
