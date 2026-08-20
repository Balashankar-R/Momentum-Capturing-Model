//+------------------------------------------------------------------+
//|                                               RML_Statistics.mqh |
//|                                  Copyright 2026, Momentum Grid EA|
//+------------------------------------------------------------------+
#property copyright "Momentum Grid EA"
#property link      ""
#property strict

class CStatistics {
public:
    int total_cycles;
    int trend_cycles;
    int recovery_cycles;
    int max_oscillation_reached;
    
    CStatistics() {
        total_cycles = 0;
        trend_cycles = 0;
        recovery_cycles = 0;
        max_oscillation_reached = 0;
    }
    
    void LogCycleEnd(int oscillation) {
        total_cycles++;
        if(oscillation == 0) {
            trend_cycles++;
        } else {
            recovery_cycles++;
            if(oscillation > max_oscillation_reached) {
                max_oscillation_reached = oscillation;
            }
        }
    }
};

CStatistics StatisticsManager;
