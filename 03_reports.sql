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
-- See which funds hold the same instrument
-- ---------------------------------------------------------
SELECT
    InstrumentId,
    STRING_AGG(FundCode, ', ')                          AS HeldByFunds,
    COUNT(DISTINCT FundCode)                            AS FundCount,
    SUM(TotalAmountInstrumentCcy)                       AS TotalInstrumentCcy,
    InstrumentCurrency
FROM dbo.Position
GROUP BY InstrumentId, InstrumentCurrency
HAVING COUNT(DISTINCT FundCode) > 1
ORDER BY FundCount DESC, TotalInstrumentCcy DESC;
GO

-- ---------------------------------------------------------
-- Report 4: FX Exposure Summary
-- Positions where portfolio currency <> instrument currency
-- ---------------------------------------------------------
SELECT
    FundCode,
    PortfolioCurrency,
    InstrumentCurrency,
    InstrumentId,
    TotalAmountPortfolioCcy,
    TotalAmountInstrumentCcy,
    CASE
        WHEN TotalAmountInstrumentCcy <> 0
        THEN CAST(TotalAmountPortfolioCcy / TotalAmountInstrumentCcy AS DECIMAL(18,6))
        ELSE NULL
    END                                                 AS ImpliedFxRate
FROM dbo.Position
WHERE PortfolioCurrency <> InstrumentCurrency
ORDER BY FundCode, TotalAmountPortfolioCcy DESC;
GO

-- ---------------------------------------------------------
-- Report 5: Top Positions Across All Funds
-- Ranked by portfolio-currency value
-- ---------------------------------------------------------
SELECT
    ROW_NUMBER() OVER (ORDER BY TotalAmountPortfolioCcy DESC) AS Rank,
    FundCode,
    InstrumentId,
    TotalAmountPortfolioCcy,
    PortfolioCurrency,
    TotalAmountInstrumentCcy,
    InstrumentCurrency
FROM dbo.Position
ORDER BY TotalAmountPortfolioCcy DESC;
GO
