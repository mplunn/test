-- ============================================================
-- Position Reporting Tool - WARF (Weighted Average Rating
-- Factor) Month-End Report
-- ============================================================
-- Three stored procedures:
--
--   usp_GenerateWARFReport       – actual WARF from real
--       positions.  Run once per month-end.
--
--   usp_GenerateGlobalWARFReport – "what if" projection using
--       Moody's rating transition matrix.  Applies the matrix
--       iteratively from inception to build a theoretical
--       WARF trajectory.
--
--   usp_GetWARFReport            – retrieval interface.
--       Returns actual + global data for a given portfolio
--       and month-end date.
-- ============================================================

-- =============================================================
-- 1. Actual Generation Procedure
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

    -- Idempotent: remove only actual WARF rows for this date
    DELETE FROM Output.SINGLE_COLUMN
    WHERE  BusinessDate     = @BusinessDate
      AND  SectionGroupName = 'WARF'
      AND  SectionName IN ('Rating Breakdown', 'WARF Summary');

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
-- 2. Global WARF Projection Procedure
-- =============================================================
IF OBJECT_ID('dbo.usp_GenerateGlobalWARFReport', 'P') IS NOT NULL
    DROP PROCEDURE dbo.usp_GenerateGlobalWARFReport;
GO

CREATE PROCEDURE dbo.usp_GenerateGlobalWARFReport
    @PortfolioCode  VARCHAR(20),
    @BusinessDate   DATE
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @LoadDate DATETIME2(3) = SYSUTCDATETIME();

    -- ---------------------------------------------------------
    -- Resolve inception month-end from stored actual data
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

    DECLARE @InceptionMonthEnd DATE;

    SELECT @InceptionMonthEnd = MIN(BusinessDate)
    FROM   Output.SINGLE_COLUMN
    WHERE  PortfolioCode    = @PortfolioCode
      AND  SectionGroupName = 'WARF'
      AND  SectionName      = 'Rating Breakdown'
      AND  BusinessDate     >= @InceptionDate;

    IF @InceptionMonthEnd IS NULL
    BEGIN
        RAISERROR('No actual WARF data found for [%s] on or after inception.', 16, 1, @PortfolioCode);
        RETURN;
    END;

    -- ---------------------------------------------------------
    -- Select the most recent transition matrix
    -- ---------------------------------------------------------
    DECLARE @MatrixDate DATE;

    SELECT @MatrixDate = MAX(EffectiveDate)
    FROM   dbo.RatingTransitionMatrix
    WHERE  EffectiveDate <= @BusinessDate;

    IF @MatrixDate IS NULL
    BEGIN
        RAISERROR('No transition matrix found on or before %s.', 16, 1, @BusinessDate);
        RETURN;
    END;

    -- ---------------------------------------------------------
    -- Idempotent: remove all global data for this portfolio
    -- (full trajectory is recalculated each time)
    -- ---------------------------------------------------------
    DELETE FROM Output.SINGLE_COLUMN
    WHERE  PortfolioCode    = @PortfolioCode
      AND  SectionGroupName = 'WARF'
      AND  SectionName IN ('Global Rating Breakdown', 'Global WARF Summary');

    -- ---------------------------------------------------------
    -- Load inception rating weights from stored actual data
    -- ---------------------------------------------------------
    DECLARE @currentWeights TABLE (MoodysRating VARCHAR(10), WeightPct DECIMAL(18,6));
    DECLARE @newWeights     TABLE (MoodysRating VARCHAR(10), WeightPct DECIMAL(18,6));

    INSERT INTO @currentWeights (MoodysRating, WeightPct)
    SELECT GroupName,
           CAST(DataItemValue AS DECIMAL(18,6))
    FROM   Output.SINGLE_COLUMN
    WHERE  PortfolioCode    = @PortfolioCode
      AND  BusinessDate     = @InceptionMonthEnd
      AND  SectionGroupName = 'WARF'
      AND  SectionName      = 'Rating Breakdown'
      AND  DataItemName     = 'Weight %';

    -- ---------------------------------------------------------
    -- Store inception month as the first global data point
    -- (identical to actual at this point)
    -- ---------------------------------------------------------
    INSERT INTO Output.SINGLE_COLUMN
        (BusinessDate, LoadDate, PortfolioCode,
         SectionGroupName, SectionName, GroupName,
         DataItemName, DataItemValue, SortOrder)
    SELECT @InceptionMonthEnd, @LoadDate, @PortfolioCode,
           'WARF', 'Global Rating Breakdown', cw.MoodysRating,
           'Weight %',
           CAST(CAST(cw.WeightPct AS DECIMAL(18,4)) AS VARCHAR(200)),
           (wf.SortOrder * 10) + 2
    FROM   @currentWeights cw
    INNER JOIN dbo.WARFRatingFactor wf ON wf.MoodysRating = cw.MoodysRating
    WHERE  cw.WeightPct > 0

    UNION ALL

    SELECT @InceptionMonthEnd, @LoadDate, @PortfolioCode,
           'WARF', 'Global Rating Breakdown', cw.MoodysRating,
           'Factor',
           CAST(wf.WARFFactor AS VARCHAR(200)),
           (wf.SortOrder * 10) + 3
    FROM   @currentWeights cw
    INNER JOIN dbo.WARFRatingFactor wf ON wf.MoodysRating = cw.MoodysRating
    WHERE  cw.WeightPct > 0

    UNION ALL

    SELECT @InceptionMonthEnd, @LoadDate, @PortfolioCode,
           'WARF', 'Global Rating Breakdown', cw.MoodysRating,
           'Weighted Factor',
           CAST(CAST(cw.WeightPct * wf.WARFFactor / 100.0
                AS DECIMAL(18,4)) AS VARCHAR(200)),
           (wf.SortOrder * 10) + 4
    FROM   @currentWeights cw
    INNER JOIN dbo.WARFRatingFactor wf ON wf.MoodysRating = cw.MoodysRating
    WHERE  cw.WeightPct > 0;

    -- Inception global WARF summary
    INSERT INTO Output.SINGLE_COLUMN
        (BusinessDate, LoadDate, PortfolioCode,
         SectionGroupName, SectionName, GroupName,
         DataItemName, DataItemValue, SortOrder)
    SELECT @InceptionMonthEnd, @LoadDate, @PortfolioCode,
           'WARF', 'Global WARF Summary', 'Total',
           'WARF Score',
           CAST(CAST(SUM(cw.WeightPct * wf.WARFFactor / 100.0)
                AS DECIMAL(18,4)) AS VARCHAR(200)),
           9001
    FROM   @currentWeights cw
    INNER JOIN dbo.WARFRatingFactor wf ON wf.MoodysRating = cw.MoodysRating;

    -- Inception implied rating
    INSERT INTO Output.SINGLE_COLUMN
        (BusinessDate, LoadDate, PortfolioCode,
         SectionGroupName, SectionName, GroupName,
         DataItemName, DataItemValue, SortOrder)
    SELECT TOP 1
           @InceptionMonthEnd, @LoadDate, @PortfolioCode,
           'WARF', 'Global WARF Summary', 'Total',
           'Implied Rating',
           wf.MoodysRating,
           9002
    FROM   dbo.WARFRatingFactor wf
    CROSS APPLY (
        SELECT SUM(cw.WeightPct * wf2.WARFFactor / 100.0) AS WARF
        FROM   @currentWeights cw
        INNER JOIN dbo.WARFRatingFactor wf2 ON wf2.MoodysRating = cw.MoodysRating
    ) ws
    ORDER BY ABS(wf.WARFFactor - ws.WARF), wf.SortOrder;

    -- ---------------------------------------------------------
    -- Collect the month-end dates to iterate through
    -- ---------------------------------------------------------
    DECLARE @monthEnds TABLE (MonthEndDate DATE);

    INSERT INTO @monthEnds (MonthEndDate)
    SELECT DISTINCT BusinessDate
    FROM   Output.SINGLE_COLUMN
    WHERE  PortfolioCode    = @PortfolioCode
      AND  SectionGroupName = 'WARF'
      AND  SectionName      = 'Rating Breakdown'
      AND  BusinessDate     > @InceptionMonthEnd
      AND  BusinessDate     <= @BusinessDate;

    -- ---------------------------------------------------------
    -- Iterate: apply transition matrix for each month-end
    -- ---------------------------------------------------------
    DECLARE @currentDate DATE = @InceptionMonthEnd;
    DECLARE @nextDate    DATE;
    DECLARE @warfScore   DECIMAL(18,4);

    WHILE EXISTS (SELECT 1 FROM @monthEnds WHERE MonthEndDate > @currentDate)
    BEGIN
        SELECT @nextDate = MIN(MonthEndDate)
        FROM   @monthEnds
        WHERE  MonthEndDate > @currentDate;

        -- Apply transition matrix: matrix-vector multiplication
        DELETE FROM @newWeights;

        INSERT INTO @newWeights (MoodysRating, WeightPct)
        SELECT
            wf.MoodysRating,
            ISNULL(SUM(cw.WeightPct * tm.TransitionPct / 100.0), 0)
        FROM   dbo.WARFRatingFactor wf
        LEFT JOIN dbo.RatingTransitionMatrix tm
            ON  tm.ToRating      = wf.MoodysRating
            AND tm.EffectiveDate = @MatrixDate
        LEFT JOIN @currentWeights cw
            ON  cw.MoodysRating  = tm.FromRating
        GROUP BY wf.MoodysRating;

        -- Calculate projected WARF score
        SELECT @warfScore = CAST(SUM(nw.WeightPct * wf.WARFFactor / 100.0)
                                 AS DECIMAL(18,4))
        FROM   @newWeights nw
        INNER JOIN dbo.WARFRatingFactor wf ON wf.MoodysRating = nw.MoodysRating;

        -- Insert Global Rating Breakdown for this month
        INSERT INTO Output.SINGLE_COLUMN
            (BusinessDate, LoadDate, PortfolioCode,
             SectionGroupName, SectionName, GroupName,
             DataItemName, DataItemValue, SortOrder)
        SELECT @nextDate, @LoadDate, @PortfolioCode,
               'WARF', 'Global Rating Breakdown', nw.MoodysRating,
               'Weight %',
               CAST(CAST(nw.WeightPct AS DECIMAL(18,4)) AS VARCHAR(200)),
               (wf.SortOrder * 10) + 2
        FROM   @newWeights nw
        INNER JOIN dbo.WARFRatingFactor wf ON wf.MoodysRating = nw.MoodysRating
        WHERE  nw.WeightPct > 0.0001

        UNION ALL

        SELECT @nextDate, @LoadDate, @PortfolioCode,
               'WARF', 'Global Rating Breakdown', nw.MoodysRating,
               'Factor',
               CAST(wf.WARFFactor AS VARCHAR(200)),
               (wf.SortOrder * 10) + 3
        FROM   @newWeights nw
        INNER JOIN dbo.WARFRatingFactor wf ON wf.MoodysRating = nw.MoodysRating
        WHERE  nw.WeightPct > 0.0001

        UNION ALL

        SELECT @nextDate, @LoadDate, @PortfolioCode,
               'WARF', 'Global Rating Breakdown', nw.MoodysRating,
               'Weighted Factor',
               CAST(CAST(nw.WeightPct * wf.WARFFactor / 100.0
                    AS DECIMAL(18,4)) AS VARCHAR(200)),
               (wf.SortOrder * 10) + 4
        FROM   @newWeights nw
        INNER JOIN dbo.WARFRatingFactor wf ON wf.MoodysRating = nw.MoodysRating
        WHERE  nw.WeightPct > 0.0001;

        -- Insert Global WARF Summary for this month
        INSERT INTO Output.SINGLE_COLUMN
            (BusinessDate, LoadDate, PortfolioCode,
             SectionGroupName, SectionName, GroupName,
             DataItemName, DataItemValue, SortOrder)
        VALUES
            (@nextDate, @LoadDate, @PortfolioCode,
             'WARF', 'Global WARF Summary', 'Total',
             'WARF Score', CAST(@warfScore AS VARCHAR(200)), 9001);

        -- Implied rating for this month
        INSERT INTO Output.SINGLE_COLUMN
            (BusinessDate, LoadDate, PortfolioCode,
             SectionGroupName, SectionName, GroupName,
             DataItemName, DataItemValue, SortOrder)
        SELECT TOP 1
               @nextDate, @LoadDate, @PortfolioCode,
               'WARF', 'Global WARF Summary', 'Total',
               'Implied Rating', wf.MoodysRating, 9002
        FROM   dbo.WARFRatingFactor wf
        ORDER BY ABS(wf.WARFFactor - @warfScore), wf.SortOrder;

        -- Swap: current weights <- new weights
        DELETE FROM @currentWeights;
        INSERT INTO @currentWeights SELECT * FROM @newWeights;

        SET @currentDate = @nextDate;
    END;
