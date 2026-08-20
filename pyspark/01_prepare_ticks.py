import os
from pyspark.sql import SparkSession
from pyspark.sql.functions import col, from_unixtime, round

from config import POINT_VALUE

PROJECT_ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

def main():
    spark = SparkSession.builder \
        .appName("RMCL_Prepare_Ticks") \
        .config("spark.driver.memory", "4g") \
        .getOrCreate()
        
    print("Spark Session initialized.")
    
    input_path = os.path.join(PROJECT_ROOT, "data/raw/xauusd-tick-2026-07-01-2026-07-14.csv")
    output_path = os.path.join(PROJECT_ROOT, "data/processed/xauusd_ticks")
    
    # Read raw CSV
    df = spark.read.csv(input_path, header=True, inferSchema=True)
    
    print(f"Loaded {df.count()} rows from {input_path}")
    
    # The timestamp is in milliseconds (e.g. 1782864000330)
    # 1. Convert timestamp to standard timestamp
    # 2. Calculate midPrice
    # 3. Calculate spread in points (XAUUSD 3-digit broker: point = 0.001)
    
    df_processed = df.withColumn("timestamp_sec", col("timestamp") / 1000.0) \
                     .withColumn("datetime", from_unixtime("timestamp_sec")) \
                     .withColumn("midPrice", round((col("askPrice") + col("bidPrice")) / 2.0, 3)) \
                     .withColumn("spread_points", round((col("askPrice") - col("bidPrice")) / POINT_VALUE, 1))
                     
    # Select final columns and order
    df_final = df_processed.select(
        col("timestamp"),
        col("datetime"),
        col("bidPrice"),
        col("askPrice"),
        col("midPrice"),
        col("spread_points")
    ).orderBy("timestamp")
    
    # Save as CSV with header
    print(f"Saving processed data to {output_path}...")
    df_final.coalesce(1).write.mode("overwrite").csv(output_path, header=True)
    
    print("Processing complete.")
    spark.stop()

if __name__ == "__main__":
    main()
