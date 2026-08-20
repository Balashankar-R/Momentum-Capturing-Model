//+------------------------------------------------------------------+
//|                                               RML_RiskEngine.mqh |
//|                                  Copyright 2026, Momentum Grid EA|
//+------------------------------------------------------------------+
#property copyright "Momentum Grid EA"
#property link      ""
#property strict

#include "RML_Settings.mqh"
#include "RML_Logger.mqh"

class CRiskEngine {
private:
    double tick_buffer[];
    int tick_count;
    int atr_handle;

public:
    CRiskEngine() {
        tick_count = 0;
        ArrayResize(tick_buffer, InpTickSampleSize);
        ArrayInitialize(tick_buffer, 0);
        
        atr_handle = iATR(_Symbol, PERIOD_M1, InpATRPeriod);
        if(atr_handle == INVALID_HANDLE) {
            Print("Error creating ATR indicator");
        }
    }
    
    void UpdateTick(double bid) {
        if(tick_count == 0) {
            tick_buffer[0] = bid;
            tick_count++;
            return;
        }
        
        // Shift buffer
        for(int i = InpTickSampleSize - 1; i > 0; i--) {
            tick_buffer[i] = tick_buffer[i-1];
        }
        tick_buffer[0] = bid;
        
        if(tick_count < InpTickSampleSize) {
            tick_count++;
        }
    }
    
    double CalculateD() {
        // 1. Spread Component
        double spread_points = (double)SymbolInfoInteger(_Symbol, SYMBOL_SPREAD);
        double d_spread = InpSpreadMultiplier * spread_points * _Point;
        
        // 2. Noise Component
        double total_diff = 0;
        int valid_ticks = 0;
        for(int i = 0; i < tick_count - 1; i++) {
            if(tick_buffer[i] > 0 && tick_buffer[i+1] > 0) {
                total_diff += MathAbs(tick_buffer[i] - tick_buffer[i+1]);
                valid_ticks++;
            }
        }
        
        double avg_noise = 0;
        double d_noise = 0;
        if(valid_ticks > 0) {
            avg_noise = total_diff / valid_ticks;
            d_noise = InpNoiseMultiplier * avg_noise * MathSqrt(valid_ticks);
        }
        
        // 3. Volatility Component (ATR)
        double d_volatility = 0;
        if(atr_handle != INVALID_HANDLE) {
            double atr_val[1];
            if(CopyBuffer(atr_handle, 0, 0, 1, atr_val) > 0) {
                d_volatility = InpATRMultiplier * atr_val[0];
            }
        }
        
        // 4. Minimum Component
        double d_min = InpMinD * _Point;
        
        // Final D
        double d = MathMax(d_spread, MathMax(d_noise, MathMax(d_volatility, d_min)));
        
        // Max limit (Soft Cap)
        if(d > InpMaxD * _Point) {
            // Do not strictly cap D if the market is extremely volatile.
            // A rigid small grid during high volatility causes fatal O-8 ping-pong chop.
            double excess = d - (InpMaxD * _Point);
            d = (InpMaxD * _Point) + (excess * 0.5); // Allow 50% of the true excess volatility
            
            // Absolutely ensure D is at least 2x the spread to prevent instant stop-out loops
            double min_safe_d = spread_points * 2.0 * _Point;
            d = MathMax(d, min_safe_d);
        }
        
        return d;
    }
};

CRiskEngine RiskEngine;
