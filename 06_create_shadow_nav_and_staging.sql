-- ============================================================
-- ShadowNav Table, Staging Table, and Population Procedure
-- ============================================================

-- ---------------------------------------------------------
-- Drop objects in dependency order
-- ---------------------------------------------------------
IF OBJECT_ID('dbo.usp_PopulateFundScheduleStaging', 'P') IS NOT NULL
    DROP PROCEDURE dbo.usp_PopulateFundScheduleStaging;
GO

IF OBJECT_ID('Staging.FundScheduleNav', 'U') IS NOT NULL
    DROP TABLE Staging.FundScheduleNav;
GO

IF OBJECT_ID('dbo.ShadowNav', 'U') IS NOT NULL
    DROP TABLE dbo.ShadowNav;
GO

-- ---------------------------------------------------------
-- ShadowNav
-- Daily NAV and distribution data per share class ISIN.
-- Composite PK: Isin + NavDate
-- ---------------------------------------------------------
CREATE TABLE dbo.ShadowNav
(
    Isin                        CHAR(12)        NOT NULL,
    NavDate                     DATE            NOT NULL,
    Nav                         DECIMAL(18,6)   NULL,
    NavPerShareAmortisedCost    DECIMAL(18,6)   NULL,
    NavPerShareMarketValue      DECIMAL(18,6)   NULL,
    Distribution1Day            DECIMAL(18,6)   NULL,
    DistributionMultiDay        DECIMAL(18,6)   NULL,
    CONSTRAINT PK_ShadowNav
        PRIMARY KEY CLUSTERED (Isin, NavDate)
);
GO

-- ---------------------------------------------------------
-- Staging schema
-- ---------------------------------------------------------
IF NOT EXISTS (SELECT 1 FROM sys.schemas WHERE name = 'Staging')
    EXEC('CREATE SCHEMA Staging');
GO

-- ---------------------------------------------------------
-- Staging.FundScheduleNav
-- Combines FundSchedule reference data with the latest
-- ShadowNav record per ISIN within a rolling 5-day window.
-- Populated by usp_PopulateFundScheduleStaging.
-- ---------------------------------------------------------
CREATE TABLE Staging.FundScheduleNav
(
    -- FundSchedule columns
    FundCode                    VARCHAR(20)     NOT NULL,
    FundName                    VARCHAR(200)    NULL,
    FundMmfrClassification      VARCHAR(50)     NULL,
    FundStatus                  VARCHAR(20)     NULL,
    FundBaseCurrency            CHAR(3)         NULL,
    ShareclassCurrency          CHAR(3)         NULL,
    ShareclassIsin              CHAR(12)        NOT NULL,
    ShareclassStatus            VARCHAR(20)     NULL,
    SchemeDomicileCountryCode   CHAR(2)         NULL,
    AsOfDate                    DATE            NOT NULL,
    -- ShadowNav columns (latest record within 5-day window)
    NavDate                     DATE            NULL,
    Nav                         DECIMAL(18,6)   NULL,
    NavPerShareAmortisedCost    DECIMAL(18,6)   NULL,
    NavPerShareMarketValue      DECIMAL(18,6)   NULL,
    Distribution1Day            DECIMAL(18,6)   NULL,
    DistributionMultiDay        DECIMAL(18,6)   NULL,
    CONSTRAINT PK_FundScheduleNav
        PRIMARY KEY CLUSTERED (FundCode, ShareclassIsin, AsOfDate)
);
GO

-- ---------------------------------------------------------
-- usp_PopulateFundScheduleStaging
-- Truncates and reloads Staging.FundScheduleNav for a given
-- @AsOfDate.  For each FundSchedule row on that date, joins
-- to the single most-recent ShadowNav record whose NavDate
-- falls within the 5-day window [@AsOfDate-4 .. @AsOfDate].
-- ---------------------------------------------------------
CREATE PROCEDURE dbo.usp_PopulateFundScheduleStaging
    @AsOfDate DATE
AS
BEGIN
    SET NOCOUNT ON;

    TRUNCATE TABLE Staging.FundScheduleNav;

    INSERT INTO Staging.FundScheduleNav
    (
        FundCode,
        FundName,
        FundMmfrClassification,
        FundStatus,
        FundBaseCurrency,
        ShareclassCurrency,
        ShareclassIsin,
        ShareclassStatus,
        SchemeDomicileCountryCode,
        AsOfDate,
        NavDate,
        Nav,
        NavPerShareAmortisedCost,
        NavPerShareMarketValue,
        Distribution1Day,
        DistributionMultiDay
    )
    SELECT
        fs.FundCode,
        fs.FundName,
        fs.FundMmfrClassification,
        fs.FundStatus,
        fs.FundBaseCurrency,
        fs.ShareclassCurrency,
        fs.ShareclassIsin,
        fs.ShareclassStatus,
        fs.SchemeDomicileCountryCode,
        fs.AsOfDate,
        sn.NavDate,
        sn.Nav,
        sn.NavPerShareAmortisedCost,
        sn.NavPerShareMarketValue,
        sn.Distribution1Day,
        sn.DistributionMultiDay
    FROM dbo.FundSchedule AS fs
    -- Latest ShadowNav per ISIN within the last 5 calendar days
    LEFT JOIN
    (
        SELECT
            Isin,
            NavDate,
            Nav,
            NavPerShareAmortisedCost,
            NavPerShareMarketValue,
            Distribution1Day,
            DistributionMultiDay,
            ROW_NUMBER() OVER (PARTITION BY Isin ORDER BY NavDate DESC) AS rn
        FROM dbo.ShadowNav
        WHERE NavDate BETWEEN DATEADD(DAY, -4, @AsOfDate) AND @AsOfDate
    ) AS sn
        ON sn.Isin = fs.ShareclassIsin
        AND sn.rn = 1
    WHERE fs.AsOfDate = @AsOfDate;
END;
GO