END;
GO

-- =============================================================
-- 3. Retrieval Procedure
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

    -- Resolve inception
    DECLARE @InceptionDate DATE;

    SELECT @InceptionDate = InceptionDate
    FROM   dbo.Fund
    WHERE  FundCode = @PortfolioCode;

    IF @InceptionDate IS NULL
    BEGIN
        RAISERROR('Fund [%s] not found in dbo.Fund.', 16, 1, @PortfolioCode);
        RETURN;
    END;

    DECLARE @InceptionMonthEnd DATE;

    SELECT @InceptionMonthEnd = MIN(BusinessDate)
    FROM   Output.SINGLE_COLUMN
    WHERE  PortfolioCode    = @PortfolioCode
      AND  SectionGroupName = 'WARF'
      AND  SectionName      = 'Rating Breakdown'
      AND  BusinessDate     >= @InceptionDate;

    IF @InceptionMonthEnd IS NULL
    BEGIN
        RAISERROR('No WARF data found for portfolio [%s] on or after inception date %s.', 16, 1, @PortfolioCode, @InceptionDate);
        RETURN;
    END;

    -- Single result set: actual + global, discriminated by
    -- RetrievalSection.  Ordered: actual sections first,
    -- then global sections.
    SELECT
        CASE
            -- Actual sections
            WHEN sc.SectionName = 'Rating Breakdown'
                 AND sc.BusinessDate = @InceptionMonthEnd
            THEN 'Inception'

            WHEN sc.SectionName = 'Rating Breakdown'
                 AND sc.BusinessDate = @BusinessDate
            THEN 'Current'

            WHEN sc.SectionName = 'WARF Summary'
            THEN 'WARFHistory'

            -- Global sections
            WHEN sc.SectionName = 'Global Rating Breakdown'
                 AND sc.BusinessDate = @InceptionMonthEnd
            THEN 'GlobalInception'

            WHEN sc.SectionName = 'Global Rating Breakdown'
                 AND sc.BusinessDate = @BusinessDate
            THEN 'GlobalCurrent'

            WHEN sc.SectionName = 'Global WARF Summary'
            THEN 'GlobalWARFHistory'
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
               -- (a) Actual rating breakdown at inception
               (sc.SectionName = 'Rating Breakdown'
                AND sc.BusinessDate = @InceptionMonthEnd)
            OR
               -- (b) Actual rating breakdown at requested date
               (sc.SectionName = 'Rating Breakdown'
                AND sc.BusinessDate = @BusinessDate)
            OR
               -- (c) Actual WARF summary — full history
               (sc.SectionName = 'WARF Summary'
                AND sc.BusinessDate >= @InceptionMonthEnd
                AND sc.BusinessDate <= @BusinessDate)
            OR
               -- (d) Global rating breakdown at inception
               (sc.SectionName = 'Global Rating Breakdown'
                AND sc.BusinessDate = @InceptionMonthEnd)
            OR
               -- (e) Global rating breakdown at requested date
               (sc.SectionName = 'Global Rating Breakdown'
                AND sc.BusinessDate = @BusinessDate)
            OR
               -- (f) Global WARF summary — full history
               (sc.SectionName = 'Global WARF Summary'
                AND sc.BusinessDate >= @InceptionMonthEnd
                AND sc.BusinessDate <= @BusinessDate)
           )
    ORDER BY
        CASE
            WHEN sc.SectionName = 'Rating Breakdown'
                 AND sc.BusinessDate = @InceptionMonthEnd        THEN 1
            WHEN sc.SectionName = 'Rating Breakdown'
                 AND sc.BusinessDate = @BusinessDate              THEN 2
            WHEN sc.SectionName = 'WARF Summary'                  THEN 3
            WHEN sc.SectionName = 'Global Rating Breakdown'
                 AND sc.BusinessDate = @InceptionMonthEnd        THEN 4
            WHEN sc.SectionName = 'Global Rating Breakdown'
                 AND sc.BusinessDate = @BusinessDate              THEN 5
            WHEN sc.SectionName = 'Global WARF Summary'           THEN 6
            ELSE 7
        END,
        sc.BusinessDate,
        sc.SortOrder;
