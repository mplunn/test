-- ============================================================
-- Position Reporting Tool - Sample Data
-- ============================================================

-- ---------------------------------------------------------
-- Instrument data (must be inserted before Position rows)
-- ---------------------------------------------------------
INSERT INTO dbo.Instrument
    (InstrumentId, ISIN, InstrumentName, InstrumentType, MoodysRating, Sector, Country, Exchange)
VALUES
    -- Equities
    ('AAPL',    'US0378331005', 'Apple Inc.',                       'Equity',          'Aaa',  'Technology',       'US', 'NASDAQ'),
    ('MSFT',    'US5949181045', 'Microsoft Corp.',                  'Equity',          'Aaa',  'Technology',       'US', 'NASDAQ'),
    ('SAP.DE',  'DE0007164600', 'SAP SE',                           'Equity',          'A2',   'Technology',       'DE', 'XETRA'),
    ('SHEL.L',  'GB00BP6MXD84', 'Shell plc',                       'Equity',          'Aa2',  'Energy',           'GB', 'LSE'),
    ('7203.T',  'JP3633400001', 'Toyota Motor Corp.',               'Equity',          'A1',   'Automotive',       'JP', 'TSE'),
    ('SIE.DE',  'DE0007236101', 'Siemens AG',                       'Equity',          'A1',   'Industrials',      'DE', 'XETRA'),
    ('NESN.SW', 'CH0038863350', 'Nestle SA',                        'Equity',          'Aa3',  'Consumer Staples', 'CH', 'SIX'),
    ('BP.L',    'GB0007980591', 'BP plc',                           'Equity',          'A2',   'Energy',           'GB', 'LSE'),

    -- Corporate Bonds
    ('AAPL-3.0-29',  'US037833DX89', 'Apple Inc 3.00% 2029',              'Corporate Bond',  'Aaa',  'Technology',       'US', 'NYSE'),
    ('SHEL-2.75-30', 'XS2187646498', 'Shell International Fin 2.75% 2030','Corporate Bond',  'Aa2',  'Energy',           'GB', 'LSE'),
    ('SAP-1.625-28', 'DE000A3E5WR6', 'SAP SE 1.625% 2028',               'Corporate Bond',  'A2',   'Technology',       'DE', 'XETRA'),
    ('SIE-2.0-30',   'DE000A289DB2', 'Siemens Fin 2.00% 2030',           'Corporate Bond',  'A1',   'Industrials',      'DE', 'XETRA'),
    ('BP-3.25-31',   'XS2340820014', 'BP Capital Markets 3.25% 2031',     'Corporate Bond',  'A2',   'Energy',           'GB', 'LSE'),
    ('TOY-2.5-29',   'JP3634000008', 'Toyota Motor Credit 2.50% 2029',    'Corporate Bond',  'A1',   'Automotive',       'JP', 'TSE'),

    -- Government Bonds
    ('UST-10Y',      'US912828ZT58', 'US Treasury Note 2.50% 2034',       'Government Bond', 'Aaa',  'Sovereign',        'US', 'NYSE'),
    ('DBR-1.5-30',   'DE0001102481', 'Germany Bund 1.50% 2030',           'Government Bond', 'Aaa',  'Sovereign',        'DE', 'XETRA');
GO

