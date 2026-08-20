import os
from pyspark.sql import SparkSession
from pyspark.sql.window import Window
from pyspark.sql.functions import col, lag, when, round

from config import POINT_VALUE

PROJECT_ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

def main():
    spark = SparkSession.builder \
        .appName("RMCL_Movement_Analysis") \
        .config("spark.driver.memory", "4g") \
        .getOrCreate()
        
    print("Spark Session initialized.")
    
    input_path = os.path.join(PROJECT_ROOT, "data/processed/xauusd_ticks")
    output_path = os.path.join(PROJECT_ROOT, "data/processed/xauusd_movement")
    
    df = spark.read.csv(input_path, header=True, inferSchema=True)
    
    # Calculate tick-by-tick movement
    windowSpec = Window.orderBy("timestamp")
    
    # Movement is the difference in midPrice from previous tick
    df_mov = df.withColumn("prev_midPrice", lag("midPrice", 1).over(windowSpec)) \
               .withColumn("price_change", col("midPrice") - col("prev_midPrice")) \
               .withColumn("movement_pts", round(col("price_change") / POINT_VALUE, 1))
               
    # Determine direction: 1 for UP, -1 for DOWN, 0 for FLAT
    df_mov = df_mov.withColumn("direction", 
                               when(col("price_change") > 0, 1)
                               .when(col("price_change") < 0, -1)
                               .otherwise(0))
                               
    df_final = df_mov.select(
        col("timestamp"),
        col("datetime"),
        col("bidPrice"),
        col("askPrice"),
        col("midPrice"),
        col("spread_points"),
        col("movement_pts"),
        col("direction")
    )
    
    print(f"Saving movement data to {output_path}...")
    df_final.coalesce(1).write.mode("overwrite").csv(output_path, header=True)
    
    print("Movement Analysis complete.")
    spark.stop()

if __name__ == "__main__":
    main()