END;
GO

-- =============================================================
-- 4. Generate actual WARF data for 5 month-ends
-- =============================================================
EXEC dbo.usp_GenerateWARFReport @BusinessDate = '2025-09-30';
EXEC dbo.usp_GenerateWARFReport @BusinessDate = '2025-10-31';
EXEC dbo.usp_GenerateWARFReport @BusinessDate = '2025-11-30';
EXEC dbo.usp_GenerateWARFReport @BusinessDate = '2025-12-31';
EXEC dbo.usp_GenerateWARFReport @BusinessDate = '2026-01-31';
GO

-- =============================================================
-- 5. Generate global WARF projections for each fund
-- =============================================================
EXEC dbo.usp_GenerateGlobalWARFReport
    @PortfolioCode = 'FUND-A',
    @BusinessDate  = '2026-01-31';

EXEC dbo.usp_GenerateGlobalWARFReport
    @PortfolioCode = 'FUND-B',
    @BusinessDate  = '2026-01-31';

EXEC dbo.usp_GenerateGlobalWARFReport
    @PortfolioCode = 'FUND-C',
    @BusinessDate  = '2026-01-31';
GO

-- Quick-check: row counts per section type
SELECT   SectionName, COUNT(*) AS RowCount
FROM     Output.SINGLE_COLUMN
WHERE    SectionGroupName = 'WARF'
GROUP BY SectionName
ORDER BY SectionName;
GO

-- =============================================================
-- 6. Demonstrate retrieval — actual + global in one result set
-- =============================================================

-- FUND-A: inception 2025-06-15 → inception month-end = 2025-09-30
--   Actual: 5 months history  |  Global: 5 months projected
EXEC dbo.usp_GetWARFReport
    @PortfolioCode = 'FUND-A',
    @BusinessDate  = '2026-01-31';
GO

-- FUND-B: inception 2025-10-01 → inception month-end = 2025-10-31
--   Actual: 4 months history  |  Global: 4 months projected
EXEC dbo.usp_GetWARFReport
    @PortfolioCode = 'FUND-B',
    @BusinessDate  = '2026-01-31';
GO

-- FUND-C: inception 2025-11-10 → inception month-end = 2025-11-30
--   Actual: 3 months history  |  Global: 3 months projected
EXEC dbo.usp_GetWARFReport
    @PortfolioCode = 'FUND-C',
    @BusinessDate  = '2026-01-31';
GO
