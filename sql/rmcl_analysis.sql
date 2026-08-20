-- ============================================================
-- RMCL PostgreSQL Schema + Analytics Views
-- ============================================================

CREATE TABLE IF NOT EXISTS tick_data (
    timestamp BIGINT PRIMARY KEY,
    datetime TIMESTAMP,
    bidPrice DECIMAL(10, 3),
    askPrice DECIMAL(10, 3),
    midPrice DECIMAL(10, 3),
    spread_points DECIMAL(10, 1),
    movement_pts DECIMAL(10, 1),
    direction SMALLINT
);

CREATE TABLE IF NOT EXISTS cycle_results (
    cycle_id INT PRIMARY KEY,
    start_time TIMESTAMP,
    end_time TIMESTAMP,
    cycle_type VARCHAR(20),
    d_distance_points DECIMAL(10, 1),
    oscillation_count INT,
    profit_loss DECIMAL(15, 2),
    max_drawdown DECIMAL(15, 2),
    buy_count INT,
    sell_count INT,
    net_direction SMALLINT
);

CREATE TABLE IF NOT EXISTS rmcl_analytics_summary (
    metric VARCHAR(50) PRIMARY KEY,
    value DECIMAL(20, 4),
    unit VARCHAR(20)
);

CREATE INDEX IF NOT EXISTS idx_tick_data_datetime ON tick_data(datetime);
CREATE INDEX IF NOT EXISTS idx_cycle_results_start_time ON cycle_results(start_time);
CREATE INDEX IF NOT EXISTS idx_cycle_results_end_time ON cycle_results(end_time);
CREATE INDEX IF NOT EXISTS idx_cycle_results_type ON cycle_results(cycle_type);
CREATE INDEX IF NOT EXISTS idx_cycle_results_oscillation ON cycle_results(oscillation_count);

-- Daily cycle performance for Power BI time-series
CREATE OR REPLACE VIEW v_daily_performance AS
SELECT
    DATE(end_time) AS trade_date,
    COUNT(*) AS completed_cycles,
    SUM(CASE WHEN cycle_type = 'RECOVERY' THEN 1 ELSE 0 END) AS recovery_cycles,
    SUM(CASE WHEN cycle_type = 'TREND' THEN 1 ELSE 0 END) AS trend_cycles,
    SUM(profit_loss) AS daily_profit,
    AVG(profit_loss) AS avg_profit_per_cycle,
    MAX(oscillation_count) AS max_oscillation
FROM cycle_results
GROUP BY DATE(end_time)
ORDER BY trade_date;

-- Oscillation probability distribution
CREATE OR REPLACE VIEW v_oscillation_stats AS
SELECT
    oscillation_count,
    COUNT(*) AS frequency,
    ROUND(COUNT(*)::DECIMAL / SUM(COUNT(*)) OVER (), 4) AS probability
FROM cycle_results
GROUP BY oscillation_count
ORDER BY oscillation_count;

-- Cycle type breakdown with trend direction
CREATE OR REPLACE VIEW v_cycle_type_breakdown AS
SELECT
    cycle_type,
    net_direction,
    COUNT(*) AS cycle_count,
    SUM(profit_loss) AS total_profit,
    AVG(profit_loss) AS avg_profit,
    AVG(d_distance_points) AS avg_d_points,
    AVG(oscillation_count) AS avg_oscillations
FROM cycle_results
GROUP BY cycle_type, net_direction
ORDER BY cycle_type, net_direction;

-- Movement statistics from tick data
CREATE OR REPLACE VIEW v_movement_stats AS
SELECT
    COUNT(*) AS total_ticks,
    ROUND(AVG(ABS(movement_pts))::NUMERIC, 2) AS avg_movement_pts,
    ROUND(MAX(ABS(movement_pts))::NUMERIC, 1) AS max_movement_pts,
    SUM(CASE WHEN ABS(movement_pts) >= 50 THEN 1 ELSE 0 END) AS large_moves_50pts,
    ROUND(
        SUM(CASE WHEN ABS(movement_pts) >= 50 THEN 1 ELSE 0 END)::DECIMAL / COUNT(*),
        4
    ) AS freq_large_moves_50pts,
    SUM(CASE WHEN ABS(movement_pts) >= 100 THEN 1 ELSE 0 END) AS large_moves_100pts,
    ROUND(
        SUM(CASE WHEN ABS(movement_pts) >= 100 THEN 1 ELSE 0 END)::DECIMAL / COUNT(*),
        4
    ) AS freq_large_moves_100pts
FROM tick_data
WHERE movement_pts IS NOT NULL;

-- KPI view for Power BI single-row dashboard header
CREATE OR REPLACE VIEW v_rmcl_kpis AS
SELECT
    (SELECT COUNT(*) FROM tick_data) AS total_ticks,
    (SELECT COUNT(*) FROM cycle_results) AS completed_cycles,
    (SELECT ROUND(
        SUM(CASE WHEN cycle_type = 'RECOVERY' THEN 1 ELSE 0 END)::DECIMAL
        / NULLIF(COUNT(*), 0), 4
    ) FROM cycle_results) AS recovery_pct,
    (SELECT SUM(CASE WHEN cycle_type = 'TREND' AND net_direction = 1 THEN 1 ELSE 0 END) FROM cycle_results) AS trend_buy,
    (SELECT SUM(CASE WHEN cycle_type = 'TREND' AND net_direction = -1 THEN 1 ELSE 0 END) FROM cycle_results) AS trend_sell,
    (SELECT ROUND(SUM(CASE WHEN oscillation_count >= 3 THEN 1 ELSE 0 END)::DECIMAL / NULLIF(COUNT(*), 0), 4) FROM cycle_results) AS p_o_ge_3,
    (SELECT ROUND(SUM(CASE WHEN oscillation_count = 4 THEN 1 ELSE 0 END)::DECIMAL / NULLIF(COUNT(*), 0), 4) FROM cycle_results) AS p_o_eq_4,
    (SELECT ROUND(SUM(CASE WHEN oscillation_count = 5 THEN 1 ELSE 0 END)::DECIMAL / NULLIF(COUNT(*), 0), 4) FROM cycle_results) AS p_o_eq_5,
    (SELECT ROUND(SUM(CASE WHEN oscillation_count = 6 THEN 1 ELSE 0 END)::DECIMAL / NULLIF(COUNT(*), 0), 4) FROM cycle_results) AS p_o_eq_6,
    (SELECT MAX(oscillation_count) FROM cycle_results) AS max_oscillation,
    (SELECT ROUND(SUM(profit_loss)::NUMERIC, 2) FROM cycle_results) AS total_profit;
