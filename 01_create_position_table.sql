-- ============================================================
-- Position Reporting Tool - Table Creation
-- ============================================================

-- Drop tables in FK-safe order (children first, then parents)
IF OBJECT_ID('Output.SINGLE_COLUMN', 'U') IS NOT NULL
    DROP TABLE Output.SINGLE_COLUMN;
GO

IF OBJECT_ID('dbo.Position', 'U') IS NOT NULL
    DROP TABLE dbo.Position;
GO

IF OBJECT_ID('dbo.Fund', 'U') IS NOT NULL
    DROP TABLE dbo.Fund;
GO

IF OBJECT_ID('dbo.RatingTransitionMatrix', 'U') IS NOT NULL
    DROP TABLE dbo.RatingTransitionMatrix;
GO

IF OBJECT_ID('dbo.WARFRatingFactor', 'U') IS NOT NULL
    DROP TABLE dbo.WARFRatingFactor;
GO

IF OBJECT_ID('dbo.Instrument', 'U') IS NOT NULL
    DROP TABLE dbo.Instrument;
GO

-- ---------------------------------------------------------
-- Instrument (parent)
-- ---------------------------------------------------------
CREATE TABLE dbo.Instrument
(
    InstrumentId    VARCHAR(50)     NOT NULL,
    ISIN            CHAR(12)        NOT NULL,
    InstrumentName  VARCHAR(200)    NOT NULL,
    InstrumentType  VARCHAR(50)     NOT NULL,
    MoodysRating    VARCHAR(10)     NULL,
    Sector          VARCHAR(100)    NULL,
    Country         CHAR(2)         NULL,
    Exchange        VARCHAR(50)     NULL,
    CONSTRAINT PK_Instrument PRIMARY KEY CLUSTERED (InstrumentId),
    CONSTRAINT UQ_Instrument_ISIN UNIQUE (ISIN)
);
GO

-- ---------------------------------------------------------
-- WARF Rating Factor (reference data)
-- Maps each Moody's long-term rating to its numeric factor
-- ---------------------------------------------------------
CREATE TABLE dbo.WARFRatingFactor
(
    MoodysRating    VARCHAR(10)     NOT NULL,
    WARFFactor      INT             NOT NULL,
    SortOrder       INT             NOT NULL,
    CONSTRAINT PK_WARFRatingFactor PRIMARY KEY CLUSTERED (MoodysRating)
);
GO

-- ---------------------------------------------------------
-- Rating Transition Matrix (Moody's monthly dataset)
-- Probability of migrating from one rating to another
-- ---------------------------------------------------------
CREATE TABLE dbo.RatingTransitionMatrix
(
    EffectiveDate   DATE            NOT NULL,
    FromRating      VARCHAR(10)     NOT NULL,
    ToRating        VARCHAR(10)     NOT NULL,
    TransitionPct   DECIMAL(10,6)   NOT NULL,
    CONSTRAINT PK_RatingTransitionMatrix
        PRIMARY KEY CLUSTERED (EffectiveDate, FromRating, ToRating)
);
GO

-- ---------------------------------------------------------
-- Fund (portfolio metadata)
-- ---------------------------------------------------------
CREATE TABLE dbo.Fund
(
    FundCode      VARCHAR(20)     NOT NULL,
    FundName      VARCHAR(200)    NULL,
    BaseCurrency  CHAR(3)         NOT NULL,
    InceptionDate DATE            NOT NULL,
    CONSTRAINT PK_Fund PRIMARY KEY CLUSTERED (FundCode)
);
GO

-- ---------------------------------------------------------
-- Position (child — references Instrument and Fund)
-- ---------------------------------------------------------
CREATE TABLE dbo.Position
(
    PositionId              INT IDENTITY(1,1)   NOT NULL,
    FundCode                VARCHAR(20)         NOT NULL,
    InstrumentId            VARCHAR(50)         NOT NULL,
    TotalAmountPortfolioCcy DECIMAL(18,2)       NOT NULL,
    TotalAmountInstrumentCcy DECIMAL(18,2)      NOT NULL,
    PortfolioCurrency       CHAR(3)             NOT NULL,
    InstrumentCurrency      CHAR(3)             NOT NULL,
    CONSTRAINT PK_Position PRIMARY KEY CLUSTERED (PositionId),
    CONSTRAINT FK_Position_Instrument
        FOREIGN KEY (InstrumentId) REFERENCES dbo.Instrument (InstrumentId),
    CONSTRAINT FK_Position_Fund
        FOREIGN KEY (FundCode) REFERENCES dbo.Fund (FundCode)
);
GO

-- ---------------------------------------------------------
-- Output schema + generic EAV output table
-- All prepared month-end data is stored here.
-- ---------------------------------------------------------
IF NOT EXISTS (SELECT 1 FROM sys.schemas WHERE name = 'Output')
    EXEC('CREATE SCHEMA Output');
GO

CREATE TABLE Output.SINGLE_COLUMN
(
    Id               INT IDENTITY(1,1)   NOT NULL,
    BusinessDate     DATE                NOT NULL,
    LoadDate         DATETIME2(3)        NOT NULL,
    PortfolioCode    VARCHAR(20)         NOT NULL,
    SectionGroupName VARCHAR(100)        NOT NULL,
    SectionName      VARCHAR(100)        NOT NULL,
    GroupName        VARCHAR(100)        NOT NULL,
    DataItemName     VARCHAR(200)        NOT NULL,
    DataItemValue    VARCHAR(200)        NULL,
    SortOrder        INT                 NOT NULL,
    CONSTRAINT PK_Output_SingleColumn PRIMARY KEY CLUSTERED (Id)
);
GO

CREATE NONCLUSTERED INDEX IX_SingleColumn_Retrieval
    ON Output.SINGLE_COLUMN (PortfolioCode, SectionGroupName, BusinessDate)
    INCLUDE (SectionName, GroupName, DataItemName, DataItemValue, SortOrder);
GO
