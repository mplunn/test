-- ============================================================
-- Position Reporting Tool - WARF (Weighted Average Rating
-- Factor) Month-End Report
-- ============================================================
-- Two stored procedures:
--
--   usp_GenerateWARFReport  – calculates rating breakdown and
--       WARF score for every portfolio and writes the results
--       into Output.SINGLE_COLUMN.  Run once per month-end.
--
--   usp_GetWARFReport       – retrieval interface for an
--       external system.  For a given portfolio and month-end
--       date it returns:
--         (a) rating breakdown at inception month-end
--         (b) rating breakdown at the requested month-end
--         (c) full WARF summary for every month-end between
--             inception and the requested date
-- ============================================================

-- =============================================================
-- 1. Generation Procedure
-- =============================================================
IF OBJECT_ID('dbo.usp_GenerateWARFReport', 'P') IS NOT NULL
    DROP PROCEDURE dbo.usp_GenerateWARFReport;
GO

CREATE PROCEDURE dbo.usp_GenerateWARFReport
    @BusinessDate DATE
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @LoadDate DATETIME2(3) = SYSUTCDATETIME();

    -- Idempotent: remove only WARF rows for this date
    DELETE FROM Output.SINGLE_COLUMN
    WHERE  BusinessDate     = @BusinessDate
      AND  SectionGroupName = 'WARF';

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
    INSERT INTO Output.SINGLE_COLUMN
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
-- 2. Retrieval Procedure
-- =============================================================
IF OBJECT_ID('dbo.usp_GetWARFReport', 'P') IS NOT NULL
    DROP PROCEDURE dbo.usp_GetWARFReport;
GO

CREATE PROCEDURE dbo.usp_GetWARFReport
    @PortfolioCode  VARCHAR(20),
    @BusinessDate   DATE
AS
BEGIN
    SET NOCOUNT ON;

    -- ---------------------------------------------------------
    -- Resolve inception date from Fund table
    -- ---------------------------------------------------------
    DECLARE @InceptionDate DATE;

    SELECT @InceptionDate = InceptionDate
    FROM   dbo.Fund
    WHERE  FundCode = @PortfolioCode;

    IF @InceptionDate IS NULL
    BEGIN
        RAISERROR('Fund [%s] not found in dbo.Fund.', 16, 1, @PortfolioCode);
        RETURN;
    END;

    -- ---------------------------------------------------------
    -- Find the first month-end with stored WARF data on or
    -- after the portfolio's inception date
    -- ---------------------------------------------------------
    DECLARE @InceptionMonthEnd DATE;

    SELECT @InceptionMonthEnd = MIN(BusinessDate)
    FROM   Output.SINGLE_COLUMN
    WHERE  PortfolioCode    = @PortfolioCode
      AND  SectionGroupName = 'WARF'
      AND  BusinessDate     >= @InceptionDate;

    IF @InceptionMonthEnd IS NULL
    BEGIN
        RAISERROR('No WARF data found for portfolio [%s] on or after inception date %s.', 16, 1, @PortfolioCode, @InceptionDate);
        RETURN;
    END;

    -- ---------------------------------------------------------
    -- Return a single result set with a RetrievalSection
    -- discriminator so the consumer knows which piece is which:
    --   'Inception'   – rating breakdown at inception month-end
    --   'Current'     – rating breakdown at requested month-end
    --   'WARFHistory' – full WARF summary for every month-end
    --                   from inception through the requested date
    --
    -- Edge case: when @InceptionMonthEnd = @BusinessDate the
    -- CASE assigns 'Inception' (first match); 'Current' will
    -- have zero rows — semantically correct since there is no
    -- separate "current" period yet.
    -- ---------------------------------------------------------
    SELECT
        CASE
            WHEN sc.BusinessDate  = @InceptionMonthEnd
                 AND sc.SectionName = 'Rating Breakdown'
            THEN 'Inception'

            WHEN sc.BusinessDate  = @BusinessDate
                 AND sc.SectionName = 'Rating Breakdown'
            THEN 'Current'

            WHEN sc.SectionName   = 'WARF Summary'
            THEN 'WARFHistory'
        END                     AS RetrievalSection,
        sc.BusinessDate,
        sc.PortfolioCode,
        sc.SectionGroupName,
        sc.SectionName,
        sc.GroupName,
        sc.DataItemName,
        sc.DataItemValue,
        sc.SortOrder
    FROM   Output.SINGLE_COLUMN sc
    WHERE  sc.PortfolioCode    = @PortfolioCode
      AND  sc.SectionGroupName = 'WARF'
      AND  (
               -- (a) Rating Breakdown from inception month-end
               (sc.BusinessDate  = @InceptionMonthEnd
                AND sc.SectionName = 'Rating Breakdown')
            OR
               -- (b) Rating Breakdown from requested month-end
               (sc.BusinessDate  = @BusinessDate
                AND sc.SectionName = 'Rating Breakdown')
            OR
               -- (c) WARF Summary for every month-end in range
               (sc.SectionName   = 'WARF Summary'
                AND sc.BusinessDate >= @InceptionMonthEnd
                AND sc.BusinessDate <= @BusinessDate)
           )
    ORDER BY
        CASE
            WHEN sc.BusinessDate  = @InceptionMonthEnd
                 AND sc.SectionName = 'Rating Breakdown' THEN 1
            WHEN sc.BusinessDate  = @BusinessDate
                 AND sc.SectionName = 'Rating Breakdown' THEN 2
            ELSE 3
        END,
        sc.BusinessDate,
        sc.SortOrder;
END;
GO

-- =============================================================
-- 3. Generate WARF data for 5 month-ends
-- =============================================================
EXEC dbo.usp_GenerateWARFReport @BusinessDate = '2025-09-30';
EXEC dbo.usp_GenerateWARFReport @BusinessDate = '2025-10-31';
EXEC dbo.usp_GenerateWARFReport @BusinessDate = '2025-11-30';
EXEC dbo.usp_GenerateWARFReport @BusinessDate = '2025-12-31';
EXEC dbo.usp_GenerateWARFReport @BusinessDate = '2026-01-31';
GO

-- Quick-check: row counts per month-end
SELECT   BusinessDate, COUNT(*) AS RowCount
FROM     Output.SINGLE_COLUMN
WHERE    SectionGroupName = 'WARF'
GROUP BY BusinessDate
ORDER BY BusinessDate;
GO

-- =============================================================
-- 4. Demonstrate retrieval for each fund as of 2026-01-31
-- =============================================================

-- FUND-A: inception 2025-06-15 → inception month-end = 2025-09-30
--   Expect: Inception breakdown, Current breakdown, 5 months history
EXEC dbo.usp_GetWARFReport
    @PortfolioCode = 'FUND-A',
    @BusinessDate  = '2026-01-31';
GO

-- FUND-B: inception 2025-10-01 → inception month-end = 2025-10-31
--   Expect: Inception breakdown, Current breakdown, 4 months history
EXEC dbo.usp_GetWARFReport
    @PortfolioCode = 'FUND-B',
    @BusinessDate  = '2026-01-31';
GO

-- FUND-C: inception 2025-11-10 → inception month-end = 2025-11-30
--   Expect: Inception breakdown, Current breakdown, 3 months history
EXEC dbo.usp_GetWARFReport
    @PortfolioCode = 'FUND-C',
    @BusinessDate  = '2026-01-31';
GO
