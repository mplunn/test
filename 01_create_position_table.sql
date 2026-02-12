-- ============================================================
-- Position Reporting Tool - Table Creation
-- ============================================================

IF OBJECT_ID('dbo.Position', 'U') IS NOT NULL
    DROP TABLE dbo.Position;
GO

CREATE TABLE dbo.Position
(
    PositionId              INT IDENTITY(1,1)   NOT NULL,
    FundCode                VARCHAR(20)         NOT NULL,
    InstrumentId            VARCHAR(50)         NOT NULL,
    TotalAmountPortfolioCcy DECIMAL(18,2)       NOT NULL,
    TotalAmountInstrumentCcy DECIMAL(18,2)      NOT NULL,
    PortfolioCurrency       CHAR(3)             NOT NULL,
    InstrumentCurrency      CHAR(3)             NOT NULL,
    CONSTRAINT PK_Position PRIMARY KEY CLUSTERED (PositionId)
);
GO