-- ---------------------------------------------------------
-- WARF Rating Factor reference data (standard Moody's scale)
-- ---------------------------------------------------------
INSERT INTO dbo.WARFRatingFactor (MoodysRating, WARFFactor, SortOrder)
VALUES
    ('Aaa',  1,     1),
    ('Aa1',  10,    2),
    ('Aa2',  20,    3),
    ('Aa3',  40,    4),
    ('A1',   70,    5),
    ('A2',   120,   6),
    ('A3',   180,   7),
    ('Baa1', 260,   8),
    ('Baa2', 360,   9),
    ('Baa3', 610,  10),
    ('Ba1',  940,  11),
    ('Ba2',  1350, 12),
    ('Ba3',  1766, 13),
    ('B1',   2220, 14),
    ('B2',   2720, 15),
    ('B3',   3490, 16),
    ('Caa1', 4770, 17),
    ('Caa2', 6500, 18),
    ('Caa3', 8070, 19),
    ('Ca',  10000, 20),
    ('C',   10000, 21);
GO

-- ---------------------------------------------------------
-- Fund data (must be inserted before Position rows)
-- ---------------------------------------------------------
INSERT INTO dbo.Fund (FundCode, FundName, BaseCurrency, InceptionDate)
VALUES
    ('FUND-A', 'Global Multi-Asset Fund A', 'USD', '2025-06-15'),
    ('FUND-B', 'European Growth Fund B',    'EUR', '2025-10-01'),
    ('FUND-C', 'Sterling Income Fund C',    'GBP', '2025-11-10');
GO

-- ---------------------------------------------------------
-- Position data
-- ---------------------------------------------------------
INSERT INTO dbo.Position
    (FundCode, InstrumentId, TotalAmountPortfolioCcy, TotalAmountInstrumentCcy, PortfolioCurrency, InstrumentCurrency)
VALUES
    -- Fund A (USD-based fund) — Equities
    ('FUND-A', 'AAPL',     150000.00,  150000.00, 'USD', 'USD'),
    ('FUND-A', 'MSFT',     200000.00,  200000.00, 'USD', 'USD'),
    ('FUND-A', 'SAP.DE',    85000.00,   78200.00, 'USD', 'EUR'),
    ('FUND-A', 'SHEL.L',    62000.00,   49500.00, 'USD', 'GBP'),
    ('FUND-A', '7203.T',    45000.00, 6750000.00, 'USD', 'JPY'),
    -- Fund A — Bonds
    ('FUND-A', 'UST-10Y',      300000.00,  300000.00, 'USD', 'USD'),
    ('FUND-A', 'AAPL-3.0-29',  250000.00,  250000.00, 'USD', 'USD'),
    ('FUND-A', 'SHEL-2.75-30', 100000.00,   79800.00, 'USD', 'GBP'),
    ('FUND-A', 'SAP-1.625-28',  80000.00,   73600.00, 'USD', 'EUR'),

    -- Fund B (EUR-based fund) — Equities
    ('FUND-B', 'SAP.DE',   120000.00,  120000.00, 'EUR', 'EUR'),
    ('FUND-B', 'SIE.DE',    95000.00,   95000.00, 'EUR', 'EUR'),
    ('FUND-B', 'AAPL',     180000.00,  196200.00, 'EUR', 'USD'),
    ('FUND-B', 'SHEL.L',    70000.00,   60900.00, 'EUR', 'GBP'),
    ('FUND-B', 'NESN.SW',   55000.00,   52250.00, 'EUR', 'CHF'),
    -- Fund B — Bonds
    ('FUND-B', 'DBR-1.5-30',    220000.00,  220000.00, 'EUR', 'EUR'),
    ('FUND-B', 'SAP-1.625-28',  160000.00,  160000.00, 'EUR', 'EUR'),
    ('FUND-B', 'SIE-2.0-30',    130000.00,  130000.00, 'EUR', 'EUR'),
    ('FUND-B', 'BP-3.25-31',     90000.00,   78300.00, 'EUR', 'GBP'),
    ('FUND-B', 'AAPL-3.0-29',   175000.00,  190750.00, 'EUR', 'USD'),

    -- Fund C (GBP-based fund) — Equities
    ('FUND-C', 'SHEL.L',   110000.00,  110000.00, 'GBP', 'GBP'),
    ('FUND-C', 'BP.L',      88000.00,   88000.00, 'GBP', 'GBP'),
    ('FUND-C', 'MSFT',     140000.00,  176400.00, 'GBP', 'USD'),
    ('FUND-C', 'SAP.DE',    60000.00,   69600.00, 'GBP', 'EUR'),
    ('FUND-C', '7203.T',    35000.00, 6580000.00, 'GBP', 'JPY'),
    -- Fund C — Bonds
    ('FUND-C', 'SHEL-2.75-30',  180000.00,  180000.00, 'GBP', 'GBP'),
    ('FUND-C', 'BP-3.25-31',    120000.00,  120000.00, 'GBP', 'GBP'),
    ('FUND-C', 'UST-10Y',        90000.00,  113400.00, 'GBP', 'USD'),
    ('FUND-C', 'TOY-2.5-29',     65000.00, 9750000.00, 'GBP', 'JPY'),
    ('FUND-C', 'SAP-1.625-28',   55000.00,   63800.00, 'GBP', 'EUR');
GO
