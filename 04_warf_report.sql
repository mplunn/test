-- ============================================================
-- Position Reporting Tool - WARF (Weighted Average Rating
-- Factor) Month-End Report
-- ============================================================
-- Outputs two sections into dbo.WARFReport (EAV structure):
--   1. Rating Breakdown  – per-rating market value, weight %,
--                          factor and weighted contribution
--   2. WARF Summary      – total debt MV, holding count,
--                          weighted average rating factor and
--                          the nearest implied Moody's rating
-- ============================================================

IF OBJECT_ID('dbo.usp_GenerateWARFReport', 'P') IS NOT NULL
    DROP PROCEDURE dbo.usp_GenerateWARFReport;
GO

CREATE PROCEDURE dbo.usp_GenerateWARFReport
    @BusinessDate DATE
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @LoadDate DATETIME2(3) = SYSUTCDATETIME();

    -- Remove any previous run for this business date
    DELETE FROM dbo.WARFReport
    WHERE  BusinessDate = @BusinessDate;

    -- =====================================================
    -- CTE 1 — Debt positions with rating factors
    -- =====================================================
    ;WITH DebtPositions AS
    (
        SELECT
            p.FundCode,
            i.MoodysRating,
            wf.WARFFactor,
            wf.SortOrder                                AS RatingSortOrder,
            p.TotalAmountPortfolioCcy
        FROM   dbo.Position            p
        INNER JOIN dbo.Instrument      i  ON i.InstrumentId  = p.InstrumentId
        INNER JOIN dbo.WARFRatingFactor wf ON wf.MoodysRating = i.MoodysRating
        WHERE  i.InstrumentType IN ('Corporate Bond', 'Government Bond')
    ),

    -- =====================================================
    -- CTE 2 — Aggregate per fund / rating
    -- =====================================================
    RatingAgg AS
    (
        SELECT
            FundCode,
            MoodysRating,
            WARFFactor,
            RatingSortOrder,
            COUNT(*)                                    AS HoldingCount,
            SUM(TotalAmountPortfolioCcy)                AS RatingMV,
            SUM(SUM(TotalAmountPortfolioCcy))
                OVER (PARTITION BY FundCode)            AS TotalDebtMV,
            CAST(100.0 * SUM(TotalAmountPortfolioCcy)
                / SUM(SUM(TotalAmountPortfolioCcy))
                    OVER (PARTITION BY FundCode)
            AS DECIMAL(18,6))                           AS WeightPct
        FROM   DebtPositions
        GROUP BY FundCode, MoodysRating, WARFFactor, RatingSortOrder
    ),

    -- =====================================================
    -- CTE 3 — WARF score per fund
    -- =====================================================
    WARFScore AS
    (
        SELECT
            FundCode,
            MIN(TotalDebtMV)                            AS TotalDebtMV,
            SUM(HoldingCount)                           AS TotalHoldings,
            CAST(SUM(WeightPct * WARFFactor / 100.0)
                AS DECIMAL(18,4))                       AS WARF
        FROM   RatingAgg
        GROUP BY FundCode
    ),

    -- =====================================================
    -- CTE 4 — Implied rating (nearest factor on the scale)
    -- =====================================================
    ImpliedRating AS
    (
        SELECT
            ws.FundCode,
            wf.MoodysRating                             AS ImpliedMoodysRating,
            ROW_NUMBER() OVER (
                PARTITION BY ws.FundCode
                ORDER BY ABS(wf.WARFFactor - ws.WARF), wf.SortOrder
            )                                           AS rn
        FROM   WARFScore ws
        CROSS JOIN dbo.WARFRatingFactor wf
    ),

    -- =====================================================
    -- Build the EAV rows
    -- =====================================================
    -- Section 1: Rating Breakdown
    BreakdownRows AS
    (
        SELECT FundCode AS PortfolioCode,
               'WARF'               AS SectionGroupName,
               'Rating Breakdown'   AS SectionName,
               MoodysRating         AS GroupName,
               'Market Value'       AS DataItemName,
               CAST(RatingMV AS VARCHAR(200))
                                    AS DataItemValue,
               (RatingSortOrder * 10) + 1 AS SortOrder
        FROM   RatingAgg

        UNION ALL

        SELECT FundCode, 'WARF', 'Rating Breakdown', MoodysRating,
               'Weight %',
               CAST(CAST(WeightPct AS DECIMAL(18,4)) AS VARCHAR(200)),
               (RatingSortOrder * 10) + 2
        FROM   RatingAgg

        UNION ALL

        SELECT FundCode, 'WARF', 'Rating Breakdown', MoodysRating,
               'Factor',
               CAST(WARFFactor AS VARCHAR(200)),
               (RatingSortOrder * 10) + 3
        FROM   RatingAgg

        UNION ALL

        SELECT FundCode, 'WARF', 'Rating Breakdown', MoodysRating,
               'Weighted Factor',
               CAST(CAST(WeightPct * WARFFactor / 100.0
                    AS DECIMAL(18,4)) AS VARCHAR(200)),
               (RatingSortOrder * 10) + 4
        FROM   RatingAgg
    ),

    -- Section 2: WARF Summary
    SummaryRows AS
    (
        SELECT FundCode AS PortfolioCode,
               'WARF'               AS SectionGroupName,
               'WARF Summary'       AS SectionName,
               'Total'              AS GroupName,
               'Total Debt Market Value' AS DataItemName,
               CAST(TotalDebtMV AS VARCHAR(200))
                                    AS DataItemValue,
               9001                 AS SortOrder
        FROM   WARFScore

        UNION ALL

        SELECT FundCode, 'WARF', 'WARF Summary', 'Total',
               'Number of Holdings',
               CAST(TotalHoldings AS VARCHAR(200)),
               9002
        FROM   WARFScore

        UNION ALL

        SELECT FundCode, 'WARF', 'WARF Summary', 'Total',
               'WARF Score',
               CAST(WARF AS VARCHAR(200)),
               9003
        FROM   WARFScore

        UNION ALL

        SELECT ws.FundCode, 'WARF', 'WARF Summary', 'Total',
               'Implied Rating',
               ir.ImpliedMoodysRating,
               9004
        FROM   WARFScore ws
        INNER JOIN ImpliedRating ir
            ON ir.FundCode = ws.FundCode AND ir.rn = 1
    )

    -- =====================================================
    -- Insert all rows
    -- =====================================================
    INSERT INTO dbo.WARFReport
        (BusinessDate, LoadDate, PortfolioCode,
         SectionGroupName, SectionName, GroupName,
         DataItemName, DataItemValue, SortOrder)
    SELECT @BusinessDate, @LoadDate, PortfolioCode,
           SectionGroupName, SectionName, GroupName,
           DataItemName, DataItemValue, SortOrder
    FROM   BreakdownRows

    UNION ALL

    SELECT @BusinessDate, @LoadDate, PortfolioCode,
           SectionGroupName, SectionName, GroupName,
           DataItemName, DataItemValue, SortOrder
    FROM   SummaryRows

    ORDER BY PortfolioCode, SortOrder;
END;
GO

-- =============================================================
-- Example: generate the WARF report for 31 Jan 2026
-- =============================================================
EXEC dbo.usp_GenerateWARFReport @BusinessDate = '2026-01-31';
GO

-- Quick-check: view the output
SELECT *
FROM   dbo.WARFReport
ORDER  BY PortfolioCode, SortOrder;
GO
