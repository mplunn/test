-- ============================================================
-- Position Reporting Tool - Reports
-- ============================================================

-- ---------------------------------------------------------
-- Report 1: Fund Summary
-- Total portfolio value per fund with position count
-- ---------------------------------------------------------
SELECT
    FundCode,
    PortfolioCurrency                                   AS BaseCurrency,
    COUNT(*)                                            AS PositionCount,
    SUM(TotalAmountPortfolioCcy)                        AS TotalValuePortfolioCcy,
    MIN(TotalAmountPortfolioCcy)                        AS MinPosition,
    MAX(TotalAmountPortfolioCcy)                        AS MaxPosition,
    AVG(TotalAmountPortfolioCcy)                        AS AvgPosition
FROM dbo.Position
GROUP BY FundCode, PortfolioCurrency
ORDER BY FundCode;
GO

-- ---------------------------------------------------------
-- Report 2: Currency Exposure per Fund
-- Breakdown of how much each fund holds in each instrument
-- currency (expressed in portfolio currency)
-- ---------------------------------------------------------
SELECT
    FundCode,
    PortfolioCurrency                                   AS BaseCurrency,
    InstrumentCurrency,
    COUNT(*)                                            AS PositionCount,
    SUM(TotalAmountPortfolioCcy)                        AS ExposurePortfolioCcy,
    SUM(TotalAmountInstrumentCcy)                       AS ExposureInstrumentCcy,
    CAST(
        100.0 * SUM(TotalAmountPortfolioCcy)
        / SUM(SUM(TotalAmountPortfolioCcy)) OVER (PARTITION BY FundCode)
    AS DECIMAL(5,2))                                    AS PctOfFund
FROM dbo.Position
GROUP BY FundCode, PortfolioCurrency, InstrumentCurrency
ORDER BY FundCode, ExposurePortfolioCcy DESC;
GO

-- ---------------------------------------------------------
-- Report 3: Cross-Fund Instrument Holdings
-- See which funds hold the same instrument (with name & ISIN)
-- ---------------------------------------------------------
SELECT
    p.InstrumentId,
    i.InstrumentName,
    i.ISIN,
    STRING_AGG(p.FundCode, ', ')                        AS HeldByFunds,
    COUNT(DISTINCT p.FundCode)                          AS FundCount,
    SUM(p.TotalAmountInstrumentCcy)                     AS TotalInstrumentCcy,
    p.InstrumentCurrency
FROM dbo.Position p
INNER JOIN dbo.Instrument i ON i.InstrumentId = p.InstrumentId
GROUP BY p.InstrumentId, i.InstrumentName, i.ISIN, p.InstrumentCurrency
HAVING COUNT(DISTINCT p.FundCode) > 1
ORDER BY FundCount DESC, TotalInstrumentCcy DESC;
GO

-- ---------------------------------------------------------
-- Report 4: FX Exposure Summary
-- Positions where portfolio currency <> instrument currency
-- ---------------------------------------------------------
SELECT
    p.FundCode,
    p.PortfolioCurrency,
    p.InstrumentCurrency,
    p.InstrumentId,
    i.InstrumentName,
    p.TotalAmountPortfolioCcy,
    p.TotalAmountInstrumentCcy,
    CASE
        WHEN p.TotalAmountInstrumentCcy <> 0
        THEN CAST(p.TotalAmountPortfolioCcy / p.TotalAmountInstrumentCcy AS DECIMAL(18,6))
        ELSE NULL
    END                                                 AS ImpliedFxRate
FROM dbo.Position p
INNER JOIN dbo.Instrument i ON i.InstrumentId = p.InstrumentId
WHERE p.PortfolioCurrency <> p.InstrumentCurrency
ORDER BY p.FundCode, p.TotalAmountPortfolioCcy DESC;
GO

-- ---------------------------------------------------------
-- Report 5: Top Positions Across All Funds
-- Ranked by portfolio-currency value (with instrument detail)
-- ---------------------------------------------------------
SELECT
    ROW_NUMBER() OVER (ORDER BY p.TotalAmountPortfolioCcy DESC) AS Rank,
    p.FundCode,
    p.InstrumentId,
    i.InstrumentName,
    i.ISIN,
    i.MoodysRating,
    p.TotalAmountPortfolioCcy,
    p.PortfolioCurrency,
    p.TotalAmountInstrumentCcy,
    p.InstrumentCurrency
FROM dbo.Position p
INNER JOIN dbo.Instrument i ON i.InstrumentId = p.InstrumentId
ORDER BY p.TotalAmountPortfolioCcy DESC;
GO

-- ---------------------------------------------------------
-- Report 6: Holdings by Moody's Rating
-- Aggregate exposure per fund grouped by credit rating
-- ---------------------------------------------------------
SELECT
    p.FundCode,
    p.PortfolioCurrency                                 AS BaseCurrency,
    ISNULL(i.MoodysRating, 'NR')                        AS MoodysRating,
    COUNT(*)                                            AS PositionCount,
    SUM(p.TotalAmountPortfolioCcy)                      AS ExposurePortfolioCcy,
    CAST(
        100.0 * SUM(p.TotalAmountPortfolioCcy)
        / SUM(SUM(p.TotalAmountPortfolioCcy)) OVER (PARTITION BY p.FundCode)
    AS DECIMAL(5,2))                                    AS PctOfFund
FROM dbo.Position p
INNER JOIN dbo.Instrument i ON i.InstrumentId = p.InstrumentId
GROUP BY p.FundCode, p.PortfolioCurrency, i.MoodysRating
ORDER BY p.FundCode, ExposurePortfolioCcy DESC;
GO

-- ---------------------------------------------------------
-- Report 7: Holdings by Sector
-- Aggregate exposure per fund grouped by sector
-- ---------------------------------------------------------
SELECT
    p.FundCode,
    p.PortfolioCurrency                                 AS BaseCurrency,
    i.Sector,
    COUNT(*)                                            AS PositionCount,
    SUM(p.TotalAmountPortfolioCcy)                      AS ExposurePortfolioCcy,
    CAST(
        100.0 * SUM(p.TotalAmountPortfolioCcy)
        / SUM(SUM(p.TotalAmountPortfolioCcy)) OVER (PARTITION BY p.FundCode)
    AS DECIMAL(5,2))                                    AS PctOfFund
FROM dbo.Position p
INNER JOIN dbo.Instrument i ON i.InstrumentId = p.InstrumentId
GROUP BY p.FundCode, p.PortfolioCurrency, i.Sector
ORDER BY p.FundCode, ExposurePortfolioCcy DESC;
GO
