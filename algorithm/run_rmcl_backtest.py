import pandas as pd
from datetime import datetime
import os
import glob
from rmcl_config import *
from rmcl_simulator import RMCLSimulator

def main():
    print("Starting RMCL Backtest Simulation...")
    
    # According to the resume plan, we run the simulation on the RAW dataset (Step 3),
    # before PySpark processes it for big data analytics (Step 5).
    project_root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    data_file = os.path.join(project_root, RAW_DATA_FILE)
    results_file = os.path.join(project_root, "data/output/cycle_results.csv")
    
    if not os.path.exists(data_file):
        print(f"Raw data file {data_file} not found.")
        return
        
    print(f"Loading raw data from {data_file}")
    
    # Read CSV
    df = pd.read_csv(data_file)
    print(f"Loaded {len(df)} ticks.")
    
    # Initialize simulator
    sim = RMCLSimulator()
    
    # Simulate tick by tick
    print("Running simulation...")
    
    for row in df.itertuples():
        # Raw CSV has: timestamp (ms), askPrice, bidPrice
        # Convert ms timestamp to datetime
        dt = pd.to_datetime(row.timestamp, unit='ms')
        bid = float(row.bidPrice)
        ask = float(row.askPrice)
        
        # Calculate spread on the fly (since we aren't using PySpark processed data yet)
        spread_points = round((ask - bid) / POINT_VALUE, 1)
        
        sim.process_tick(dt, bid, ask, spread_points)
        
        idx = row.Index
        if idx > 0 and idx % 200000 == 0:
            print(f"Processed {idx} ticks. Completed cycles: {len(sim.completed_cycles)}. Current balance: ${sim.balance:.2f}")
            
    # Wrap up last cycle if open
    if sim.current_cycle is not None:
        c = sim.current_cycle
        bid, ask, _ = sim._simulated_quotes(float(df.iloc[-1]['bidPrice']))
        c.profit_loss = sim._basket_pnl(c, bid, ask)
        c.end_time = pd.to_datetime(df.iloc[-1]['timestamp'], unit='ms')
        sim.completed_cycles.append(c)
        sim.balance += c.profit_loss
        
    print(f"Simulation complete. Final balance: ${sim.balance:.2f}")
    print(f"Total cycles completed: {len(sim.completed_cycles)}")
    
    # Save cycle results to CSV
    os.makedirs(os.path.dirname(results_file), exist_ok=True)
    
    results = []
    for c in sim.completed_cycles:
        results.append({
            'cycle_id': c.cycle_id,
            'start_time': c.start_time,
            'end_time': c.end_time,
            'cycle_type': c.cycle_type,
            'd_distance_points': round(c.d_distance / POINT_VALUE, 1),
            'oscillation_count': c.oscillation_count,
            'profit_loss': round(c.profit_loss, 2),
            'max_drawdown': round(c.max_drawdown, 2),
            'buy_count': c.buy_count,
            'sell_count': c.sell_count,
            'net_direction': 1 if c.buy_count > c.sell_count else -1
        })
        
    df_res = pd.DataFrame(results)
    df_res.to_csv(results_file, index=False)
    print(f"Saved cycle results to {results_file}")

if __name__ == "__main__":
    main()
