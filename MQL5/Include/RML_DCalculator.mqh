//+------------------------------------------------------------------+
//|                                              RML_DCalculator.mqh |
//|                                  Copyright 2026, Momentum Grid EA|
//+------------------------------------------------------------------+
#property copyright "Momentum Grid EA"
#property link      ""
#property strict

#include "RML_Settings.mqh"
#include "RML_TickAnalyzer.mqh"

class CDCalculator {
private:
    int atr_handle;
    
public:
    CDCalculator() {
        atr_handle = INVALID_HANDLE;
    }
    
    void Init() {
        atr_handle = iATR(_Symbol, PERIOD_M1, GlobalSettings.atr_period);
        if(atr_handle == INVALID_HANDLE) {
            Print("Error initializing ATR indicator: ", GetLastError());
        }
    }
    
    void Deinit() {
        if(atr_handle != INVALID_HANDLE) {
            IndicatorRelease(atr_handle);
        }
    }
    
    int CalculateD(double current_spread_points) {
        // 1. Spread Component
        double d_spread = GlobalSettings.spread_multiplier * current_spread_points;
        
        // 2. Tick Noise Component
        double average_noise = TickAnalyzer.GetAverageNoise() / _Point; // Convert to points
        double d_noise = GlobalSettings.noise_multiplier * average_noise * MathSqrt((double)GlobalSettings.tick_sample_size);
        
        // 3. Volatility Component (ATR)
        double d_vol = 0;
        double atr_values[1];
        if(atr_handle != INVALID_HANDLE && CopyBuffer(atr_handle, 0, 0, 1, atr_values) > 0) {
            double atr_points = atr_values[0] / _Point;
            d_vol = GlobalSettings.atr_multiplier * atr_points;
        }
        
        // 4. Minimum Component
        double d_min = (double)GlobalSettings.min_d;
        
        // Final D
        double final_d = MathMax(d_spread, MathMax(d_noise, MathMax(d_vol, d_min)));
        
        int d_points = (int)MathRound(final_d);
        
        return d_points;
    }
    
    bool IsValidD(int d_points) {
        if(d_points < GlobalSettings.min_d || d_points > GlobalSettings.max_d) {
            return false;
        }
        return true;
    }
};

CDCalculator DCalculator;
