-- ============================================================
-- FundSchedule Table Creation
-- ============================================================

IF OBJECT_ID('dbo.FundSchedule', 'U') IS NOT NULL
    DROP TABLE dbo.FundSchedule;
GO

-- ---------------------------------------------------------
-- FundSchedule
-- Stores fund and share class reference data as of a given date.
-- One row per fund / share class / date snapshot.
-- Composite PK: FundCode + ShareclassIsin + AsOfDate
-- ---------------------------------------------------------
CREATE TABLE dbo.FundSchedule
(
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
    CONSTRAINT PK_FundSchedule
        PRIMARY KEY CLUSTERED (FundCode, ShareclassIsin, AsOfDate)
);
GO
