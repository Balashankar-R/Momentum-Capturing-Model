//+------------------------------------------------------------------+
//|                                             RML_TickAnalyzer.mqh |
//|                                  Copyright 2026, Momentum Grid EA|
//+------------------------------------------------------------------+
#property copyright "Momentum Grid EA"
#property link      ""
#property strict

#include "RML_Settings.mqh"

class CTickAnalyzer {
private:
    double   tick_deltas[];
    int      buffer_size;
    int      current_index;
    bool     is_filled;
    double   last_price;

public:
    CTickAnalyzer() {
        buffer_size = 300;
        current_index = 0;
        is_filled = false;
        last_price = 0;
    }
    
    void Init(int size) {
        buffer_size = size;
        if(buffer_size <= 0) buffer_size = 300;
        ArrayResize(tick_deltas, buffer_size);
        ArrayInitialize(tick_deltas, 0);
        current_index = 0;
        is_filled = false;
        
        // Pre-fill using CopyTicks
        MqlTick ticks[];
        int copied = CopyTicks(_Symbol, ticks, COPY_TICKS_ALL, 0, buffer_size + 1);
        if(copied > 1) {
            last_price = ticks[0].bid;
            for(int i = 1; i < copied && i <= buffer_size; i++) {
                double price = ticks[i].bid;
                double delta = MathAbs(price - last_price);
                
                tick_deltas[current_index] = delta;
                current_index++;
                if(current_index >= buffer_size) {
                    current_index = 0;
                    is_filled = true;
                }
                last_price = price;
            }
        }
    }
    
    void OnTick(double current_price) {
        if(last_price == 0) {
            last_price = current_price;
            return;
        }
        
        double delta = MathAbs(current_price - last_price);
        tick_deltas[current_index] = delta;
        current_index++;
        
        if(current_index >= buffer_size) {
            current_index = 0;
            is_filled = true;
        }
        
        last_price = current_price;
    }
    
    double GetAverageNoise() {
        if(!is_filled && current_index == 0) return 0;
        
        int count = is_filled ? buffer_size : current_index;
        double sum = 0;
        for(int i = 0; i < count; i++) {
            sum += tick_deltas[i];
        }
        
        return sum / count;
    }
    
    bool IsReady() {
        return is_filled || current_index > 50; 
    }
};

CTickAnalyzer TickAnalyzer;
